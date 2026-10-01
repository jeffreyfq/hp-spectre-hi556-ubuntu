#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Run as the desktop user, without sudo.
set -euo pipefail
(( EUID != 0 )) || { echo 'Run this installer without sudo.'; exit 1; }
here=$(cd -- "$(dirname -- "$0")" && pwd)
local_bin="$HOME/.local/bin"
applications="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$local_bin" "$applications"
for path in "$local_bin/cheese" "$applications/org.gnome.Cheese.desktop"; do
    if [[ -e $path ]] && [[ ! -e $path.before-webcam-fix ]]; then
        cp -a "$path" "$path.before-webcam-fix"
    fi
done
install -m 0755 "$here/cheese-v4l2.sh" "$local_bin/cheese"
python3 - "$local_bin/cheese" "$applications/org.gnome.Cheese.desktop" <<'PY'
from pathlib import Path
import sys
source = Path('/usr/share/applications/org.gnome.Cheese.desktop').read_text()
command = sys.argv[1].replace('\\', '\\\\').replace('"', '\\"').replace('`', '\\`').replace('$', '\\$')
command = command.replace('%', '%%')
lines = []
for line in source.splitlines():
    if line.startswith('Exec='):
        line = f'Exec="{command}"'
    elif line.startswith('DBusActivatable='):
        line = 'DBusActivatable=false'
    lines.append(line)
Path(sys.argv[2]).write_text('\n'.join(lines) + '\n')
PY
if command -v update-desktop-database >/dev/null; then
    update-desktop-database "$applications"
fi
echo 'Installed the Cheese launcher for your user account.'
echo 'Close Cheese before reopening it. In an existing Bash terminal, run: hash -r'
