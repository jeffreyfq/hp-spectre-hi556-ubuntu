#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
(( EUID != 0 )) || { echo 'Run without sudo.'; exit 1; }
applications="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
for path in "$HOME/.local/bin/cheese" "$applications/org.gnome.Cheese.desktop"; do
    if [[ -e $path.before-webcam-fix ]]; then
        mv "$path.before-webcam-fix" "$path"
    elif [[ -e $path ]] && grep -qE 'cheese-v4l2|/\.local/bin/cheese' "$path"; then
        rm -- "$path"
    fi
done
if command -v update-desktop-database >/dev/null; then
    update-desktop-database "$applications"
fi
echo 'Removed the Cheese-specific launcher workaround.'
