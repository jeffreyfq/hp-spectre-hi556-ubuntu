#!/bin/bash
# Keep a successful temporary HI556 test across boots, or remove this installation.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 022
cd -- "$(dirname -- "$0")"
package=hp-hi556/7.0.14.1
src=/usr/src/hp-hi556-7.0.14.1
tree=/var/lib/dkms/hp-hi556
kernel=$(uname -r)
stock=9F2DC501C597DE5DF353513
delayed=2313631B391A80AE6F270C5
dropin=systemd/system/v4l2-relayd@default.service.d/85-hp-hi556-test.conf

fail() { echo "$*" >&2; exit 1; }
remove_sources() {
    for file in Makefile dkms.conf hi556.c; do
        if [[ -f $src/$file ]] && cmp -s "$file" "$src/$file"; then
            rm -- "$src/$file" || return 1
        fi
    done
    rmdir "$src" || return 1
}
remove_module() {
    if [[ -d $tree/7.0.14.1 ]]; then
        dkms remove "$package" --all || return 1
    fi
    depmod -a "$kernel" || return 1
    remove_sources || return 1
}
rollback() {
    trap - EXIT
    echo 'Installation interrupted. Removing the new DKMS files.' >&2
    remove_module || echo "Check dkms status and $src before retrying." >&2
}
[[ $EUID == 0 && ${SUDO_UID:-0} != 0 ]] || fail 'Run with sudo from your normal account.'
[[ $(cat /sys/class/dmi/id/board_name) == 891D ]] || fail 'Expected HP board 891D.'
if [[ $# == 1 && $1 == --undo ]]; then
    [[ -d $src && ! -L $src ]] || fail "Cannot identify $src."
    for file in Makefile dkms.conf hi556.c; do
        cmp -s "$file" "$src/$file" || fail "$src/$file differs. Inspect before removing."
    done
    python3 -I ./relay.py --undo
    remove_module
    modinfo -n hi556
    echo 'Reboot to unload the patched module. The old relay configuration is back in effect.'
    exit 0
fi
[[ $# == 0 ]] || fail 'Use sudo bash install.sh [--undo].'
[[ $kernel == 7.0.0-48-generic && $(uname -m) == x86_64 ]] || fail 'Unexpected kernel or architecture.'
[[ -d /lib/modules/$kernel/build ]] || fail 'Missing matching kernel headers.'
command -v dkms >/dev/null || fail 'DKMS is required.'
[[ $(modinfo -F srcversion hi556) == "$stock" ]] || fail 'Unexpected HI556 driver on disk.'
[[ $(cat /sys/module/hi556/srcversion) == "$delayed" ]] || fail 'Test the delay first.'
[[ -f /run/$dropin && -f /var/lib/hp-hi556-2604-test-v1/passed ]] || fail 'Missing trial relay.'
for path in "$src" "$tree" "/etc/$dropin"; do
    [[ ! -e $path && ! -L $path ]] || fail "Already present. Inspect $path."
done
systemctl is-enabled --quiet v4l2-relayd.service || fail 'Expected enabled relay parent.'
systemctl is-active --quiet v4l2-relayd@default.service || fail 'Trial relay is inactive.'
echo '47b409145d38fb337746be47cce8654a62e683b8e6d65ac6c2289d2fddabf167  hi556.c' | sha256sum --check
mkdir "$src"
trap rollback EXIT
install -m 0644 Makefile dkms.conf hi556.c "$src/"
dkms add "$package"
dkms build "$package" -k "$kernel"
built=("$tree/7.0.14.1/$kernel/x86_64/module/hi556.ko"*)
[[ ${#built[@]} == 1 && $(modinfo -F srcversion "${built[0]}") == "$delayed" ]] || fail 'Unexpected DKMS build.'
dkms install "$package" -k "$kernel"
depmod -a "$kernel"
[[ $(modinfo -n hi556) == */updates/dkms/hi556.ko* && $(modinfo -F srcversion hi556) == "$delayed" ]] || fail 'DKMS module was not selected.'
python3 -I ./relay.py --keep
trap - EXIT
echo 'Installed. Reboot when ready, then run sudo python3 -I check-webcam.py --verify.'
