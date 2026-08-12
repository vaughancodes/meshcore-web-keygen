# MeshCore Web Key Generator

A web application that generates Ed25519 keys compatible with MeshCore. Runs entirely in your browser.

## What it does

Generates Ed25519 key pairs where the public key starts with a specific hex prefix. MeshCore uses the first two characters of the public key as a node identifier, so this helps avoid collisions with neighboring nodes.

## Features

- Generate Ed25519 keys with custom hex prefixes (1-8 characters, or up to 16 behind a warning toggle)
- Real-time progress display (attempts, speed, time)
- JSON export of generated keys
- Import instructions for MeshCore nodes
- URL parameter support for pre-filling prefixes
- Optional server-side processing: run the search on a server's CPU (all cores) or GPU instead of in the browser

## Usage

1. Open `index.html` in a web browser
2. Enter a hex prefix (e.g., "F8", "F8A1")
3. Click "Generate Key"
4. Download the JSON file when complete

### URL Parameters

Pre-fill the prefix input:
- `index.html?prefix=FA` - Sets prefix to "FA"
- `index.html?prefix=f8a1` - Sets prefix to "F8A1"

## Server-Side Processing (optional)

For long prefixes (6-8 characters), a phone or laptop browser can take hours to days. The
`server/` directory contains a Rust server that serves this same web app and adds an API
that hunts for keys using:

- **CPU backend**: the same seed → SHA-512 → clamp → basepoint-multiply pipeline as the
  browser, parallelized across all cores with curve25519-dalek
- **GPU backend**: a wgpu/WGSL compute shader (works on NVIDIA/AMD/Intel/Apple GPUs via
  Vulkan/Metal/DX12 — no CUDA toolkit needed). Each GPU thread walks its own interleaved
  stream of candidate scalars by incremental Ed25519 point addition (far cheaper per key
  than a full scalar multiply), and public keys are affine-normalized in bulk with
  Montgomery batch inversion so the expensive modular inverse is amortized across many
  candidates.

Multiple GPUs are used together automatically: every usable adapter is opened and searched
in parallel (each card walks an independent candidate stream; the first to find a verifying
key wins), and the reported rate is their combined throughput.

At startup the server benchmarks both and defaults to whichever is faster. Every GPU match
is independently re-verified on the CPU with curve25519-dalek before it is returned, and
the browser additionally runs its own validation of any key it receives, so a defective
GPU/driver can never yield an invalid key.

Rough throughput for scale (single machine, keys/sec): a modern 8-core CPU lands around
0.5M; an NVIDIA Tesla P100 via the GPU backend around 5M per card (~10M for two). Actual
numbers are benchmarked at startup and reported in `/api/capabilities`.

### Running with Docker (recommended)

```bash
docker compose up -d                                  # CPU backend
# or, with the NVIDIA Container Toolkit installed on the host:
docker compose down && docker compose up -d keygen-gpu # NVIDIA GPU backend
```

The services use host networking, so the app is immediately reachable from any device on
your LAN at `http://<host-ip>:8787/` (the container logs print the exact URL:
`docker logs meshcore-keygen`). The page works over plain `http://` on a LAN — browser
mode and server mode both avoid APIs that require a secure context.

**NVIDIA GPU in Docker** requires the
[NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/)
on the host. The image bundles everything else the GPU path needs (Vulkan loader, the
NVIDIA ICD and GLVND/EGL vendor manifests), and the `keygen-gpu` compose service already
requests all GPUs and sets `NVIDIA_DRIVER_CAPABILITIES=graphics,compute,utility` (the
`graphics` capability is what exposes Vulkan). On startup the container log should show
`GPU: <your card> (Vulkan)`; if it says GPU unavailable, the toolkit or that capability is
missing and it falls back to CPU. For AMD/Intel GPUs see the commented notes in
`docker-compose.yml`.

### Running natively

```bash
cd server
cargo build --release
cd ..
./server/target/release/meshcore-keygen-server            # http://<your-ip>:8787/
```

The server listens on `0.0.0.0` (LAN-accessible) by default and prints your LAN URL at
startup. Open it: the normal web app appears with a new "Processing" selector offering
"In your browser" (default) or "On the server". Useful flags:

