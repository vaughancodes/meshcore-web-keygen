//! MeshCore key generator server.
//!
//! Serves the existing static web app plus an API that hunts for vanity keys
//! on the server's CPU (all cores) or GPU (if available), picking whichever
//! benchmarks faster by default:
//!
//!   GET /api/capabilities        -> JSON backend/rate info
//!   GET /api/search?prefix=F8A1  -> SSE stream: progress / match / error
//!      optional &backend=auto|cpu|gpu

mod cpu;
mod gpu;
mod refmath;
mod search;

use axum::extract::{Query, State};
use axum::http::StatusCode;
use axum::response::sse::{Event, KeepAlive, Sse};
use axum::response::IntoResponse;
use axum::routing::get;
use axum::{Json, Router};
use clap::Parser;
use futures::stream::Stream;
use search::Prefix;
use serde::{Deserialize, Serialize};
use std::net::SocketAddr;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio_stream::StreamExt;

#[derive(Parser, Debug)]
#[command(version, about = "Server-side key search for the MeshCore web key generator")]
struct Args {
    /// Address to listen on (default exposes the server on your LAN;
    /// use 127.0.0.1 to restrict it to this machine).
    #[arg(long, default_value = "0.0.0.0")]
    host: String,

    #[arg(long, default_value_t = 8787)]
    port: u16,

    /// Directory containing index.html (defaults to the repo root, auto-detected).
    #[arg(long)]
    static_dir: Option<PathBuf>,

    /// Default backend when the client asks for "auto".
    #[arg(long, default_value = "auto", value_parser = ["auto", "cpu", "gpu"])]
    backend: String,

    /// Disable GPU detection entirely.
    #[arg(long)]
    no_gpu: bool,

    /// Accept software Vulkan rasterizers (llvmpipe) as a "GPU". Only useful
    /// for testing the shader; it will not beat the CPU backend.
    #[arg(long)]
    allow_software_gpu: bool,

    /// CPU worker threads (default: all cores).
    #[arg(long)]
    threads: Option<usize>,

    /// Skip the startup benchmark (capabilities will report no rates,
    /// auto mode prefers GPU when present).
    #[arg(long)]
    skip_benchmark: bool,
}

#[derive(Clone, Serialize)]
struct GpuCaps {
    available: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    adapter: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    backend: Option<String>,
    /// Number of GPUs being searched together.
    #[serde(skip_serializing_if = "Option::is_none")]
    devices: Option<usize>,
    #[serde(skip_serializing_if = "Option::is_none")]
    keys_per_sec: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<String>,
}

#[derive(Clone, Serialize)]
struct CpuCaps {
    cores: usize,
    #[serde(skip_serializing_if = "Option::is_none")]
    keys_per_sec: Option<u64>,
}

#[derive(Clone, Serialize)]
struct Capabilities {
    server: &'static str,
    version: &'static str,
    cpu: CpuCaps,
    gpu: GpuCaps,
    default_backend: String,
}

struct AppState {
    caps: Capabilities,
    gpu: Option<Arc<gpu::GpuPool>>,
    busy: Arc<tokio::sync::Semaphore>,
    threads: usize,
}

#[derive(Deserialize)]
struct SearchQuery {
    prefix: String,
    #[serde(default)]
    backend: Option<String>,
}

#[derive(Serialize)]
struct ProgressPayload {
    attempts: u64,
    elapsed_ms: u64,
    rate: u64,
    backend: &'static str,
}

