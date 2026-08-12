//! GPU search backend (wgpu compute).
//!
//! The shader only reports candidate indices; every reported candidate is
//! recomputed and verified here with curve25519-dalek before being accepted,
//! so a shader defect can never produce an incorrect key.

use crate::refmath::{
    self, compress, ext_double, fe_add, scalar_mul_cached, to_cached, Cached,
};
use crate::search::{clamp, is_clamped, FoundKey, Prefix};
use curve25519_dalek::edwards::EdwardsPoint;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

const WG_SIZE: u32 = 64; // must match @workgroup_size in shader.wgsl
/// Fixed thread count: every thread walks its own interleaved candidate
/// stream, with its current point persisted in a storage buffer between
/// dispatches. Large enough to saturate big GPUs.
const TOTAL_THREADS: u32 = 32768;
const MAX_SLOTS: usize = 64;
/// Output struct: count u32, 4 bytes padding (vec2<u32> aligns to 8), slots.
const OUT_BYTES: u64 = 8 + (MAX_SLOTS as u64) * 8;
/// Storage struct: 12 field elements (16 u32 each) + 6 scalar u32s.
const PARAMS_WORDS: usize = 12 * 16 + 8;
/// ExtP: 4 field elements of 16 u32s.
const STATE_BYTES_PER_THREAD: u64 = 4 * 16 * 4;

pub struct GpuContext {
    device: wgpu::Device,
    queue: wgpu::Queue,
    init_pipeline: wgpu::ComputePipeline,
    step_pipeline: wgpu::ComputePipeline,
    bind_layout: wgpu::BindGroupLayout,
    pub adapter_name: String,
    pub backend: String,
}

