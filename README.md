# HPM Linux GCC Release

Clean standalone repository for building, packaging, and releasing a Linux x64
`riscv32-unknown-elf` GNU toolchain suitable for HPM projects.

This repo is intentionally scoped to one line only:
- host: `Linux x64`
- target: `riscv32-unknown-elf`
- source: `riscv-collab/riscv-gnu-toolchain`
- packaging: `tar.xz`
- validation: HPM-oriented bare-metal `gnu++20` smoke compile

It does not include:
- `wine`
- `mingw`
- Windows installer logic
- WCH-specific `riscv32-wch-elf` packaging

## Output

Default artifact name:
- `hpm-riscv32-unknown-elf-linux-x64.tar.xz`

Archive root:
- `hpm-riscv32-unknown-elf-linux-x64/`

Default outputs:
- `out/hpm-riscv32-unknown-elf-linux-x64.tar.xz`
- `out/hpm-riscv32-unknown-elf-linux-x64.build-info.txt`
- `out/hpm-riscv32-unknown-elf-linux-x64.sha256`
- `out/build-<UTC>.log`

## Local Build

```bash
bash run-local-build.sh
```

Windows Docker Desktop:

```powershell
powershell -ExecutionPolicy Bypass -File .\run-local-build.ps1
```

Useful overrides:

```bash
JOBS=16 bash run-local-build.sh
RISCV_GNU_TOOLCHAIN_REF=master bash run-local-build.sh
HTTP_PROXY=http://127.0.0.1:7890 HTTPS_PROXY=http://127.0.0.1:7890 bash run-local-build.sh
IMAGE_NAME=hpm-riscv-gcc-linux-x64-builder bash run-local-build.sh
```

## Build Model

The build runs inside Docker and:
1. installs Linux-host build dependencies,
2. clones `riscv-collab/riscv-gnu-toolchain`,
3. builds `gcc/g++/binutils/gdb` for Linux x64 host,
4. installs into `/opt/riscv`,
5. validates HPM-oriented `gnu++20` smoke compiles,
6. exports and packs the install tree,
7. writes a checksum and build metadata file.

## HPM-Oriented Defaults

Toolchain configure defaults:
- `ARCH=rv32gc`
- `ABI=ilp32`
- multilib includes:
  - `rv32imac/ilp32 + zicsr + zifencei + zba + zbb + zbc + zbs`
  - `rv32imafc/ilp32f + zicsr + zifencei`
  - `rv32gc/ilp32d`

Smoke compile defaults verify these shapes:
- `rv32imac_zicsr_zifencei`
- `rv32imac_zicsr_zifencei_zba_zbb_zbc_zbs`
- `rv32imafc_zicsr_zifencei`
- `rv32gc + ilp32d`

Printed multilib names follow upstream GNU canonicalization. For example, the
`rv32gc/ilp32d` entry is expected to appear as:
- `rv32imafdc_zicsr_zifencei_zaamo_zalrsc/ilp32d`

## Release Workflow

GitHub Actions release flow lives in:
- `.github/workflows/release.yml`

Triggers:
- `workflow_dispatch`
- `push` tags matching `v*`

Behavior:
- frees runner disk space before the Docker build,
- uploads build logs on every run,
- uploads `tar.xz`, `build-info.txt`, and `.sha256` on success,
- publishes those assets to GitHub Release for tag builds.
