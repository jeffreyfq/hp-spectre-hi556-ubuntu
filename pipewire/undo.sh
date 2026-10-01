#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
(( EUID != 0 )) || { echo 'Run without sudo.'; exit 1; }
for service in pipewire wireplumber; do
    rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$service.service.d/90-hp-webcam.conf"
done
systemctl --user daemon-reload
systemctl --user restart pipewire.service wireplumber.service
echo 'Restored the packaged PipeWire camera plugin.'
