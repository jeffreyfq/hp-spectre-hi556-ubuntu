#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Limit the workaround to Cheese: direct V4L2 camera access and X11 rendering.
set -euo pipefail
cache="${XDG_CACHE_HOME:-$HOME/.cache}/cheese-v4l2"
plugins="$cache/plugins"
system_plugins=$(pkg-config --variable=pluginsdir gstreamer-1.0)
[[ -d $system_plugins ]] || { echo 'GStreamer plugin directory not found.' >&2; exit 1; }
mkdir -p "$plugins"
for plugin in "$system_plugins"/*.so; do
    [[ -e $plugin ]] || continue
    [[ ${plugin##*/} != libgstpipewire.so ]] || continue
    ln -sfn "$plugin" "$plugins/${plugin##*/}"
done
rm -f "$plugins/libgstpipewire.so"
export GDK_BACKEND=x11
export GST_PLUGIN_SYSTEM_PATH="$plugins"
export GST_PLUGIN_SYSTEM_PATH_1_0="$plugins"
export GST_PLUGIN_PATH=''
export GST_PLUGIN_PATH_1_0=''
export GST_REGISTRY="$cache/registry.bin"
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
