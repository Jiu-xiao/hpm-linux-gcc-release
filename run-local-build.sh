#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
IMAGE_NAME=${IMAGE_NAME:-hpm-riscv-gcc-linux-x64-builder}
CONTAINER_NAME=${CONTAINER_NAME:-hpm-riscv-gcc-linux-x64-build}
JOBS=${JOBS:-$(nproc)}
RISCV_GNU_TOOLCHAIN_REF=${RISCV_GNU_TOOLCHAIN_REF:-master}
HTTP_PROXY_VALUE=${HTTP_PROXY:-${http_proxy:-}}
HTTPS_PROXY_VALUE=${HTTPS_PROXY:-${https_proxy:-}}
RUN_ID=$(date -u +%Y%m%dT%H%M%SZ)
OUT_DIR="$ROOT/out"
LOG_FILE="$OUT_DIR/build-${RUN_ID}.log"

mkdir -p "$OUT_DIR"

build_args=(docker build -f "$ROOT/Dockerfile.builder" -t "$IMAGE_NAME")
if [ -n "$HTTP_PROXY_VALUE" ]; then
  build_args+=(--build-arg "HTTP_PROXY=$HTTP_PROXY_VALUE" --build-arg "http_proxy=$HTTP_PROXY_VALUE")
fi
if [ -n "$HTTPS_PROXY_VALUE" ]; then
  build_args+=(--build-arg "HTTPS_PROXY=$HTTPS_PROXY_VALUE" --build-arg "https_proxy=$HTTPS_PROXY_VALUE")
fi
build_args+=("$ROOT")

"${build_args[@]}"
docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true

run_args=(
  docker run --rm
  --name "$CONTAINER_NAME"
  -v "$ROOT:/work"
  -v "$OUT_DIR:/out"
  -e "JOBS=$JOBS"
  -e "RISCV_GNU_TOOLCHAIN_REF=$RISCV_GNU_TOOLCHAIN_REF"
)
if [ -n "$HTTP_PROXY_VALUE" ]; then
  run_args+=(-e "HTTP_PROXY=$HTTP_PROXY_VALUE" -e "http_proxy=$HTTP_PROXY_VALUE")
fi
if [ -n "$HTTPS_PROXY_VALUE" ]; then
  run_args+=(-e "HTTPS_PROXY=$HTTPS_PROXY_VALUE" -e "https_proxy=$HTTPS_PROXY_VALUE")
fi
run_args+=(
  "$IMAGE_NAME"
  /bin/bash -lc "set -o pipefail; bash /work/build.sh 2>&1 | tee /out/$(basename "$LOG_FILE")"
)

"${run_args[@]}"

echo "log: $LOG_FILE"