impl GpuContext {
    /// Open the single best adapter (highest-performance non-software GPU).
    /// `allow_software` accepts CPU rasterizer adapters (llvmpipe); useful for
    /// testing the shader, pointless for performance.
    pub fn new(allow_software: bool) -> Result<Self, String> {
        let instance = wgpu::Instance::new(&wgpu::InstanceDescriptor::default());
        let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::HighPerformance,
            compatible_surface: None,
            force_fallback_adapter: false,
        }))
        .map_err(|e| format!("no compatible GPU adapter: {e}"))?;
        Self::from_adapter(&adapter, allow_software)
    }

    /// Enumerate every usable GPU adapter and open a context for each, so a
    /// multi-GPU machine can search on all cards at once. Software rasterizers
    /// are excluded unless `allow_software`. Deduplicated to one backend
    /// (PRIMARY: Vulkan/Metal/DX12) so a card is not counted twice.
    pub fn enumerate(allow_software: bool) -> Result<Vec<Self>, String> {
        let instance = wgpu::Instance::new(&wgpu::InstanceDescriptor::default());
        let backends = if allow_software {
            wgpu::Backends::all()
        } else {
            wgpu::Backends::PRIMARY
        };
        let mut contexts = Vec::new();
        let mut errors = Vec::new();
        for adapter in instance.enumerate_adapters(backends) {
            let info = adapter.get_info();
            if info.device_type == wgpu::DeviceType::Cpu && !allow_software {
                continue;
            }
            match Self::from_adapter(&adapter, allow_software) {
                Ok(ctx) => contexts.push(ctx),
                Err(e) => errors.push(e),
            }
        }
        if contexts.is_empty() {
            // Fall back to request_adapter so the software/test path (which some
            // drivers only expose that way) still works.
            return Self::new(allow_software).map(|c| vec![c]).map_err(|e| {
                if errors.is_empty() {
                    e
                } else {
                    format!("{e}; {}", errors.join("; "))
                }
            });
        }
        Ok(contexts)
    }

    fn from_adapter(adapter: &wgpu::Adapter, allow_software: bool) -> Result<Self, String> {
        let info = adapter.get_info();
        if info.device_type == wgpu::DeviceType::Cpu && !allow_software {
            return Err(format!(
                "only a software rasterizer adapter is available ({}); \
                 pass --allow-software-gpu to use it anyway",
                info.name
            ));
        }
        let (device, queue) =
            pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor {
                label: Some("meshcore-keygen"),
                required_features: wgpu::Features::empty(),
                required_limits: wgpu::Limits::downlevel_defaults(),
                memory_hints: wgpu::MemoryHints::Performance,
                trace: wgpu::Trace::Off,
            }))
            .map_err(|e| format!("failed to open GPU device: {e}"))?;

        let module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("keygen-shader"),
            source: wgpu::ShaderSource::Wgsl(include_str!("shader.wgsl").into()),
        });
        let storage_entry = |binding: u32, read_only: bool| wgpu::BindGroupLayoutEntry {
            binding,
            visibility: wgpu::ShaderStages::COMPUTE,
            ty: wgpu::BindingType::Buffer {
                ty: wgpu::BufferBindingType::Storage { read_only },
                has_dynamic_offset: false,
                min_binding_size: None,
            },
            count: None,
        };
        let bind_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("keygen-bind-layout"),
            entries: &[
                storage_entry(0, true),
                storage_entry(1, false),
                storage_entry(2, false),
            ],
        });
        let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("keygen-pipeline-layout"),
            bind_group_layouts: &[&bind_layout],
            push_constant_ranges: &[],
        });
        let make_pipeline = |entry: &str| {
            device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
                label: Some(entry),
                layout: Some(&pipeline_layout),
                module: &module,
                entry_point: Some(entry),
                compilation_options: Default::default(),
                cache: None,
            })
        };
        let init_pipeline = make_pipeline("init_points");
        let step_pipeline = make_pipeline("main");

        Ok(GpuContext {
            device,
            queue,
            init_pipeline,
            step_pipeline,
            bind_layout,
            adapter_name: info.name,
            backend: format!("{:?}", info.backend),
        })
    }

    /// Search until a match verifies or `stop` is set. `on_progress` receives
    /// the cumulative attempt count after every dispatch.
    pub fn search(
        &self,
        prefix: &Prefix,
        stop: &AtomicBool,
        mut on_progress: impl FnMut(u64),
    ) -> Result<Option<FoundKey>, String> {
        // Per-job secret material.
        let mut k0 = [0u8; 32];
        getrandom::getrandom(&mut k0).map_err(|e| e.to_string())?;
        clamp(&mut k0);
        let mut nonce_half = [0u8; 32];
        getrandom::getrandom(&mut nonce_half).map_err(|e| e.to_string())?;

        // Host-side point preparation (refmath, cross-checked against dalek).
        let d2 = {
            let d = refmath::edwards_d();
            fe_add(&d, &d)
        };
        let base = refmath::basepoint();
        let base_cached = to_cached(&base, &d2);
        let p0 = scalar_mul_cached(&k0, &base_cached);
        let dalek_p0 = EdwardsPoint::mul_base_clamped(k0).compress().to_bytes();
        if compress(&p0) != dalek_p0 {
            return Err("internal error: reference math disagrees with dalek".into());
        }
        let step = ext_double(&ext_double(&ext_double(&base))); // 8B
        let p0_cached = to_cached(&p0, &d2);
        let step_cached = to_cached(&step, &d2);
        // Stride point: total_threads * S (each thread advances by this per
        // candidate, giving the interleaved indexing g = base + j*total + t).
        let mut total_bytes = [0u8; 32];
        total_bytes[..4].copy_from_slice(&TOTAL_THREADS.to_le_bytes());
        let stride_cached = to_cached(&scalar_mul_cached(&total_bytes, &step_cached), &d2);
        let (target, mask) = prefix.as_u64_and_mask();

        // GPU resources.
        let params_buf = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("params"),
            size: (PARAMS_WORDS * 4) as u64,
            usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        let out_buf = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("output"),
            size: OUT_BYTES,
            usage: wgpu::BufferUsages::STORAGE
                | wgpu::BufferUsages::COPY_DST
                | wgpu::BufferUsages::COPY_SRC,
            mapped_at_creation: false,
        });
        let staging_buf = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("staging"),
            size: OUT_BYTES,
            usage: wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        let state_buf = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("state"),
            size: TOTAL_THREADS as u64 * STATE_BYTES_PER_THREAD,
            usage: wgpu::BufferUsages::STORAGE,
            mapped_at_creation: false,
        });
        let bind_group = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("keygen-bind"),
            layout: &self.bind_layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: params_buf.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: out_buf.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 2,
                    resource: state_buf.as_entire_binding(),
                },
            ],
        });

        let mut params = [0u32; PARAMS_WORDS];
        let write_cached = |params: &mut [u32; PARAMS_WORDS], at: usize, c: &Cached| {
            params[at..at + 16].copy_from_slice(&c.yplusx);
            params[at + 16..at + 32].copy_from_slice(&c.yminusx);
            params[at + 32..at + 48].copy_from_slice(&c.z);
            params[at + 48..at + 64].copy_from_slice(&c.t2d);
        };
        write_cached(&mut params, 0, &p0_cached);
        write_cached(&mut params, 64, &step_cached);
        write_cached(&mut params, 128, &stride_cached);
        // hi = bytes 0..4 (high 32 bits of the big-endian-packed prefix).
        params[192] = (target >> 32) as u32; // target_hi
        params[193] = target as u32; // target_lo
        params[194] = (mask >> 32) as u32; // mask_hi
        params[195] = mask as u32; // mask_lo
        params[199] = TOTAL_THREADS;

        // One-time init dispatch: state[t] = P0 + t*S.
        {
            params[198] = 0; // per_thread unused by init
            self.queue
                .write_buffer(&params_buf, 0, bytemuck::cast_slice(&params));
            let mut encoder = self
                .device
                .create_command_encoder(&wgpu::CommandEncoderDescriptor { label: None });
            {
                let mut pass = encoder.begin_compute_pass(&wgpu::ComputePassDescriptor {
                    label: None,
                    timestamp_writes: None,
                });
                pass.set_pipeline(&self.init_pipeline);
                pass.set_bind_group(0, &bind_group, &[]);
                pass.dispatch_workgroups(TOTAL_THREADS / WG_SIZE, 1, 1);
            }
            self.queue.submit([encoder.finish()]);
        }

        let mut base_index: u64 = 0;
        let mut attempts: u64 = 0;
        let mut failed_verifications = 0u32;
        // Adapt the per-thread batch length (not the thread count, which must
        // stay high for occupancy) to hit a responsive dispatch duration.
        // Always a multiple of the shader's batch-inversion window (WIN = 8).
        let mut per_thread: u32 = 16;
        const TARGET_MS: f64 = 80.0;

        while !stop.load(Ordering::Relaxed) {
            params[196] = base_index as u32; // base_lo
            params[197] = (base_index >> 32) as u32; // base_hi
            params[198] = per_thread;
            self.queue
                .write_buffer(&params_buf, 0, bytemuck::cast_slice(&params));
            self.queue.write_buffer(&out_buf, 0, &[0u8; 4]); // reset match count

            let dispatch_start = Instant::now();
            let mut encoder = self
                .device
                .create_command_encoder(&wgpu::CommandEncoderDescriptor { label: None });
            {
                let mut pass = encoder.begin_compute_pass(&wgpu::ComputePassDescriptor {
                    label: None,
                    timestamp_writes: None,
                });
                pass.set_pipeline(&self.step_pipeline);
                pass.set_bind_group(0, &bind_group, &[]);
                pass.dispatch_workgroups(TOTAL_THREADS / WG_SIZE, 1, 1);
            }
            encoder.copy_buffer_to_buffer(&out_buf, 0, &staging_buf, 0, OUT_BYTES);
            self.queue.submit([encoder.finish()]);

            let slice = staging_buf.slice(..);
            let (tx, rx) = std::sync::mpsc::channel();
            slice.map_async(wgpu::MapMode::Read, move |r| {
                let _ = tx.send(r);
            });
            self.device
                .poll(wgpu::PollType::Wait)
                .map_err(|e| format!("GPU poll failed: {e:?}"))?;
            rx.recv()
                .map_err(|_| "GPU readback channel closed".to_string())?
                .map_err(|e| format!("GPU buffer map failed: {e:?}"))?;

            let slots = {
                let data = slice.get_mapped_range();
                let words: &[u32] = bytemuck::cast_slice(&data);
                let count = words[0].min(MAX_SLOTS as u32);
                let mut slots = Vec::with_capacity(count as usize);
                for i in 0..count as usize {
                    let lo = words[2 + 2 * i];
                    let hi = words[3 + 2 * i];
                    slots.push(((hi as u64) << 32) | lo as u64);
                }
                slots
            };
            staging_buf.unmap();

            let dispatched = TOTAL_THREADS as u64 * per_thread as u64;
            attempts += dispatched;
            on_progress(attempts);

            for g in slots {
                if let Some(found) = verify_candidate(&k0, g, prefix, &nonce_half) {
                    return Ok(Some(found));
                }
                failed_verifications += 1;
                if failed_verifications > 50 {
                    return Err(
                        "GPU results repeatedly failed CPU verification; \
                         use the CPU backend and please report this"
                            .into(),
                    );
                }
            }

            base_index += dispatched;

            let elapsed_ms = dispatch_start.elapsed().as_secs_f64() * 1000.0;
            let scale = (TARGET_MS / elapsed_ms.max(1.0)).clamp(0.5, 2.0);
            // Multiple of the shader's batch-inversion window (WIN = 8), and
            // kept so j*total_threads + tid stays inside u32 (512*32768 < 2^24).
            let raw = ((per_thread as f64 * scale) as u32).clamp(8, 512);
            per_thread = (raw / 8).max(1) * 8;
        }
        Ok(None)
    }

    pub fn benchmark(&self, duration: Duration) -> Result<u64, String> {
        let prefix = Prefix::parse("12345678").unwrap();
        let stop = AtomicBool::new(false);
        let start = Instant::now();
        let mut last = 0u64;
        let mut elapsed = Duration::ZERO;
        self.search(&prefix, &stop, |attempts| {
            last = attempts;
            elapsed = start.elapsed();
            if elapsed >= duration {
                stop.store(true, Ordering::Relaxed);
            }
        })?;
        let secs = elapsed.as_secs_f64().max(0.001);
        Ok((last as f64 / secs) as u64)
    }
}

