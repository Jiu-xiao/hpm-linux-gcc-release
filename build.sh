#!/usr/bin/env bash
set -euo pipefail

PREFIX=${PREFIX:-/opt/riscv}
ARCH=${ARCH:-rv32gc}
ABI=${ABI:-ilp32}
MULTILIB=${MULTILIB:-rv32imac-ilp32--zicsr*zifencei*zba*zbb*zbc*zbs;rv32imafc-ilp32f--zicsr*zifencei;rv32gc-ilp32d--}
JOBS=${JOBS:-$(nproc)}
XZ_OPT=${XZ_OPT:--T0}
RISCV_GNU_TOOLCHAIN_REPO=${RISCV_GNU_TOOLCHAIN_REPO:-https://github.com/riscv-collab/riscv-gnu-toolchain}
RISCV_GNU_TOOLCHAIN_REF=${RISCV_GNU_TOOLCHAIN_REF:-master}
TOOLCHAIN_SRC_DIR=${TOOLCHAIN_SRC_DIR:-/src/riscv-gnu-toolchain}
ARCHIVE_BASENAME=${ARCHIVE_BASENAME:-hpm-riscv32-unknown-elf-linux-x64}
OUT_DIR=${OUT_DIR:-/out}
SMOKE_SRC=${SMOKE_SRC:-/work/smoke/cxx20_hpm_smoke.cpp}
BUILD_INFO=${BUILD_INFO:-${OUT_DIR}/${ARCHIVE_BASENAME}.build-info.txt}
ARCHIVE_PATH=${ARCHIVE_PATH:-${OUT_DIR}/${ARCHIVE_BASENAME}.tar.xz}
ARCHIVE_SHA256_PATH=${ARCHIVE_SHA256_PATH:-${OUT_DIR}/${ARCHIVE_BASENAME}.sha256}
INSTALL_EXPORT_DIR=${INSTALL_EXPORT_DIR:-${OUT_DIR}/${ARCHIVE_BASENAME}}

log_step() {
  printf '\n[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"
}

ensure_nano_libs_in_dir() {
  local dir="$1"

  [ -d "$dir" ] || return 0
  [ -f "$dir/nano.specs" ] || return 0

  if [ ! -f "$dir/libc_nano.a" ] && [ -f "$dir/libc.a" ]; then
    cp -f "$dir/libc.a" "$dir/libc_nano.a"
  fi
  if [ ! -f "$dir/libm_nano.a" ] && [ -f "$dir/libm.a" ]; then
    cp -f "$dir/libm.a" "$dir/libm_nano.a"
  fi
  if [ ! -f "$dir/libg_nano.a" ] && [ -f "$dir/libg.a" ]; then
    cp -f "$dir/libg.a" "$dir/libg_nano.a"
  fi
  if [ ! -f "$dir/libgloss_nano.a" ] && [ -f "$dir/libgloss.a" ]; then
    cp -f "$dir/libgloss.a" "$dir/libgloss_nano.a"
  fi

  if [ ! -f "$dir/libc_nano.a" ] || [ ! -f "$dir/libm_nano.a" ]; then
    echo "missing nano libs under $dir" >&2
    return 1
  fi
  return 0
}

ensure_nano_multilib_libs() {
  local libroot="${PREFIX}/riscv32-unknown-elf/lib"
  local ml mld dir rc=0

  ensure_nano_libs_in_dir "$libroot" || rc=1

  while IFS= read -r ml; do
    case "$ml" in
      *" "*) continue ;;
      "") continue ;;
    esac
    mld=${ml%%;*}
    if [ "$mld" = "." ]; then
      dir="$libroot"
    else
      dir="$libroot/$mld"
    fi
    ensure_nano_libs_in_dir "$dir" || rc=1
  done < <("${PREFIX}/bin/riscv32-unknown-elf-gcc" --print-multi-lib)

  return "$rc"
}

check_required_files() {
  local missing=0
  local required=(
    "${INSTALL_EXPORT_DIR}/bin/riscv32-unknown-elf-gcc"
    "${INSTALL_EXPORT_DIR}/bin/riscv32-unknown-elf-g++"
    "${INSTALL_EXPORT_DIR}/bin/riscv32-unknown-elf-gdb"
    "${INSTALL_EXPORT_DIR}/bin/riscv32-unknown-elf-as"
    "${INSTALL_EXPORT_DIR}/bin/riscv32-unknown-elf-ld"
    "${INSTALL_EXPORT_DIR}/bin/riscv32-unknown-elf-readelf"
    "${INSTALL_EXPORT_DIR}/riscv32-unknown-elf/include/stdio.h"
    "${INSTALL_EXPORT_DIR}/riscv32-unknown-elf/lib/libstdc++.a"
  )

  for path in "${required[@]}"; do
    if [ ! -e "$path" ]; then
      echo "missing required output: $path" >&2
      missing=1
    fi
  done
  return "$missing"
}

