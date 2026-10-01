#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -Eeuo pipefail
(( EUID == 0 )) || { echo "Run with sudo bash $0"; exit 1; }
kernel=6.11.0-29-generic
here=$(cd -- "$(dirname -- "$0")" && pwd)
destination="/lib/modules/$kernel/updates/hp-webcam/hi556.ko"
if [[ -e $destination ]]; then
    [[ $(modinfo -F srcversion "$destination") == $(modinfo -F srcversion "$here/hi556.ko") ]] || {
        echo 'Custom driver changed since installation; stop and inspect it.'
        exit 1
    }
    rm -- "$destination"
    rmdir "/lib/modules/$kernel/updates/hp-webcam" 2>/dev/null || true
    depmod -a "$kernel"
    update-initramfs -u -k "$kernel"
fi
systemctl stop v4l2-relayd
if [[ -f $here/install-state/relay-enabled-before.txt ]] &&
   grep -qx disabled "$here/install-state/relay-enabled-before.txt"; then
    systemctl disable v4l2-relayd
fi
if [[ $(uname -r) == "$kernel" ]]; then
    bash "$here/restore-driver.sh"
fi
echo 'Custom driver installation removed; Ubuntu module files were preserved.'
