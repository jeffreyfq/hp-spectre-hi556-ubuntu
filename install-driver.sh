#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Persist the tested driver for this exact Ubuntu kernel only.
set -Eeuo pipefail
(( EUID == 0 )) || { echo "Run with sudo bash $0"; exit 1; }
kernel=6.11.0-29-generic
[[ $(uname -r) == "$kernel" ]] || { echo 'Kernel changed; stop and reassess.'; exit 1; }
here=$(cd -- "$(dirname -- "$0")" && pwd)
expected=$(modinfo -F srcversion "$here/hi556.ko")
[[ $(cat /sys/module/hi556/srcversion) == "$expected" ]] || {
    echo 'Run the temporary test successfully before installing this driver.'
    exit 1
}
[[ $(modinfo -F vermagic "$here/hi556.ko") == "$kernel "* ]] || exit 1
destination="/lib/modules/$kernel/updates/hp-webcam/hi556.ko"
if [[ -e $destination ]] && [[ $(modinfo -F srcversion "$destination") != "$expected" ]]; then
    echo 'Another custom webcam driver exists here; stop rather than overwrite it.'
    exit 1
fi
state="$here/install-state"
mkdir -p "$state"
if [[ ! -e $state/relay-enabled-before.txt ]]; then
    systemctl is-enabled v4l2-relayd > "$state/relay-enabled-before.txt" 2>&1 || true
fi
exec > >(tee "$here/install-$(date +%Y%m%d-%H%M%S).log") 2>&1
echo 'Installing the tested module for kernel 6.11.0-29-generic only.'
install -D -m 0644 "$here/hi556.ko" "$destination"
depmod -a "$kernel"
[[ $(modinfo -n hi556) == "$destination" ]] || {
    echo 'Module search did not select the custom driver; run undo-install.sh.'
    exit 1
}
update-initramfs -u -k "$kernel"
systemctl enable v4l2-relayd
echo 'Installed. The current camera remains available; reboot to verify startup.'
echo 'For a different kernel, reassess support and rebuild if still needed.'
