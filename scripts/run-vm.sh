#!/bin/bash
# Boot the Sailfish OS guest on QEMU + HVF.
#   run-vm.sh [--headless] [--disk FILE] [--ssh-port N] [--share DIR] [--screen WxH] [--kargs A,B]
#             [--loadvm TAG]
# DIR (default ~/SailfishShare) appears in the guest at /home/defaultuser/Shared
# Serial log: logs/serial.log   Sockets (QMP, monitor, serial, VNC for the app): /tmp/sfsim-$UID/
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
VM="$HERE/work/vm"
SOCK="/tmp/sfsim-$(id -u)"; mkdir -p "$SOCK"   # macOS caps socket paths at 104 bytes
DISK="$VM/sailfish.qcow2"; DISPLAY_OPT="cocoa"; SSH_PORT=2223
SHARE="${SFSIM_SHARE:-$HOME/SailfishShare}"
SCREEN=720x1600; KARGS=""; LOADVM=""
while [ $# -gt 0 ]; do
  case "$1" in
    --headless) DISPLAY_OPT=none ;;
    --disk) DISK="$2"; shift ;;
    --ssh-port) SSH_PORT="$2"; shift ;;
    --share) SHARE="$2"; shift ;;
    --screen) SCREEN="$2"; shift ;;
    --kargs) KARGS="$(echo "$2" | tr ',' ' ')"; shift ;;
    --loadvm) LOADVM="-loadvm $2"; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac; shift
done
mkdir -p "$HERE/logs" "$SHARE"
# Sound to the Mac's speakers. One output stream only: no microphone, so macOS never asks.
# The kernel's test battery (sfsim battery changes it later): full, on battery
BATTERY="test_power.battery_capacity=100 test_power.ac_online=off test_power.usb_online=off test_power.battery_status=discharging"
# Intel HD Audio rather than virtio-sound: QEMU cannot save a VM with virtio-sound (quick boot).
if [ "${SFSIM_AUDIO:-1}" = 1 ]; then
  AUDIO="-audiodev ${SFSIM_AUDIODEV:-coreaudio},id=snd0,in.voices=0 -device intel-hda -device hda-output,audiodev=snd0"
else
  AUDIO="-audiodev none,id=snd0"
fi
exec qemu-system-aarch64 \
  -name Sailfish -M virt -accel hvf -cpu host -smp ${SFSIM_CPUS:-4} -m 3G \
  -kernel "$VM/Image" \
  -append "root=/dev/vda rw console=ttyAMA0 video=Virtual-1:$SCREEN loglevel=4 audit=0 $BATTERY $KARGS" \
  -drive if=virtio,format=qcow2,discard=unmap,file="$DISK" \
  -device virtio-gpu-pci,xres=${SCREEN%x*},yres=${SCREEN#*x} \
  -device qemu-xhci -device usb-tablet -device usb-kbd \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22,hostfwd=tcp:127.0.0.1:10234-:10234 \
  -device virtio-rng-pci \
  $AUDIO \
  -virtfs local,path="$SHARE",mount_tag=share,security_model=mapped-xattr,id=share0 \
  -display "$DISPLAY_OPT" \
  -chardev socket,id=ser0,path="$SOCK/serial.sock",server=on,wait=off,logfile="$HERE/logs/serial.log" \
  -serial chardev:ser0 \
  -monitor unix:"$SOCK/monitor.sock",server=on,wait=off \
  -qmp unix:"$SOCK/qmp.sock",server=on,wait=off \
  -vnc unix:"$SOCK/vnc.sock" $LOADVM
