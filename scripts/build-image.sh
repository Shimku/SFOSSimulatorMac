#!/bin/bash
# Build the Sailfish OS guest (kernel + disk image) inside the builder VM and copy it to work/vm.
#   build-image.sh [--fresh]   --fresh: reassemble the rootfs from Jolla's repos from scratch
# The builder VM must be running (scripts/builder-vm.sh).
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
KVER=6.12.119
FRESH=0; [ "${1:-}" = "--fresh" ] && FRESH=1
B="$HERE/scripts/bssh"
SCP=(scp -q -i "$HERE/work/keys/id_ed25519" -P 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)

echo "==> sending sources to builder"
(cd "$HERE" && COPYFILE_DISABLE=1 tar --no-xattrs -czf - guest scripts/guest kernel work/keys/id_ed25519.pub) |
  "$B" 'rm -rf /tmp/sim && mkdir /tmp/sim && tar xzf - -C /tmp/sim 2>/dev/null; sudo install -m755 /tmp/sim/scripts/guest/chroot.sh /usr/local/bin/sfchroot'

"$B" "set -euo pipefail
S=/tmp/sim
if [ ! -d /srv/bootstrap/usr ]; then
  echo '==> unpacking SDK target'
  sudo mkdir -p /srv/bootstrap
  7z x -so /tmp/Sailfish_OS-*-Sailfish_SDK_Target-aarch64.tar.7z 2>/dev/null | sudo tar --numeric-owner -xpf - -C /srv/bootstrap
fi
if [ $FRESH = 1 ]; then echo '==> removing old rootfs'; sudo rm -rf /srv/bootstrap/target; fi
echo '==> installing Sailfish packages from Jolla repos'
sudo bash \$S/scripts/guest/mkrootfs.sh /srv/bootstrap > /tmp/mkrootfs.log 2>&1 || { rc=\$?; [ \$rc = 107 ] || { tail -30 /tmp/mkrootfs.log; exit \$rc; }; }
tail -1 /tmp/mkrootfs.log
echo '==> building sfsim-inputd'
gcc -O2 -Wall -static -o \$S/guest/overlay/usr/libexec/sailfish-sim/sfsim-inputd \$S/guest/src/sfsim-inputd.c
strip \$S/guest/overlay/usr/libexec/sailfish-sim/sfsim-inputd
echo '==> building kernel $KVER'
sudo mkdir -p /srv/kernel /srv/out; sudo chown \$USER /srv/kernel /srv/out
bash \$S/scripts/guest/mkkernel.sh $KVER \$S/kernel/sailfish-virt.config /srv/out 2>&1 | grep -E 'WANT|kernel ok|rror' || true
echo '==> configuring rootfs'
sudo bash \$S/scripts/guest/configure-rootfs.sh /srv/bootstrap/target \$S/guest/overlay \$S/work/keys/id_ed25519.pub | tail -1
echo '==> packing disk image'
sudo bash \$S/scripts/guest/mkimage.sh /srv/bootstrap/target /srv/out/sailfish.qcow2 | tail -1
sudo fstrim / >/dev/null
"
echo "==> copying kernel and image to work/vm"
mkdir -p "$HERE/work/vm"
"${SCP[@]}" builder@127.0.0.1:/srv/out/Image builder@127.0.0.1:/srv/out/sailfish.qcow2 "$HERE/work/vm/"
ls -la "$HERE/work/vm/Image" "$HERE/work/vm/sailfish.qcow2"
