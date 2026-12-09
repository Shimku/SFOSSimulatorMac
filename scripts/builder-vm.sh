#!/bin/bash
# Headless Debian arm64 builder VM (QEMU + HVF), used only to build the Sailfish image.
# ssh: scripts/bssh (localhost:2222). Serial log: logs/builder-serial.log
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$HERE/work"
SOCK="/tmp/sfsim-$(id -u)"; mkdir -p "$SOCK"   # macOS caps socket paths at 104 bytes
CPUS=$(( $(sysctl -n hw.ncpu) > 8 ? 8 : $(sysctl -n hw.ncpu) ))
MEM=${SFSIM_BUILDER_MEM:-4G}
exec qemu-system-aarch64 \
  -name sfbuilder -M virt -accel hvf -cpu host -smp "$CPUS" -m "$MEM" \
  -bios "$(brew --prefix qemu)/share/qemu/edk2-aarch64-code.fd" \
  -drive if=virtio,format=qcow2,discard=unmap,detect-zeroes=unmap,file="$W/builder/builder.qcow2" \
  -drive if=virtio,format=raw,readonly=on,media=cdrom,file="$W/builder/seed.iso" \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -display none -serial file:"$HERE/logs/builder-serial.log" \
  -monitor unix:"$SOCK/builder-monitor.sock",server=on,wait=off
