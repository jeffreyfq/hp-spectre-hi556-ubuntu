#!/usr/bin/python3
"""Read-only compatibility checks, without activating the camera."""
import os
import subprocess
from pathlib import Path


def value(path):
    p = Path(path)
    return p.read_text().strip() if p.is_file() else ''


def check():
    pci = Path('/sys/bus/pci/devices/0000:00:05.0')
    expected = {'VIDEOSRC': 'icamerasrc buffer-count=7', 'FORMAT': 'NV12',
                'WIDTH': '1280', 'HEIGHT': '720', 'FRAMERATE': '30/1',
                'CARD_LABEL': 'Intel MIPI Camera'}
    settings = value('/etc/v4l2-relayd.d/default.conf').splitlines()
    tests = {
        'Ubuntu 26.04': 'VERSION_CODENAME=resolute' in value('/etc/os-release'),
        'HP Spectre 16-f1xxx, board 891D': value('/sys/class/dmi/id/board_name') == '891D'
        and '16-f1' in value('/sys/class/dmi/id/product_name'),
        'Kernel 7.0.0-48-generic on amd64': os.uname().release == '7.0.0-48-generic'
        and os.uname().machine == 'x86_64',
        'Intel IPU6EP 8086:465d': (value(pci/'vendor'), value(pci/'device')) == ('0x8086', '0x465d'),
        'HI556 sensor': any(value(p).startswith('hi556 ') for p in
                            Path('/sys/class/video4linux').glob('v4l-subdev*/name')),
        'IPU6 processing device': Path('/dev/ipu-psys0').exists(),
        'Intel MIPI Camera at /dev/video0': value('/sys/class/video4linux/video0/name') == 'Intel MIPI Camera',
        'Relay configuration': all(f'{k}={v}' in settings for k, v in expected.items()),
        'Existing Intel camera files': Path('/etc/camera/ipu6ep').is_dir() and
        Path('/usr/lib/x86_64-linux-gnu/gstreamer-1.0/libgsticamerasrc.so').is_file(),
        'Relay enabled': subprocess.run(['systemctl', 'is-enabled', '--quiet',
                                         'v4l2-relayd.service']).returncode == 0,
    }
    for name, passed in tests.items():
        print('OK  ' if passed else 'FAIL', name)
    if not all(tests.values()):
        raise SystemExit('Unsupported setup. See README.md before proceeding.')


if __name__ == '__main__':
    check()
