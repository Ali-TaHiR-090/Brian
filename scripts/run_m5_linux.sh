#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

for f in build/m4/firmware.elf build/m4/Image build/m4/linux.dtb \
         build/m4/initramfs.cpio.gz; do
  [ -e "$f" ] || { echo "missing $f; run make m4-images" >&2; exit 2; }
done

scripts/build_m5.sh >/dev/null
mkdir -p build/m5/linux
timeout "${M5_LINUX_TIMEOUT:-1800}" build/obj_m5_linux/m5_linux_sim \
  --firmware=build/m4/firmware.elf \
  --kernel=build/m4/Image \
  --dtb=build/m4/linux.dtb \
  --initrd=build/m4/initramfs.cpio.gz \
  --max-cycles="${M5_MAX_CYCLES:-600000000}" \
  | tee build/m5/linux/m5.log
grep -Fq 'PASS: M4 Linux initramfs, uname/cpuinfo, and poweroff' build/m5/linux/m5.log
printf 'M5 Linux boot and BusyBox commands: PASS\n'
