#!/bin/bash
# ./setup.sh [--keep-builder] [--accept-terms] [--erase-phone]
#
# About 12 min, ~2 GB download, ~12 GB free.
# Homebrew: QEMU, 7-Zip.
# Debian arm64 builder VM + Jolla's Sailfish SDK aarch64 target.
# Inside the builder: Sailfish from Jolla's repos, kernel, disk image.
# Deletes the builder unless --keep-builder.
# Window app: ~/Applications/Sailfish Simulator.app
#
# Shows Jolla's Sailfish OS Terms of Use from the download. Type accept.
# --accept-terms if you already did.
# Run again on a Mac already set up, it builds the simulator afresh and erases its phone (apps,
# data, accounts): it asks first, or --erase-phone.
# Packages from releases.jolla.com / releases.sailfishos.org.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
W="$HERE/work"
SFOS=5.1.0.11
TARGET=Sailfish_OS-$SFOS-Sailfish_SDK_Target-aarch64.tar.7z
DEBIAN=https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-arm64.qcow2
TERMS_FILE=./usr/share/jolla-settings/platform-eula/sailfish_termsofuse-en_GB.txt

step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { printf '\033[31msetup: %s\033[0m\n' "$*" >&2; exit 1; }

KEEP=0; ACCEPT=0; ERASE=0
for a in "$@"; do
  case "$a" in
    --keep-builder) KEEP=1 ;;
    --accept-terms) ACCEPT=1 ;;
    --erase-phone) ERASE=1 ;;
    *) die "unknown option $a (options: --keep-builder, --accept-terms, --erase-phone)" ;;
  esac
done

step "Checking this Mac"
[ "$(uname -m)" = arm64 ] || die "this needs an Apple Silicon (M-series) Mac"
sysctl -n kern.hv_support | grep -q 1 || die "the Hypervisor framework is not available"
free_gb=$(df -g "$HERE" | awk 'NR==2 {print $4}')
[ "$free_gb" -ge 12 ] || die "need about 12 GB free disk during setup, have ${free_gb} GB"
command -v brew >/dev/null || die "Homebrew is required: https://brew.sh"
# already set up here: a new image replaces the one the phone's disk is built on
# (only a simulator from this folder: QEMU's command line names its disk here)
if ps -axo command= | grep -F -- "$W/vm/" | grep -qE "^qemu-system-aarch64 -name Sailfish "; then
  die "the simulator is running: stop it first (sfsim stop), then run setup again"
fi
if [ -f "$W/vm/user.qcow2" ] && [ $ERASE = 0 ]; then
  echo "A simulator is already set up here. Setup builds it again from scratch, which erases its phone:"
  echo "the apps installed on it, their data, and any accounts signed in. Your project folders stay."
  if [ -t 0 ] && [ -t 1 ]; then
    read -r -p "Type 'erase' to go on: " answer
    [ "$answer" = erase ] || die "nothing changed"
  else
    die "a simulator is already set up here; to build it again and erase its phone, pass --erase-phone"
  fi
fi
# the builder VM's ssh port
if ! pgrep -f "name sfbuilder" >/dev/null && nc -z -w1 127.0.0.1 2222 2>/dev/null; then
  who=$(lsof -nP -iTCP:2222 -sTCP:LISTEN 2>/dev/null | awk 'NR==2 {print $1}')
  die "port 2222, which the builder VM uses, is taken by another program${who:+ ($who)}; stop it and run setup again"
fi
echo "ok: $(sw_vers -productName) $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string), ${free_gb} GB free"

step "Installing QEMU and 7-Zip (Homebrew)"
for f in qemu sevenzip; do brew list --formula "$f" >/dev/null 2>&1 || brew install "$f"; done
qemu-system-aarch64 --version | head -1

mkdir -p "$W"/{dl,builder,keys,vm} "$HERE/logs"
[ -f "$W/keys/id_ed25519" ] || ssh-keygen -q -t ed25519 -N "" -C sailfish-sim -f "$W/keys/id_ed25519"

step "Downloading the builder image and the Sailfish SDK target"
echo "Sailfish OS comes from Jolla's servers under Jolla's terms (https://jolla.com/sailfish-eula/);"
echo "you will read and accept them (and note the Sailfish SDK developer agreement) before anything is built."
cd "$W/dl"
if [ ! -f debian-arm64.qcow2 ]; then
  curl -fL --progress-bar -o debian-arm64.qcow2.part "$DEBIAN" || die "could not download $DEBIAN"
  mv debian-arm64.qcow2.part debian-arm64.qcow2
fi
if [ ! -f "$TARGET" ]; then
  curl -fL --progress-bar -o "$TARGET.part" "https://releases.sailfishos.org/sdk/targets/$TARGET" ||
    die "could not download the Sailfish SDK target from releases.sailfishos.org"
  mv "$TARGET.part" "$TARGET"
fi
curl -fsSL -o "$TARGET.md5sum" "https://releases.sailfishos.org/sdk/targets/$TARGET.md5sum"
[ "$(md5 -q "$TARGET")" = "$(cut -d' ' -f1 "$TARGET.md5sum")" ] || die "$TARGET is corrupt; delete it and rerun"
echo "ok"

