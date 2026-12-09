#!/bin/bash
# Build a generic arm64 kernel for Sailfish on QEMU virt. Runs in the builder VM.
# Usage: mkkernel.sh VERSION FRAGMENT OUTDIR
set -euo pipefail
V="${1:?version}"; FRAG="${2:?config fragment}"; OUT="${3:?outdir}"
W=/srv/kernel; mkdir -p "$W" "$OUT"; cd "$W"
[ -f linux-$V.tar.xz ] || curl -fsSLO https://cdn.kernel.org/pub/linux/kernel/v${V%%.*}.x/linux-$V.tar.xz
[ -d linux-$V ] || tar xf linux-$V.tar.xz
cd linux-$V
make -s defconfig
# defconfig builds dozens of SoC platforms in; we only need QEMU virt
for p in $(grep -oE '^CONFIG_ARCH_[A-Z0-9_]+=y' .config | cut -d= -f1); do
  case $p in CONFIG_ARCH_VEXPRESS) ;; *) scripts/config --disable ${p#CONFIG_} ;; esac
done
scripts/kconfig/merge_config.sh -m .config "$FRAG" >/dev/null
make -s olddefconfig
# report fragment options that did not stick
grep -E '^CONFIG_' "$FRAG" | while IFS== read k v; do
  got=$(grep -E "^$k=" .config | cut -d= -f2- || true)
  [ "$v" = n ] && { [ -z "$got" ] || echo "WANT $k=n GOT $got"; continue; }
  [ "$got" = "$v" ] || echo "WANT $k=$v GOT ${got:-unset}"
done
make -s -j"$(nproc)" Image
cp arch/arm64/boot/Image "$OUT/Image"; cp .config "$OUT/config-$V"
echo "kernel ok: $(ls -la "$OUT/Image")"
