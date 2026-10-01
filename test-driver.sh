#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Temporarily test the Intel hi556 sensor driver with a 300 ms startup wait.
# Does not install a module, alter boot settings, or replace files in /lib/modules.
set -Eeuo pipefail
(( EUID == 0 )) || { echo "Run with sudo bash $0"; exit 1; }
[[ $(uname -r) == 6.11.0-29-generic ]] || { echo 'Kernel changed; rebuild needed.'; exit 1; }
grep -q '16-f1' /sys/class/dmi/id/product_name || { echo 'Unexpected laptop model.'; exit 1; }
here=$(cd -- "$(dirname -- "$0")" && pwd)
exec > >(tee "$here/test-$(date +%Y%m%d-%H%M%S).log") 2>&1
echo 'Checking only the camera privacy switch (not keyboard input).'
python3 - <<'PY'
import fcntl, glob, pathlib, sys
for p in glob.glob('/sys/class/input/input*'):
    if pathlib.Path(p, 'name').read_text().strip() != 'HP WMI camera shutter':
        continue
    for event in glob.glob(p + '/event*'):
        bits = bytearray(8)
        with open('/dev/input/' + pathlib.Path(event).name, 'rb', buffering=0) as fd:
            fcntl.ioctl(fd, 0x8008451b, bits)  # EVIOCGSW(8)
        covered = bool(int.from_bytes(bits, 'little') & (1 << 9))
        print('Camera privacy switch:', 'CLOSED' if covered else 'OPEN')
        if covered:
            sys.exit('Open the camera using its privacy key, then run this test again.')
PY
changed=0
success=0
restore_stock() {
    echo 'Restoring the Ubuntu sensor driver.'
    systemctl stop v4l2-relayd || true
    modprobe -r intel_ipu6_isys || true
    modprobe -r hi556 || true
    modprobe hi556 || true
    modprobe intel_ipu6_isys || true
}
cleanup() {
    rc=$?
    trap - EXIT
    if (( changed && !success )); then restore_stock; fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
systemctl stop v4l2-relayd
echo 'Temporarily unloading the camera capture and sensor modules.'
changed=1
modprobe -r intel_ipu6_isys
modprobe -r hi556
# insmod does not load dependencies. modprobe -r may have unloaded these
# along with the stock sensor, so explicitly restore them before insmod.
for dependency in videodev v4l2_fwnode mc v4l2_async; do
    modprobe "$dependency"
done
insmod "$here/hi556.ko"
modprobe intel_ipu6_isys
echo 'Testing direct capture; frames are discarded. Maximum 45 seconds.'
if ! timeout --kill-after=5s 45s gst-launch-1.0 -e icamerasrc num-buffers=30 ! 'video/x-raw,format=NV12,width=1280,height=720,framerate=30/1' ! fakesink sync=false; then
    echo 'Capture failed. This timing change is not a confirmed fix.'
    journalctl -k -b --no-pager | grep -Ei 'ipu|hi556|3472' | tail -50 || true
    exit 1
fi
echo 'Direct capture succeeded. Testing the virtual webcam with existing relay configuration.'
modprobe v4l2loopback
device=''
for namefile in /sys/devices/virtual/video4linux/*/name; do
    [[ -f $namefile ]] || continue
    if [[ $(cat "$namefile") == 'Intel MIPI Camera' ]]; then
        device="/dev/$(basename "$(dirname "$namefile")")"
        break
    fi
done
[[ -n $device ]] || { echo 'Intel MIPI Camera loopback device not found.'; exit 1; }
systemctl start v4l2-relayd
sleep 2
systemctl is-active --quiet v4l2-relayd
timeout --kill-after=5s 30s gst-launch-1.0 -e v4l2src device="$device" num-buffers=10 ! fakesink sync=false
success=1
echo 'Both capture tests passed. Check the picture in an app using Intel MIPI Camera.'
echo 'This module is temporary. Reboot restores the stock Ubuntu driver.'
echo 'To restore immediately, run: sudo bash the accompanying restore-driver.sh'
