#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

XV6_SRC="${XV6_SRC:-$HOME/Miscellaneous/brian-tools/xv6-riscv}"
XV6_COMMIT="${XV6_COMMIT:-fa2ddcb7ca87a77af579380a6eafd5aff163b44f}"
CC="${RISCV_ELF_GCC:-riscv64-elf-gcc}"
PREFIX="$(basename "$CC" | sed 's/gcc$//')"

if [ ! -d "$XV6_SRC/.git" ]; then
  printf 'Missing xv6 checkout at %s\n' "$XV6_SRC"
  exit 2
fi
actual="$(git -C "$XV6_SRC" rev-parse HEAD)"
if [ "$actual" != "$XV6_COMMIT" ]; then
  printf 'Pinned xv6 revision mismatch: expected %s, got %s\n' "$XV6_COMMIT" "$actual"
  exit 2
fi

rm -rf build/xv6
mkdir -p build/xv6
git -C "$XV6_SRC" archive "$XV6_COMMIT" | tar -x -C build/xv6
patch -d build/xv6 -p1 < sw/xv6/m3-sim.patch >/tmp/xv6-patch.log
make -C build/xv6 TOOLPREFIX="$PREFIX" -j"$(sysctl -n hw.ncpu 2>/dev/null || echo 4)" \
  kernel/kernel fs.img >build/xv6/build.log 2>&1
printf 'xv6 patched kernel/fs built in build/xv6\n'
