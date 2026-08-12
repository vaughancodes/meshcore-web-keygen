# Build the key generation server
FROM rust:1-slim-bookworm AS build
WORKDIR /build
COPY server/Cargo.toml server/Cargo.lock* ./server/
COPY server/src ./server/src
RUN cd server && cargo build --release

# Runtime image: server binary + the static web app
FROM debian:bookworm-slim
# Runtime deps for GPU (Vulkan) support:
#  - libvulkan1                the Vulkan loader
#  - libx11-6 / libxext6       NVIDIA's ICD (libGLX_nvidia.so.0) links against X11
#  - libegl1                   NVIDIA's Vulkan ICD entry point loads via EGL/GLVND
#  - curl                      healthcheck
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libvulkan1 libx11-6 libxext6 libegl1 curl \
    && rm -rf /var/lib/apt/lists/*

# Vulkan ICD manifest for NVIDIA GPUs. The NVIDIA Container Toolkit mounts the
# driver libraries into the container (NVIDIA_DRIVER_CAPABILITIES must include
# "graphics"); this file tells the Vulkan loader where to find them.
RUN mkdir -p /etc/vulkan/icd.d && printf '%s\n' \
    '{"file_format_version":"1.0.0","ICD":{"library_path":"libGLX_nvidia.so.0","api_version":"1.3.0"}}' \
    > /etc/vulkan/icd.d/nvidia_icd.json

# GLVND vendor manifest so libEGL resolves to the NVIDIA implementation the
# container toolkit mounts in (required for the Vulkan ICD to initialize).
RUN mkdir -p /usr/share/glvnd/egl_vendor.d && printf '%s\n' \
    '{"file_format_version":"1.0.0","ICD":{"library_path":"libEGL_nvidia.so.0"}}' \
    > /usr/share/glvnd/egl_vendor.d/10_nvidia.json

# NVIDIA's EGL init wants a writable runtime dir.
ENV XDG_RUNTIME_DIR=/tmp

WORKDIR /app
COPY --from=build /build/server/target/release/meshcore-keygen-server /usr/local/bin/meshcore-keygen-server
COPY index.html noble-ed25519-offline-simple.js ./site/
COPY js ./site/js
COPY instructions ./site/instructions
COPY wasm/pkg ./site/wasm/pkg
COPY wasm/worker.js ./site/wasm/worker.js

EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=90s \
    CMD curl -sf http://127.0.0.1:8787/api/capabilities || exit 1

ENTRYPOINT ["meshcore-keygen-server", "--host", "0.0.0.0", "--port", "8787", "--static-dir", "/app/site"]