/// One or more GPUs searched together. Each card runs an independent search
/// with its own random start scalar (so their candidate streams don't overlap
/// in any meaningful way); the first card to find a verifying key wins and the
/// rest stop.
pub struct GpuPool {
    contexts: Vec<Arc<GpuContext>>,
    pub adapter_name: String,
    pub backend: String,
}

impl GpuPool {
    pub fn new(allow_software: bool) -> Result<Self, String> {
        let contexts = GpuContext::enumerate(allow_software)?;
        if contexts.is_empty() {
            return Err("no usable GPU adapter".into());
        }
        // Display name: collapse identical cards to "N× <name>".
        let first = contexts[0].adapter_name.clone();
        let all_same = contexts.iter().all(|c| c.adapter_name == first);
        let adapter_name = if contexts.len() == 1 {
            first
        } else if all_same {
            format!("{}× {}", contexts.len(), first)
        } else {
            contexts
                .iter()
                .map(|c| c.adapter_name.clone())
                .collect::<Vec<_>>()
                .join(" + ")
        };
        let backend = contexts[0].backend.clone();
        Ok(GpuPool {
            contexts: contexts.into_iter().map(Arc::new).collect(),
            adapter_name,
            backend,
        })
    }

    pub fn device_count(&self) -> usize {
        self.contexts.len()
    }