run_smoke_compile() {
  [ -f "$SMOKE_SRC" ]

  "${PREFIX}/bin/riscv32-unknown-elf-g++" -std=gnu++20 \
    -march=rv32imac_zicsr_zifencei -mabi=ilp32 \
    -c "$SMOKE_SRC" -o /tmp/cxx20_hpm_smoke_imac.o

  "${PREFIX}/bin/riscv32-unknown-elf-g++" -std=gnu++20 \
    -march=rv32imac_zicsr_zifencei_zba_zbb_zbc_zbs -mabi=ilp32 \
    -c "$SMOKE_SRC" -o /tmp/cxx20_hpm_smoke_bext.o

  "${PREFIX}/bin/riscv32-unknown-elf-g++" -std=gnu++20 \
    -march=rv32imafc_zicsr_zifencei -mabi=ilp32f \
    -c "$SMOKE_SRC" -o /tmp/cxx20_hpm_smoke_imafc.o

  "${PREFIX}/bin/riscv32-unknown-elf-g++" -std=gnu++20 \
    -march=rv32gc -mabi=ilp32d \
    -c "$SMOKE_SRC" -o /tmp/cxx20_hpm_smoke_gc_d.o
}

mkdir -p "$OUT_DIR"
rm -rf "$INSTALL_EXPORT_DIR"
rm -f "$ARCHIVE_PATH" "$ARCHIVE_SHA256_PATH" "$BUILD_INFO"
mkdir -p /src

if [ ! -d "$TOOLCHAIN_SRC_DIR/.git" ]; then
  log_step "cloning riscv-gnu-toolchain"
  git clone "$RISCV_GNU_TOOLCHAIN_REPO" "$TOOLCHAIN_SRC_DIR"
fi

cd "$TOOLCHAIN_SRC_DIR"

log_step "checking out ${RISCV_GNU_TOOLCHAIN_REF}"
git fetch --tags origin
if git show-ref --verify --quiet "refs/remotes/origin/${RISCV_GNU_TOOLCHAIN_REF}"; then
  git checkout -f "origin/${RISCV_GNU_TOOLCHAIN_REF}"
else
  git checkout -f "$RISCV_GNU_TOOLCHAIN_REF"
fi

log_step "syncing submodule urls"
git config -f .gitmodules submodule.binutils.url https://gnu.googlesource.com/binutils-gdb
git config -f .gitmodules submodule.gdb.url https://gnu.googlesource.com/binutils-gdb
git config -f .gitmodules submodule.newlib.url https://github.com/RTEMS/sourceware-mirror-newlib-cygwin

git submodule sync -- binutils gdb newlib || true
log_step "updating toolchain submodules"
git submodule update --init --recursive --jobs "$JOBS" binutils gcc newlib gdb

cd gcc
log_step "downloading gcc prerequisites"
./contrib/download_prerequisites
cd "$TOOLCHAIN_SRC_DIR"

log_step "configuring toolchain"
./configure \
  --prefix="$PREFIX" \
  --with-arch="$ARCH" \
  --with-abi="$ABI" \
  --with-multilib-generator="$MULTILIB" \
  --enable-languages=c,c++ \
  --without-system-zlib

log_step "building toolchain"
make -j"$JOBS"
log_step "installing toolchain"
make install

log_step "ensuring nano multilib libraries"
ensure_nano_multilib_libs
log_step "running c++20 smoke compile"
run_smoke_compile

log_step "exporting install tree"
cp -a "$PREFIX" "$INSTALL_EXPORT_DIR"
check_required_files

log_step "packing release archive with XZ_OPT=${XZ_OPT}"
XZ_OPT="$XZ_OPT" tar -C "$OUT_DIR" -cJf "$ARCHIVE_PATH" "$ARCHIVE_BASENAME"

archive_size=$(stat -c '%s' "$ARCHIVE_PATH")
archive_sha256=$(sha256sum "$ARCHIVE_PATH" | awk '{print $1}')
printf '%s  %s\n' "$archive_sha256" "$(basename "$ARCHIVE_PATH")" > "$ARCHIVE_SHA256_PATH"

log_step "writing build metadata"
{
  echo "build_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "source_repo=${RISCV_GNU_TOOLCHAIN_REPO}"
  echo "source_ref=${RISCV_GNU_TOOLCHAIN_REF}"
  echo "source_commit=$(git rev-parse HEAD)"
  echo "archive=${ARCHIVE_PATH}"
  echo "prefix=${PREFIX}"
  echo "arch=${ARCH}"
  echo "abi=${ABI}"
  echo "multilib=${MULTILIB}"
  echo "archive_size=${archive_size}"
  echo "archive_sha256=${archive_sha256}"
  echo "gcc_version=$(${PREFIX}/bin/riscv32-unknown-elf-gcc --version | head -n 1)"
  echo "gxx_version=$(${PREFIX}/bin/riscv32-unknown-elf-g++ --version | head -n 1)"
  echo "gdb_version=$(${PREFIX}/bin/riscv32-unknown-elf-gdb --version | head -n 1)"
  echo "multi_libs_begin"
  ${PREFIX}/bin/riscv32-unknown-elf-gcc --print-multi-lib
  echo "multi_libs_end"
  echo "smoke=PASS"
} > "$BUILD_INFO"

echo "archive ready: $ARCHIVE_PATH"
echo "archive sha256: $ARCHIVE_SHA256_PATH"
echo "archive size: $archive_size"
echo "build info: $BUILD_INFO"
