#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
(( EUID != 0 )) || { echo 'Run without sudo, as your desktop user.'; exit 1; }
[[ $(pipewire --version | tail -1) == *'1.2.4' ]] || { echo 'This backport is for PipeWire 1.2.4 only.'; exit 1; }
here=$(cd -- "$(dirname -- "$0")" && pwd)
plugin=${1:-"$here/build/libspa-v4l2.so"}
[[ -f $plugin ]] || { echo 'Build the plugin first.'; exit 1; }
root="$HOME/.local/lib/hp-webcam-spa-1.2.4"
config="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
for service in pipewire wireplumber; do
    [[ ! -e "$config/$service.service.d/90-hp-webcam.conf" ]] || { echo "Already installed for $service; run undo.sh first."; exit 1; }
done
system_plugins=$(find /usr/lib -path '*/spa-0.2/v4l2/libspa-v4l2.so' -print -quit)
[[ -n $system_plugins ]] || { echo 'System camera plugin not found.'; exit 1; }
system_plugins=${system_plugins%/v4l2/libspa-v4l2.so}
mkdir -p "$root/v4l2"
install -m 0755 "$plugin" "$root/v4l2/libspa-v4l2.so"
for service in pipewire wireplumber; do
    mkdir -p "$config/$service.service.d"
    printf '[Service]\nEnvironment="SPA_PLUGIN_DIR=%s:%s"\n' "$root" "$system_plugins" > "$config/$service.service.d/90-hp-webcam.conf"
done
systemctl --user daemon-reload
systemctl --user restart pipewire.service wireplumber.service
echo 'Installed the camera plugin override for PipeWire and WirePlumber. It persists across login/reboot.'