    /// Search across all GPUs at once. `on_progress` receives the combined
    /// attempt count across every card.
    pub fn search(
        &self,
        prefix: &Prefix,
        stop: &AtomicBool,
        on_progress: impl FnMut(u64) + Send,
    ) -> Result<Option<FoundKey>, String> {
        if self.contexts.len() == 1 {
            return self.contexts[0].search(prefix, stop, on_progress);
        }

        let n = self.contexts.len();
        let per_device: Vec<AtomicU64> = (0..n).map(|_| AtomicU64::new(0)).collect();
        let result: Mutex<Option<FoundKey>> = Mutex::new(None);
        let first_error: Mutex<Option<String>> = Mutex::new(None);
        let progress = Mutex::new(on_progress);

        std::thread::scope(|scope| {
            for (i, ctx) in self.contexts.iter().enumerate() {
                let ctx = Arc::clone(ctx);
                let per_device = &per_device;
                let result = &result;
                let first_error = &first_error;
                let progress = &progress;
                let stop: &AtomicBool = stop;
                scope.spawn(move || {
                    let r = ctx.search(prefix, stop, |attempts| {
                        per_device[i].store(attempts, Ordering::Relaxed);
                        let sum: u64 = per_device.iter().map(|a| a.load(Ordering::Relaxed)).sum();
                        (progress.lock().unwrap())(sum);
                    });
                    match r {
                        Ok(Some(found)) => {
                            *result.lock().unwrap() = Some(found);
                            stop.store(true, Ordering::Relaxed);
                        }
                        Ok(None) => {}
                        Err(e) => {
                            let mut slot = first_error.lock().unwrap();
                            if slot.is_none() {
                                *slot = Some(e);
                            }
                            stop.store(true, Ordering::Relaxed);
                        }
                    }
                });
            }
        });

        if let Some(found) = result.into_inner().unwrap() {
            return Ok(Some(found));
        }
        if let Some(err) = first_error.into_inner().unwrap() {
            return Err(err);
        }
        Ok(None)
    }

    /// Combined throughput: benchmark every card concurrently and sum the
    /// per-card rates (they run in parallel during a real search).
    pub fn benchmark(&self, duration: Duration) -> Result<u64, String> {
        if self.contexts.len() == 1 {
            return self.contexts[0].benchmark(duration);
        }
        let rates: Vec<Mutex<Result<u64, String>>> =
            (0..self.contexts.len()).map(|_| Mutex::new(Ok(0))).collect();
        std::thread::scope(|scope| {
            for (i, ctx) in self.contexts.iter().enumerate() {
                let ctx = Arc::clone(ctx);
                let slot = &rates[i];
                scope.spawn(move || {
                    *slot.lock().unwrap() = ctx.benchmark(duration);
                });
            }
        });
        let mut total = 0u64;
        for slot in rates {
            total += slot.into_inner().unwrap()?;
        }
        Ok(total)
    }
}