step "Jolla's Sailfish OS Terms of Use"
# the same text a Sailfish phone shows, read from the download (not shipped with this project)
TERMS="$W/dl/sailfish-terms-of-use.txt"
{ 7zz x -so "$TARGET" 2>/dev/null | tar -xOf - "$TERMS_FILE" > "$TERMS.part"; } 2>/dev/null || true
[ -s "$TERMS.part" ] && mv "$TERMS.part" "$TERMS" || die "could not read the terms from $TARGET; delete it and rerun"
version=$(grep -m1 '^Last updated' "$TERMS" || echo "undated")
if [ "$(cat "$W/terms-accepted" 2>/dev/null)" = "$version" ]; then
  echo "already accepted ($version)"
else
  echo "Sailfish OS is Jolla's software, licensed for personal, non-commercial use. This project only"
  echo "downloads and assembles it on your Mac; to use it you must accept Jolla's Sailfish OS Terms"
  echo "of Use ($version), saved in $TERMS"
  echo "The SDK target also comes under Jolla's Sailfish SDK developer agreement (the one Jolla's own"
  echo "installer shows; https://releases.sailfishos.org/sdk/): it lets you use the SDK to develop and"
  echo "test your own apps, and does not allow redistributing or modifying it. Typing 'accept' covers both."
  if [ $ACCEPT = 1 ]; then
    echo "accepted (--accept-terms)"
  elif [ -t 0 ] && [ -t 1 ]; then
    read -r -p "Press Return to read them (Space scrolls, q closes) " _
    fold -s -w 100 "$TERMS" | less
    read -r -p "Type 'accept' to accept Jolla's terms and continue: " answer
    [ "$answer" = accept ] || die "terms not accepted; nothing was built (the downloads are in $W/dl)"
  else
    die "run ./setup.sh in a terminal to read and accept Jolla's terms, or pass --accept-terms if you already have"
  fi
  echo "$version" > "$W/terms-accepted"
fi

step "Starting the builder VM"
cd "$W/builder"
if [ ! -f builder.qcow2 ]; then
  qemu-img create -q -f qcow2 -F qcow2 -b ../dl/debian-arm64.qcow2 builder.qcow2 20G
  mkdir -p seedsrc
  cat > seedsrc/user-data <<EOF
#cloud-config
hostname: sfbuilder
users:
  - name: builder
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    ssh_authorized_keys:
      - $(cat "$W/keys/id_ed25519.pub")
package_update: true
packages: [build-essential, flex, bison, bc, libssl-dev, libelf-dev, cpio, rsync, e2fsprogs, 7zip, python3, qemu-utils, xz-utils, curl]
growpart: {mode: auto, devices: ['/']}
EOF
  printf 'instance-id: sfbuilder-1\nlocal-hostname: sfbuilder\n' > seedsrc/meta-data
  rm -f seed.iso; hdiutil makehybrid -quiet -o seed.iso -iso -joliet -default-volume-name cidata seedsrc
fi
pgrep -f "name sfbuilder" >/dev/null || (nohup "$HERE/scripts/builder-vm.sh" > "$HERE/logs/builder-qemu.log" 2>&1 &)
for _ in $(seq 1 120); do
  "$HERE/scripts/bssh" true 2>/dev/null && break
  pgrep -f "name sfbuilder|scripts/builder-vm.sh" >/dev/null || die "builder QEMU exited: $(tail -2 "$HERE/logs/builder-qemu.log")"
  sleep 2
done
"$HERE/scripts/bssh" true || die "builder did not come up; see logs/builder-serial.log"
echo "waiting for the builder to install its tools (first run: a few minutes)..."
"$HERE/scripts/bssh" 'cloud-init status --wait >/dev/null 2>&1; cloud-init status' | grep -q done || die "builder provisioning failed; see logs/builder-serial.log"
"$HERE/scripts/bssh" "test -f /tmp/$TARGET" || scp -q -i "$W/keys/id_ed25519" -P 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "$W/dl/$TARGET" builder@127.0.0.1:/tmp/

step "Building Sailfish OS $SFOS (packages from Jolla's repos, kernel, disk image)"
"$HERE/scripts/build-image.sh" 2>&1 | tee "$HERE/logs/build.log"
[ -f "$W/vm/sailfish.qcow2" ] || die "image build failed; see logs/build.log"
rm -f "$W/vm/user.qcow2" "$W/vm/user.quickboot"

if [ $KEEP = 0 ]; then
  step "Removing the builder"
  "$HERE/scripts/bssh" 'sudo poweroff' 2>/dev/null || true
  for _ in $(seq 1 30); do pgrep -f "name sfbuilder" >/dev/null || break; sleep 1; done
  rm -f "$W/builder/builder.qcow2" "$W/builder/seed.iso"
fi

step "Building the Sailfish Simulator app"
app=""
if command -v swiftc >/dev/null 2>&1; then
  app=$("$HERE/scripts/build-app.sh" ${SFSIM_APP_DIR:+"$SFSIM_APP_DIR"} | tail -1) && echo "installed $app"
else
  echo "skipped: no Swift compiler. Install Apple's command line tools (xcode-select --install) and run scripts/build-app.sh"
fi

step "Done"
if [ -z "${SFSIM_NO_LINK:-}" ] && ln -sf "$HERE/sfsim" "$(brew --prefix)/bin/sfsim" 2>/dev/null; then echo "sfsim is on your PATH"; else echo "run $HERE/sfsim (or add it to your PATH)"; fi
cat <<EOF

Next:
  sfsim selftest          about 2 minutes
  sfsim new "My App"      then: cd my-app && sfsim run
EOF
if [ -n "$app" ] && [ -d "$app" ]; then echo "  Sailfish Simulator      $(dirname "$app")"; fi