fn main() {
    let args = Args::parse();
    let threads = args.threads.unwrap_or_else(num_cpus::get).max(1);

    let static_dir = resolve_static_dir(&args);
    println!("Static files: {}", static_dir.display());

    // GPU detection (guarded: broken drivers can behave badly during init).
    let gpu_ctx = if args.no_gpu {
        Err("disabled with --no-gpu".to_string())
    } else {
        catch_unwind(AssertUnwindSafe(|| gpu::GpuPool::new(args.allow_software_gpu)))
            .unwrap_or_else(|_| Err("GPU driver crashed during initialization".to_string()))
    };
    let gpu_ctx = match gpu_ctx {
        Ok(ctx) => {
            let plural = if ctx.device_count() > 1 {
                format!(" [{} GPUs]", ctx.device_count())
            } else {
                String::new()
            };
            println!("GPU: {} ({}){}", ctx.adapter_name, ctx.backend, plural);
            Some(Arc::new(ctx))
        }
        Err(reason) => {
            println!("GPU: unavailable ({reason})");
            None
        }
    };

    // Benchmarks for auto-selection.
    let mut cpu_rate = None;
    let mut gpu_rate = None;
    let mut gpu_error = None;
    if !args.skip_benchmark {
        print!("Benchmarking CPU ({threads} threads)... ");
        let r = cpu::benchmark(threads, Duration::from_millis(400));
        println!("{} keys/sec", format_rate(r));
        cpu_rate = Some(r);
        if let Some(ctx) = &gpu_ctx {
            print!("Benchmarking GPU ({})... ", ctx.adapter_name);
            match ctx.benchmark(Duration::from_millis(600)) {
                Ok(r) => {
                    println!("{} keys/sec", format_rate(r));
                    gpu_rate = Some(r);
                }
                Err(e) => {
                    println!("failed: {e}");
                    gpu_error = Some(e);
                }
            }
        }
    }
    // A GPU that cannot even run the benchmark is not usable for searches.
    let gpu_ctx = if gpu_error.is_some() { None } else { gpu_ctx };

    let default_backend = match args.backend.as_str() {
        "cpu" => "cpu".to_string(),
        "gpu" if gpu_ctx.is_some() => "gpu".to_string(),
        "gpu" => {
            println!("Requested --backend gpu but no usable GPU; falling back to cpu");
            "cpu".to_string()
        }
        _ => match (gpu_rate, cpu_rate, &gpu_ctx) {
            (Some(g), Some(c), Some(_)) if g > c => "gpu".to_string(),
            (None, _, Some(_)) => "gpu".to_string(), // benchmark skipped, prefer GPU
            _ => "cpu".to_string(),
        },
    };
    println!("Default backend: {default_backend}");

    let caps = Capabilities {
        server: "meshcore-keygen-server",
        version: env!("CARGO_PKG_VERSION"),
        cpu: CpuCaps {
            cores: threads,
            keys_per_sec: cpu_rate,
        },
        gpu: GpuCaps {
            available: gpu_ctx.is_some(),
            adapter: gpu_ctx.as_ref().map(|c| c.adapter_name.clone()),
            backend: gpu_ctx.as_ref().map(|c| c.backend.clone()),
            devices: gpu_ctx.as_ref().map(|c| c.device_count()),
            keys_per_sec: gpu_rate,
            error: gpu_error,
        },
        default_backend,
    };

    let state = Arc::new(AppState {
        caps,
        gpu: gpu_ctx,
        busy: Arc::new(tokio::sync::Semaphore::new(1)),
        threads,
    });

    let addr: SocketAddr = format!("{}:{}", args.host, args.port)
        .parse()
        .expect("invalid host/port");

    let runtime = tokio::runtime::Runtime::new().expect("failed to start tokio runtime");
    runtime.block_on(async move {
        let cors = tower_http::cors::CorsLayer::permissive();
        let app = Router::new()
            .route("/api/capabilities", get(capabilities_handler))
            .route("/api/search", get(search_handler))
            .layer(cors)
            .fallback_service(
                tower_http::services::ServeDir::new(&static_dir)
                    .append_index_html_on_directories(true),
            )
            .with_state(state);

        let listener = tokio::net::TcpListener::bind(addr)
            .await
            .unwrap_or_else(|e| panic!("failed to bind {addr}: {e}"));
        println!("Listening on http://{addr}/");
        if addr.ip().is_unspecified() {
            if let Some(ip) = lan_ip() {
                println!("On your LAN: http://{}:{}/", ip, addr.port());
            }
        }
        axum::serve(listener, app).await.unwrap();
    });
}

/// Best-effort LAN address: a connected UDP socket picks the outbound
/// interface without sending any packets.
fn lan_ip() -> Option<std::net::IpAddr> {
    let socket = std::net::UdpSocket::bind("0.0.0.0:0").ok()?;
    socket.connect("192.0.2.1:80").ok()?;
    Some(socket.local_addr().ok()?.ip())
}

fn resolve_static_dir(args: &Args) -> PathBuf {
    if let Some(dir) = &args.static_dir {
        return dir.clone();
    }
    for candidate in [".", "..", env!("CARGO_MANIFEST_DIR")] {
        let p = PathBuf::from(candidate);
        if p.join("index.html").exists() {
            return p;
        }
        let parent = p.join("..");
        if parent.join("index.html").exists() {
            return parent;
        }
    }
    PathBuf::from(".")
}

fn format_rate(rate: u64) -> String {
    if rate >= 1_000_000 {
        format!("{:.1}M", rate as f64 / 1e6)
    } else if rate >= 1_000 {
        format!("{:.0}k", rate as f64 / 1e3)
    } else {
        rate.to_string()
    }
}

async fn capabilities_handler(State(state): State<Arc<AppState>>) -> Json<Capabilities> {
    Json(state.caps.clone())
}