/// Rebuild scalar = k0 + 8g, check MeshCore invariants, and verify the
/// resulting public key actually has the requested prefix.
fn verify_candidate(
    k0: &[u8; 32],
    g: u64,
    prefix: &Prefix,
    nonce_half: &[u8; 32],
) -> Option<FoundKey> {
    let mut scalar = *k0;
    let mut carry: u64 = 0;
    let add = (g as u128) * 8;
    for (i, byte) in scalar.iter_mut().enumerate() {
        let shift = 8 * i as u32;
        let add_byte = if shift < 128 {
            ((add >> shift) & 0xFF) as u64
        } else {
            0
        };
        let v = *byte as u64 + add_byte + carry;
        *byte = (v & 0xFF) as u8;
        carry = v >> 8;
    }
    if !is_clamped(&scalar) {
        return None;
    }
    let pubkey = EdwardsPoint::mul_base_clamped(scalar).compress().to_bytes();
    if pubkey[0] == 0x00 || pubkey[0] == 0xFF {
        return None;
    }
    if !prefix.matches(&pubkey) {
        return None;
    }
    Some(FoundKey::new(&pubkey, &scalar, nonce_half))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The WGSL shader must parse and validate even on machines with no GPU.
    #[test]
    fn shader_validates() {
        let module = naga::front::wgsl::parse_str(include_str!("shader.wgsl"))
            .expect("shader fails to parse");
        naga::valid::Validator::new(
            naga::valid::ValidationFlags::all(),
            naga::valid::Capabilities::default(),
        )
        .validate(&module)
        .expect("shader fails validation");
    }

    /// End-to-end shader test on whatever adapter exists (including llvmpipe).
    /// Run with: cargo test gpu_search -- --ignored --nocapture
    /// Slow on software rasterizers, so not part of the default test run.
    #[test]
    #[ignore]
    fn gpu_search_finds_verifying_key() {
        let ctx = match GpuContext::new(true) {
            Ok(ctx) => ctx,
            Err(e) => {
                eprintln!("skipping: no adapter available ({e})");
                return;
            }
        };
        eprintln!("adapter: {} ({})", ctx.adapter_name, ctx.backend);
        let prefix = Prefix::parse("A").unwrap();
        let stop = AtomicBool::new(false);
        let found = ctx
            .search(&prefix, &stop, |n| eprintln!("attempts: {n}"))
            .expect("GPU search errored")
            .expect("GPU search returned without a key");
        // verify_candidate already checked it with dalek; double-check format.
        assert!(found.public_key.starts_with('A'));
        assert_eq!(found.private_key.len(), 128);
        eprintln!("found: {}", found.public_key);
    }

    #[test]
    fn verify_candidate_walk_matches_search_scheme() {
        // scalar = k0 + 8g must land on pubkey (k0*B) + g*(8B).
        let mut k0 = [0u8; 32];
        getrandom::getrandom(&mut k0).unwrap();
        clamp(&mut k0);
        let g: u64 = 123_456_789;

        let mut scalar = k0;
        let mut carry: u64 = 0;
        let add = (g as u128) * 8;
        for (i, byte) in scalar.iter_mut().enumerate() {
            let shift = 8 * i as u32;
            let add_byte = if shift < 128 {
                ((add >> shift) & 0xFF) as u64
            } else {
                0
            };
            let v = *byte as u64 + add_byte + carry;
            *byte = (v & 0xFF) as u8;
            carry = v >> 8;
        }
        assert!(is_clamped(&scalar));

        // Walk the same path the GPU takes, in refmath.
        let d2 = {
            let d = refmath::edwards_d();
            fe_add(&d, &d)
        };
        let base = refmath::basepoint();
        let base_cached = to_cached(&base, &d2);
        let p0 = scalar_mul_cached(&k0, &base_cached);
        let step = ext_double(&ext_double(&ext_double(&base)));
        let step_cached = to_cached(&step, &d2);
        let mut g_bytes = [0u8; 32];
        g_bytes[..8].copy_from_slice(&g.to_le_bytes());
        let walked = {
            let g_mul_s = scalar_mul_cached(&g_bytes, &step_cached);
            let sum = refmath::ext_add_cached(&g_mul_s, &to_cached(&p0, &d2));
            refmath::compress(&sum)
        };
        let direct = EdwardsPoint::mul_base_clamped(scalar).compress().to_bytes();
        assert_eq!(walked, direct, "incremental walk diverges from scalar mult");
    }
}
