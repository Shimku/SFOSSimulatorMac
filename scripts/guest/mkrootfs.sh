#!/bin/bash
# Assemble a Sailfish OS aarch64 rootfs from Jolla's public repos.
# Runs as root inside the Debian builder VM. Nothing from Jolla is redistributed:
# every package is downloaded on the user's machine.
#
# Usage: mkrootfs.sh BOOTSTRAP_DIR   (an extracted Sailfish SDK aarch64 target)
# Result: $BOOTSTRAP_DIR/target holds the new rootfs.
set -euo pipefail
BS="${1:?bootstrap dir}"
REL="${SFOS_RELEASE:-5.1.0.11}"
T="$BS/target"
B=https://releases.jolla.com

PKGS=(
  # what a real device image gets: Lipstick home, Silica, Jolla apps
  patterns-sailfish-device-configuration-common
  patterns-sailfish-store-applications
  # Jolla Store: works after signing in with a Jolla account in Settings > Accounts
  store-client jolla-settings-accounts-extensions-jolla
  # Phone, Messages and cellular settings, on the simulated mobile network (phonesim and the
  # sfsim-slot ofono plugin, built in configure-rootfs.sh with the devel packages below)
  patterns-sailfish-cellular-apps qt5-qtwidgets-devel qt5-qtxml-devel qt5-qtdbus-devel
  qt5-qtdeclarative-devel qt5-qtnetwork-devel ofono-devel
  # graphics: Mesa llvmpipe on KMS instead of libhybris/hwcomposer
  mesa-llvmpipe mesa-llvmpipe-dri-swrast-driver mesa-llvmpipe-libEGL
  mesa-llvmpipe-libGLESv2 mesa-llvmpipe-libgbm qt5-plugin-platform-eglfs
  # developer access
  openssh-server openssh-clients jolla-developer-mode jolla-settings-system-developermode
  sdk-deploy-rpm qmllive-sailfish rsync gdb strace less vim-minimal htop lsof mce-tools kbd
  zypper
  # on-device app builds (sfsim build): Jolla's native toolchain plus the SDK target's devel set
  gcc gcc-c++ make rpm-build meego-rpm-config cmake
  patterns-sailfish-silica-devel patterns-sailfish-qt5-devel-basic
  # Jolla's Harbour store validator (needs GNU bash instead of busybox's)
  gnu-bash sdk-harbour-rpmvalidator
  # QML-only apps (sailfish-qml launcher), qmlscene, qmllint
  libsailfishapp-launcher qt5-qtdeclarative-qmlscene qt5-qtdeclarative-devel-tools qt5-qtdeclarative-tool-qml
  # artwork for the screen profiles (sfsim device): z1.25 for Jolla C/C2, z1.5 for Jolla Phone
  sailfish-content-graphics-default-z1.25 sailfish-content-graphics-closed-z1.25
  sailfish-content-graphics-default-z1.5 sailfish-content-graphics-closed-z1.5
)

mkdir -p "$T"
sfchroot "$BS" bash -s "$REL" "$B" "${PKGS[@]}" <<'EOS'
set -euo pipefail
REL=$1; B=$2; shift 2
[ -d /target/var/lib/rpm ] || rpm --root /target --initdb
add() { zypper --root /target -n ar -G -f "$B/$2/" "$1" >/dev/null 2>&1 || true; }
add jolla             releases/$REL/jolla/aarch64
add adaptation-common releases/$REL/jolla-hw/adaptation-common/aarch64
add apps              jolla-apps/$REL/aarch64
add sdk               releases/$REL/sdk/aarch64
zypper --root /target -n ref >/dev/null
zypper --root /target -n in --force-resolution "$@"
EOS
echo "rootfs size: $(du -sh "$T" | cut -f1)"
