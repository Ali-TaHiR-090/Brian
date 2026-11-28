#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

command -v qemu-system-riscv64 >/dev/null || { echo "missing qemu-system-riscv64" >&2; exit 2; }
command -v expect >/dev/null || { echo "missing expect" >&2; exit 2; }
for f in build/m4/Image build/m4/linux.dtb build/m4/initramfs.cpio.gz; do
  [ -e "$f" ] || { echo "missing $f; run make m4-images" >&2; exit 2; }
done

mkdir -p build/m4
expect scripts/run_m4_qemu.exp build/m4/Image build/m4/linux.dtb \
  build/m4/initramfs.cpio.gz > build/m4/qemu.log 2>&1
echo "QEMU control transcript: build/m4/qemu.log"
