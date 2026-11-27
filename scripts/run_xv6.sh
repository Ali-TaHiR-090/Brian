#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build_m3.sh >/dev/null
scripts/build_xv6.sh

mkdir -p build/xv6
./build/obj_m3/m3_sim build/xv6/kernel/kernel --xv6 > build/xv6/m3.log 2>&1
grep -Fq 'PASS: xv6 transcript' build/xv6/m3.log
grep -Fq 'README' build/xv6/m3.log

# QEMU control: stock xv6 with virtio disk, no M3 patches.
rm -rf build/xv6_stock
mkdir -p build/xv6_stock
git -C "${XV6_SRC:-$HOME/Miscellaneous/brian-tools/xv6-riscv}" archive \
  "${XV6_COMMIT:-fa2ddcb7ca87a77af579380a6eafd5aff163b44f}" | \
  tar -x -C build/xv6_stock
make -C build/xv6_stock TOOLPREFIX="$(basename "${RISCV_ELF_GCC:-riscv64-elf-gcc}" | sed 's/gcc$//')" \
  -j"$(sysctl -n hw.ncpu 2>/dev/null || echo 4)" kernel/kernel fs.img \
  >build/xv6_stock/build.log 2>&1

if command -v timeout >/dev/null 2>&1; then
  RUNNER=timeout
else
  RUNNER=gtimeout
fi
( sleep 4; printf 'ls\n'; sleep 2; printf '\001x' ) | \
  "$RUNNER" 20 qemu-system-riscv64 -machine virt -bios none \
  -kernel build/xv6_stock/kernel/kernel -m 128M -smp 1 -nographic \
  -global virtio-mmio.force-legacy=false \
  -drive file=build/xv6_stock/fs.img,if=none,format=raw,id=x0 \
  -device virtio-blk-device,drive=x0,bus=virtio-mmio-bus.0 \
  >build/xv6/qemu.log 2>&1 || true
grep -Fq 'init: starting sh' build/xv6/qemu.log

python3 scripts/compare_xv6.py build/xv6/m3.log build/xv6/qemu.log
printf 'xv6 shell + ls: PASS\n'
