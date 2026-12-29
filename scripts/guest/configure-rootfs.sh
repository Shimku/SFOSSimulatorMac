#!/bin/bash
# Turn the plain package install into a bootable QEMU guest. Runs as root in the builder.
# Usage: configure-rootfs.sh ROOTFS OVERLAY_DIR SSH_PUBKEY_FILE
set -euo pipefail
R="${1:?rootfs}"; OV="${2:?overlay}"; KEY="${3:?pubkey}"
# files from earlier versions of this project
rm -f "$R/etc/systemd/system/sailfish-sim-touch.service" "$R/etc/systemd/system/graphical.target.wants/sailfish-sim-touch.service" "$R/usr/libexec/sailfish-sim/tablet2touch"
# Copy the overlay as root:root; never let the builder's uid leak onto /etc or /var
# (firejail refuses to start apps when /etc/locale.conf has an unknown owner).
cp -R --preserve=mode,timestamps,links --no-preserve=ownership "$OV"/. "$R"/
(cd "$OV" && find . -mindepth 1) | while read -r p; do chown -h root:root "$R/${p#./}"; done
install -d -m700 "$R/root/.ssh"; install -m600 "$KEY" "$R/root/.ssh/authorized_keys"
cp "$KEY" "$R/tmp/sim-key.pub"
# sfsim-gps links against the guest's own glib, so it is compiled inside the rootfs
cp "$OV/../src/sfsim-gps.c" "$R/tmp/sfsim-gps.c"
sfchroot "$R" sh -s "${SFOS_RELEASE:-5.1.0.11}" <<'EOS'
set -e
ldconfig
# ssu ships with release=latest, which does not exist on Jolla's server: pin the real one
# so zypper/pkcon in the simulator can install dependencies from Jolla's repos.
ssu re "$1" >/dev/null
# Device images skip documentation; the simulator keeps it so `sfsim docs` can search Silica.
sed -i 's/^rpm.install.excludedocs = yes/rpm.install.excludedocs = no/' /etc/zypp/zypp.conf
if [ ! -f /usr/share/doc/sailfishsilica-qt5/sailfishsilica.qch ]; then
  zypper -n ref >/dev/null 2>&1 || true
  zypper -n in -f sailfishsilica-qt5-doc libsailfishapp-doc nemo-qml-plugin-notifications-qt5-doc \
    nemo-qml-plugin-dbus-qt5-doc nemo-qml-plugin-configuration-qt5-doc >/dev/null
fi
dconf update 2>/dev/null || true
systemctl enable sshd.socket
# Simulated GPS (sfsim location): a Geoclue provider, and location services switched on
# with the agreement accepted, as if the user had done it in Settings.
gcc -O2 -Wall -o /usr/libexec/sailfish-sim/sfsim-gps /tmp/sfsim-gps.c $(pkg-config --cflags --libs gio-2.0) -lm
strip /usr/libexec/sailfish-sim/sfsim-gps; rm -f /tmp/sfsim-gps.c
printf '[location]\nagreement_accepted=true\nenabled=true\ngps\\enabled=true\nmls\\enabled=true\n' > /etc/location/location.conf
chown root:privileged /etc/location/location.conf; chmod 664 /etc/location/location.conf
# Audio: QtMultimedia's resource-policy plugin asks ohmd for permission to play, and ohmd
# needs a phone's policy package. Without the plugin, Audio/MediaPlayer/SoundEffect just play.
rpm -e --nodeps qt5-qtmultimedia-plugin-resourcepolicy-resourceqt 2>/dev/null || true
# Jolla Store (store-client) brings the OS update checker. The simulator's OS version comes
# from its build, so never offer an OS update inside it.
mkdir -p /etc/systemd/user && ln -sf /dev/null /etc/systemd/user/osupdate-check.timer
# Create defaultuser the way /usr/lib/startup/start-autologin would on first boot,
# queue its first-login oneshots, then mark the first-run wizard as done so the
# emulator boots straight to the home screen.
if ! getent passwd 100000 >/dev/null; then
  groupadd -fg 100000 defaultuser
  useradd -g defaultuser -u 100000 -m defaultuser
  for s in /usr/share/user-managerd/create.d/*.sh; do [ -x "$s" ] && "$s" 100000 || :; done
  populate-oneshot-dir 100000
fi
H=/home/defaultuser
install -d -o 100000 -g 100000 -m700 $H/.ssh $H/.config
install -o 100000 -g 100000 -m600 /tmp/sim-key.pub $H/.ssh/authorized_keys
touch $H/.config/jolla-startupwizard-done $H/.config/jolla-startupwizard-usersession-done
chown 100000:100000 $H/.config/jolla-startupwizard-done $H/.config/jolla-startupwizard-usersession-done
rm -f /tmp/sim-key.pub
# connman keeps per-user technology state; without this the Wired tech stays off
P=$H/.local/share/system/privileged
install -d -o privileged -g privileged -m770 $H/.local $H/.local/share $H/.local/share/system $P
chown 100000:100000 $H/.local $H/.local/share $H/.local/share/system
install -d -m700 $P/connman
printf '[global]\nOfflineMode=false\n\n[Wired]\nEnable=true\nTethering=false\n' > $P/connman/settings
chmod 600 $P/connman/settings
systemctl set-default graphical.target 2>/dev/null || true
: > /etc/machine-id
rm -f /etc/resolv.conf
EOS
for m in dev/pts dev sys proc; do umount "$R/$m" 2>/dev/null || true; done
echo "configured $R"