async fn search_handler(
    State(state): State<Arc<AppState>>,
    Query(query): Query<SearchQuery>,
) -> Result<impl IntoResponse, (StatusCode, String)> {
    let prefix =
        Prefix::parse(&query.prefix).map_err(|e| (StatusCode::BAD_REQUEST, e))?;

    let requested = query.backend.as_deref().unwrap_or("auto");
    let backend: &'static str = match requested {
        "cpu" => "cpu",
        "gpu" => {
            if state.gpu.is_none() {
                return Err((StatusCode::BAD_REQUEST, "No usable GPU on this server".into()));
            }
            "gpu"
        }
        "auto" => {
            if state.caps.default_backend == "gpu" && state.gpu.is_some() {
                "gpu"
            } else {
                "cpu"
            }
        }
        other => {
            return Err((
                StatusCode::BAD_REQUEST,
                format!("Unknown backend '{other}' (use auto, cpu or gpu)"),
            ))
        }
    };

    let permit = state
        .busy
        .clone()
        .try_acquire_owned()
        .map_err(|_| {
            (
                StatusCode::CONFLICT,
                "A search is already running on this server".into(),
            )
        })?;

    let stop = Arc::new(AtomicBool::new(false));
    let (tx, rx) = tokio::sync::mpsc::channel::<(&'static str, String)>(64);

    let worker_stop = stop.clone();
    let worker_state = state.clone();
    std::thread::spawn(move || {
        let _permit = permit; // released when this thread exits
        run_search_job(worker_state, prefix, backend, worker_stop, tx);
    });

    // Setting the flag on stream drop cancels the job when the client
    // disconnects (EventSource.close(), tab closed, ...).
    let guard = StopOnDrop(stop);
    let stream: std::pin::Pin<
        Box<dyn Stream<Item = Result<Event, std::convert::Infallible>> + Send>,
    > = Box::pin(
        tokio_stream::wrappers::ReceiverStream::new(rx).map(move |(name, json)| {
            let _ = &guard;
            Ok(Event::default().event(name).data(json))
        }),
    );

    Ok(Sse::new(stream).keep_alive(KeepAlive::default()))
}

struct StopOnDrop(Arc<AtomicBool>);

impl Drop for StopOnDrop {
    fn drop(&mut self) {
        self.0.store(true, Ordering::Relaxed);
    }
}

fn run_search_job(
    state: Arc<AppState>,
    prefix: Prefix,
    backend: &'static str,
    stop: Arc<AtomicBool>,
    tx: tokio::sync::mpsc::Sender<(&'static str, String)>,
) {
    let start = Instant::now();
    let send = |name: &'static str, json: String| {
        if tx.blocking_send((name, json)).is_err() {
            // Receiver gone: client disconnected.
            stop.store(true, Ordering::Relaxed);
        }
    };

    send(
        "started",
        serde_json::json!({
            "backend": backend,
            "adapter": state.gpu.as_ref().filter(|_| backend == "gpu")
                .map(|g| g.adapter_name.clone()),
        })
        .to_string(),
    );

    let attempts_seen = Arc::new(std::sync::atomic::AtomicU64::new(0));
    let attempts_for_progress = attempts_seen.clone();
    let mut last_emit = Instant::now() - Duration::from_secs(1);
    let mut on_progress = |attempts: u64| {
        attempts_for_progress.store(attempts, Ordering::Relaxed);
        if last_emit.elapsed() >= Duration::from_millis(150) {
            last_emit = Instant::now();
            let elapsed = start.elapsed();
            let payload = ProgressPayload {
                attempts,
                elapsed_ms: elapsed.as_millis() as u64,
                rate: (attempts as f64 / elapsed.as_secs_f64().max(0.001)) as u64,
                backend,
            };
            send("progress", serde_json::to_string(&payload).unwrap());
        }
    };

    let result = match backend {
        "gpu" => {
            let gpu = state.gpu.as_ref().expect("gpu backend without context");
            gpu.search(&prefix, &stop, &mut on_progress)
        }
        _ => Ok(cpu::search(&prefix, state.threads, &stop, &mut on_progress)),
    };

    match result {
        Ok(Some(found)) => {
            let elapsed = start.elapsed();
            send(
                "match",
                serde_json::json!({
                    "publicKey": found.public_key,
                    "privateKey": found.private_key,
                    "attempts": attempts_seen.load(Ordering::Relaxed),
                    "elapsed_ms": elapsed.as_millis() as u64,
                    "backend": backend,
                })
                .to_string(),
            );
        }
        Ok(None) => {
            send(
                "stopped",
                serde_json::json!({ "reason": "cancelled" }).to_string(),
            );
        }
        Err(message) => {
            send(
                "error",
                serde_json::json!({ "message": message }).to_string(),
            );
        }
    }
}
