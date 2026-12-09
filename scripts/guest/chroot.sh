#!/bin/bash
# Run a command inside a Sailfish rootfs chroot (in the builder VM). Usage: chroot.sh ROOT cmd...
set -e
R="$1"; shift
for m in proc sys dev dev/pts; do mountpoint -q "$R/$m" || { mkdir -p "$R/$m"; case $m in proc) mount -t proc proc "$R/proc";; sys) mount -t sysfs sys "$R/sys";; dev) mount --bind /dev "$R/dev";; dev/pts) mount -t devpts devpts "$R/dev/pts";; esac; }; done
[ -L "$R/etc/resolv.conf" ] && rm -f "$R/etc/resolv.conf"
cp /etc/resolv.conf "$R/etc/resolv.conf"
exec chroot "$R" /usr/bin/env -i HOME=/root PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C TERM=dumb "$@"
