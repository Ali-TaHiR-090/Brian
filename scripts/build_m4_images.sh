#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

VM="${BRIAN_M4_VM:-brian}"
LINUX_VER="6.12.119"
BUSYBOX_VER="1.36.1"
VM_HOME="$(limactl shell "$VM" -- bash -lc 'printf %s "$HOME"')"
LINUX_SRC="${BRIAN_M4_LINUX_SRC:-$VM_HOME/m4-src/linux-$LINUX_VER}"
BUSYBOX_SRC="${BRIAN_M4_BUSYBOX_SRC:-$VM_HOME/m4-src/busybox-$BUSYBOX_VER}"

for tool in limactl dtc riscv64-elf-gcc; do
  command -v "$tool" >/dev/null || { echo "missing $tool" >&2; exit 2; }
done
[ -f sw/m4/linux.config ] && [ -f sw/m4/busybox.config ] || {
  echo "missing sw/m4/*.config" >&2; exit 2;
}

if ! limactl shell "$VM" -- bash -lc "test -d '$LINUX_SRC' && test -d '$BUSYBOX_SRC'"; then
  echo "M4 source trees are not present in VM $VM." >&2
  echo "Expected $LINUX_SRC and $BUSYBOX_SRC." >&2
  echo "See sw/m4/README.md for pinned downloads/checksums." >&2
  exit 2
fi

mkdir -p build/m4
limactl copy sw/m4/linux.config "$VM:/tmp/brian-linux.config"
limactl copy sw/m4/busybox.config "$VM:/tmp/brian-busybox.config"
limactl copy sw/m4/rootfs/init "$VM:/tmp/brian-rootfs-init"
limactl copy sw/m4/rootfs/poweroff "$VM:/tmp/brian-rootfs-poweroff"

limactl shell "$VM" -- bash -lc "
set -euo pipefail
LINUX_SRC='$LINUX_SRC'
BUSYBOX_SRC='$BUSYBOX_SRC'
CROSS=\"\$HOME/toolchain/bin/riscv64-linux-musl-\"

cd \"\$LINUX_SRC\"
cp /tmp/brian-linux.config .config
make ARCH=riscv CROSS_COMPILE=\"\$CROSS\" olddefconfig >/tmp/brian-linux-olddef.log 2>&1
make ARCH=riscv CROSS_COMPILE=\"\$CROSS\" -j2 Image >/tmp/brian-linux-build.log 2>&1
grep -q '^# CONFIG_RISCV_ISA_C is not set' .config || {
  echo 'kernel config unexpectedly enables C' >&2; exit 1;
}

cd \"\$BUSYBOX_SRC\"
cp /tmp/brian-busybox.config .config
make ARCH=riscv CROSS_COMPILE=\"\$CROSS\" CFLAGS='-march=rv64ima -mabi=lp64 -Os' -j2 >/tmp/brian-bb-build.log 2>&1
rm -rf \"\$HOME/m4-src/rootfs\"
make ARCH=riscv CROSS_COMPILE=\"\$CROSS\" CONFIG_PREFIX=\"\$HOME/m4-src/rootfs\" install >/tmp/brian-bb-install.log 2>&1
mkdir -p \"\$HOME/m4-src/rootfs/proc\" \"\$HOME/m4-src/rootfs/sys\" \"\$HOME/m4-src/rootfs/dev\"
mkdir -p \"\$HOME/m4-src/rootfs/tmp\" \"\$HOME/m4-src/rootfs/root\" \"\$HOME/m4-src/rootfs/etc\"
cp /tmp/brian-rootfs-init \"\$HOME/m4-src/rootfs/init\"
chmod 755 \"\$HOME/m4-src/rootfs/init\"
rm -f \"\$HOME/m4-src/rootfs/sbin/poweroff\"
cp /tmp/brian-rootfs-poweroff \"\$HOME/m4-src/rootfs/sbin/poweroff\"
chmod 755 \"\$HOME/m4-src/rootfs/sbin/poweroff\"
cd \"\$HOME/m4-src/rootfs\"
find . -print0 | cpio --null -o --format=newc 2>/tmp/brian-cpio.log | gzip -9 > \"\$HOME/m4-src/initramfs.cpio.gz\"
"

limactl copy "$VM:$LINUX_SRC/arch/riscv/boot/Image" build/m4/Image
limactl copy "$VM:$VM_HOME/m4-src/initramfs.cpio.gz" build/m4/initramfs.cpio.gz

riscv64-elf-gcc -march=rv64ima_zicsr_zifencei -mabi=lp64 -mcmodel=medany \
  -nostdlib -nostartfiles -T sw/m4/firmware.ld \
  -o build/m4/firmware.elf sw/m4/firmware.S

dtc -I dts -O dtb -o build/m4/linux.dtb sw/m4/linux.dts

echo "M4 images:"
ls -lh build/m4/Image build/m4/initramfs.cpio.gz build/m4/linux.dtb build/m4/firmware.elf
