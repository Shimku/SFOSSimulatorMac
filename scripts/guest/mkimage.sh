#!/bin/bash
# Pack a rootfs dir into a filesystem-only ext4 disk (root=/dev/vda) as qcow2.
# Usage: mkimage.sh ROOTFS OUT.qcow2 [SIZE]
set -euo pipefail
R="${1:?rootfs}"; OUT="${2:?out}"; SIZE="${3:-16G}"
RAW="${OUT%.qcow2}.raw"; M=$(mktemp -d)
for m in dev/pts dev sys proc; do umount "$R/$m" 2>/dev/null || true; done
rm -f "$RAW"; truncate -s "$SIZE" "$RAW"
mkfs.ext4 -q -L sailfish -O ^metadata_csum_seed "$RAW"
mount -o loop "$RAW" "$M"
rsync -aHAX --numeric-ids --exclude=/home/.zypp-cache/packages "$R"/ "$M"/
umount "$M"; rmdir "$M"
qemu-img convert -O qcow2 "$RAW" "$OUT"; rm -f "$RAW"
ls -la "$OUT"
