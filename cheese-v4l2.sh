#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Cheese launcher; PipeWire remains available after the camera-plugin fix.
set -euo pipefail
# Retain X11 rendering for Cheese on the tested KDE Wayland desktop.
export GDK_BACKEND=x11
camera_args=()
if (( $# == 0 )); then
    for namefile in /sys/devices/virtual/video4linux/*/name; do
        [[ -f $namefile ]] || continue
        if [[ $(cat "$namefile") == 'Intel MIPI Camera' ]]; then
            camera_args=(--device="/dev/$(basename "$(dirname "$namefile")")")
            break
        fi
    done
fi
exec /usr/bin/cheese "${camera_args[@]}" "$@"
