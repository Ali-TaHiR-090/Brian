# M0 environment: Spike and Linux toolchain build notes

Status: PASS. The Linux toolchain is installed and the static userspace smoke
passes; see the M0 report and logs.

## Spike

- Source: `riscv-software-src/riscv-isa-sim`, shallow clone (`--depth 1`) at
  `~/Miscellaneous/brian-tools/riscv-isa-sim`, outside the repository.
- Installed prefix: `~/Miscellaneous/brian-tools/spike-install`.
- Symlink: `/opt/homebrew/bin/spike` (Homebrew's `spike` formula is the LEGO
  SPIKE cask, not the RISC-V simulator).
- Built with Boost 1.92.0 and dtc 1.8.1; observed version 1.1.1-dev.
- `make spike-smoke` compiles a bare-metal `rv64ima`/`lp64` ELF and verifies
  startup execution, commit-log PC, and HTIF exit.

## Lima VM

- Lima 2.3.0, instance `brian`, Debian 13 aarch64, 2 CPUs, 4 GiB RAM, 20 GiB
  disk, `vz`, no Docker, no containerd, no host mount.
- Build deps: build-essential, git, curl, wget, bison, flex, texinfo, gawk,
  libmpc/mpfr/gmp/isl dev, zlib/expat dev, autoconf/automake/libtool,
  device-tree-compiler, libssl/libelf dev, qemu-user-static.
- Free disk inside VM after deps: ~15 GiB; host ~55 GiB.

## Linux rv64ima/lp64 musl toolchain

Build system: `richfelker/musl-cross-make`, shallow clone in the VM.

`config.mak`:

```text
TARGET = riscv64-linux-musl
OUTPUT = /home/foen.guest/toolchain
GCC_CONFIG = --with-arch=rv64ima --with-abi=lp64 --enable-languages=c --disable-shared
MUSL_CONFIG =
```

Versions selected by that revision: binutils 2.44, GCC 9.4.0, musl 1.2.6,
GMP 6.3.0, MPC 1.3.1, MPFR 4.2.2, Linux headers 4.19.88.

Build history that matters for reproducibility:

1. The first configuration used
   `--with-arch=rv64ima_zicsr_zifencei`; GCC 9.4 rejected the multi-letter
   suffix (`unsupported ISA subset 'z'`). The final config uses plain
   `rv64ima`. CSR/fence instructions are handled by the assembler; the core's
   ISA subset is unchanged.
2. A static-only musl configuration (`--disable-shared`) made GCC attempt a
   shared `libgcc_s.so` from non-PIC objects and fail with R_RISCV_HI20/JAL
   relocation errors. The final config builds musl with its normal shared and
   static libraries, and disables GCC's shared libgcc (`--disable-shared`).
   Static BusyBox linking remains available.
3. `make` builds the tree; `make install` installs it to the prefix. The first
   completed build was missing only the install step.

The installed compiler reports GCC 9.4.0 and the static smoke ELF reports
`soft-float ABI`, `Tag_RISCV_arch` with I/M/A only.

The VM's GNU mirror path was very slow (~5 KB/s). Sources were downloaded on
the host, SHA-256 checked, and copied into the VM's `sources/` directory.
SHA-256 recorded on 2026-11-22:

```text
0cdd76777a0dfd3dd3a63f215f030208ddb91c2361d2bcc02acec0f1c16b6a2e  binutils-2.44.tar.gz
c95da32f440378d7751dd95533186f7fc05ceb4fb65eb5b85234e6299eb9838e  gcc-9.4.0.tar.xz
a3c2b80201b89e68616f4ad30bc66aee4927c3ce50e33929ca819d5c43538898  gmp-6.3.0.tar.xz
dc7abf734487553644258a3822cfd429d74656749e309f2b25f09f4282e05588  linux-headers-4.19.88-2.tar.xz
ab642492f5cf882b74aa0cb730cd410a81edcdbec895183ce930e706c1c759b8  mpc-1.3.1.tar.gz
b67ba0383ef7e8a8563734e2e889ef5ec3c3b898a01d00fa0a6869ad81c6ce01  mpfr-4.2.2.tar.xz
d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a  musl-1.2.6.tar.gz
```

The build runs with `make -j2` and logs to `~/musl-build.log` in the VM.
`make linux-toolchain-smoke` is the verification gate; it must produce an
`rv64ima`/`lp64` static ELF with no C/F/D attributes and run it under
`qemu-riscv64-static`.

## Verification

- `make bootstrap-check` passes.
- `make linux-toolchain-smoke` passes: static `rv64ima`/`lp64` hello runs under
  `qemu-riscv64-static` and prints `linux hello`.
- M0 report: [README.md](README.md); logs are beside it.

## Residual risk

GCC 9.4 must be proven against the pinned Linux LTS at M4. If it cannot build
the chosen kernel, rebuild a newer GCC with a new ADR; do not silently change
the ISA/ABI.
