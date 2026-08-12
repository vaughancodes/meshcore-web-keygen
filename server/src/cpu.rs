//! Multi-threaded CPU search backend.
//!
//! Same pipeline as the browser WASM path (wasm/src/lib.rs): random seed ->
//! SHA-512 -> clamp -> basepoint multiply, parallelized across cores.

use crate::search::{FoundKey, Prefix};
use curve25519_dalek::edwards::EdwardsPoint;
use rand_chacha::ChaCha8Rng;
use rand_core::{RngCore, SeedableRng};
use sha2::{Digest, Sha512};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::Mutex;
use std::time::{Duration, Instant};

const BATCH: u64 = 2048;

/// Run the search until a match is found or `stop` is set. Calls `on_progress`
/// with the cumulative attempt count roughly every 150 ms.
pub fn search(
    prefix: &Prefix,
    threads: usize,
    stop: &AtomicBool,
    mut on_progress: impl FnMut(u64),
) -> Option<FoundKey> {
    let attempts = AtomicU64::new(0);
    let result: Mutex<Option<FoundKey>> = Mutex::new(None);

    std::thread::scope(|scope| {
        for _ in 0..threads.max(1) {
            scope.spawn(|| {
                let mut seed_material = [0u8; 32];
                getrandom::getrandom(&mut seed_material).expect("OS RNG failure");
                let mut rng = ChaCha8Rng::from_seed(seed_material);
                let mut seed = [0u8; 32];

                while !stop.load(Ordering::Relaxed) {
                    for i in 0..BATCH {
                        rng.fill_bytes(&mut seed);
                        let digest = Sha512::digest(seed);
                        let mut scalar = [0u8; 32];
                        scalar.copy_from_slice(&digest[..32]);
                        crate::search::clamp(&mut scalar);
                        let point = EdwardsPoint::mul_base_clamped(scalar);
                        let pubkey = point.compress().to_bytes();
                        // Reserved node IDs, never emitted (mirrors the WASM path).
                        if pubkey[0] == 0x00 || pubkey[0] == 0xFF {
                            continue;
                        }
                        if prefix.matches(&pubkey) {
                            let mut nonce_half = [0u8; 32];
                            nonce_half.copy_from_slice(&digest[32..]);
                            let mut slot = result.lock().unwrap();
                            if slot.is_none() {
                                *slot = Some(FoundKey::new(&pubkey, &scalar, &nonce_half));
                            }
                            attempts.fetch_add(i + 1, Ordering::Relaxed);
                            stop.store(true, Ordering::Relaxed);
                            return;
                        }
                    }
                    attempts.fetch_add(BATCH, Ordering::Relaxed);
                }
            });
        }

        // Progress reporter (runs on the scope's own thread).
        while !stop.load(Ordering::Relaxed) {
            std::thread::sleep(Duration::from_millis(150));
            on_progress(attempts.load(Ordering::Relaxed));
        }
        on_progress(attempts.load(Ordering::Relaxed));
    });

    result.into_inner().unwrap()
}

/// Measure the CPU search rate (keys/sec) with an unmatchable workload for
/// roughly `duration`.
pub fn benchmark(threads: usize, duration: Duration) -> u64 {
    // 8-nibble prefix: effectively unmatchable within a benchmark window.
    let prefix = Prefix::parse("12345678").unwrap();
    let stop = AtomicBool::new(false);
    let start = Instant::now();
    let mut last = 0u64;
    let mut elapsed = Duration::ZERO;
    search(&prefix, threads, &stop, |attempts| {
        last = attempts;
        elapsed = start.elapsed();
        if elapsed >= duration {
            stop.store(true, Ordering::Relaxed);
        }
    });
    let secs = elapsed.as_secs_f64().max(0.001);
    (last as f64 / secs) as u64
}
