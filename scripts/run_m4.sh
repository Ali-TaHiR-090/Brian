#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

for f in build/obj_m4/m4_sim build/m4/firmware.elf build/m4/Image \
         build/m4/linux.dtb build/m4/initramfs.cpio.gz; do
  [ -e "$f" ] || { echo "missing $f; run make m4-images m4-sim" >&2; exit 2; }
done

mkdir -p build/m4
build/obj_m4/m4_sim \
  --firmware=build/m4/firmware.elf \
  --kernel=build/m4/Image \
  --dtb=build/m4/linux.dtb \
  --initrd=build/m4/initramfs.cpio.gz \
  --max-cycles="${M4_MAX_CYCLES:-500000000}" \
  | tee build/m4/m4.log