- `--host 127.0.0.1` — restrict to this machine only
- `--port 8787` — change the port
- `--backend cpu|gpu|auto` — default backend for auto mode
- `--no-gpu` — skip GPU detection
- `--threads N` — limit CPU worker threads
- `--allow-software-gpu` — accept software Vulkan rasterizers like llvmpipe (for testing)
- `--skip-benchmark` — faster startup, no measured rates in capabilities

### API

- `GET /api/capabilities` — JSON: cores, GPU adapter, benchmarked keys/sec per backend
- `GET /api/search?prefix=F8A1&backend=auto` — Server-Sent Events stream with `started`,
  `progress`, and finally `match`, `stopped` or `error` events. Closing the connection
  cancels the search. One search runs at a time (HTTP 409 otherwise).

### Privacy note

In server mode the key pair is generated on the server and sent to your browser over the
connection, unlike browser mode where keys never leave your device. Only use a server you
own or trust, ideally on localhost, your own LAN, or behind HTTPS.

## Key Format

- **Private Key**: 64 bytes (128 hex characters)
- **Public Key**: 32 bytes (64 hex characters)

## Performance

Baseline: ~100,000 keys/second on modern devices. Example measurements:
- **iPhone 15 Pro**: ~100k keys/sec
- **M4 Mac Mini**: ~300k keys/sec
- **Intel i7-9700K**: ~85k keys/sec
- **AMD Ryzen 9950X**: ~417k keys/sec

Expected time to find a key at 100k keys/second:
- 1-character prefix: < 0.01 seconds
- 2-character prefix: ~0.003 seconds
- 3-character prefix: ~0.04 seconds
- 4-character prefix: ~0.7 seconds
- 5-character prefix: ~10 seconds
- 6-character prefix: ~3 minutes
- 7-character prefix: ~45 minutes
- 8-character prefix: ~12 hours

Prefixes of 9-16 characters can be enabled with the **"Allow long prefixes"** toggle, but
each extra character multiplies the search by 16×: at 100k keys/sec a 9-character prefix
averages ~8 days and 16 characters is astronomically infeasible. They become practical
only with the GPU server backend (and even then, only the lower end of that range) — e.g.
a dual-Tesla-P100 server here runs ~10M keys/sec, putting a 9-character prefix at roughly
30 minutes. Every generated key is still fully validated regardless of length.

### Performance Debugging

- `index.html?perfDebug=1` enables live worker performance counters in the progress line.
- Browser console helper: `await runPerfSmoke('F8', 10)` runs a fixed-duration smoke test and returns sampled keys/sec plus median throughput.
- `window.keyGenerator` is exposed for quick manual inspection while tuning worker/batch behavior.

## Browser Support

Chrome 60+, Firefox 55+, Safari 11+, Edge 79+

## Importing to MeshCore

### Companion Nodes
1. Connect to your node using the MeshCore app
2. Tap the Settings gear icon
3. Tap "Manage Identity Key"
4. Paste your Private Key into the text box
5. Tap "Import Private Key"
6. Tap the checkmark ✓ to save changes

### Repeater Nodes
1. Flash companion firmware temporarily
2. Follow companion instructions above
3. Re-flash to repeater firmware

### JSON Import
1. MeshCore app → Import Config
2. Select downloaded JSON file

## Example Output

```json
{
  "public_key": "F8A1B2C3D4E5F6789012345678901234567890ABCDEF1234567890ABCDEF12",
  "private_key": "305e0b1b3142a95882915c43cd806df904247a2d505505f73dfb0cde9e666c4d656591bb4b5a23b6f47c786bf6cccfa0c4423c4617bbc9ab51dfb6f016f84144"
}
```

Filename: `meshcore_[PREFIX]_[TIMESTAMP].json`

## Security

- By default all processing happens in your browser: no network requests during
  generation, keys never leave your device
- The optional server mode (see above) generates the key on the server instead; the
  browser still independently validates every key it receives

## Advanced Usage

For more complex key generation patterns (cosmetic patterns, longer prefixes, multi-processing), see the [Python version](https://github.com/agessaman/meshcore-keygen) which supports:
- Multi-threaded generation for faster performance
- Cosmetic pattern matching (palindromic keys, etc.)
- Watchlist monitoring for multiple patterns
- Advanced pattern modes and batch processing

## Troubleshooting

**Slow performance**: Close other tabs, use desktop, try shorter prefixes

**Browser freezes**: Refresh the page

**No match found**: Normal for difficult patterns, try shorter prefix
