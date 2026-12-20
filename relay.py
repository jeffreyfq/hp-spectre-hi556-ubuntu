#!/usr/bin/python3
"""HP Spectre HI556 test for Kubuntu 26.04. Run with sudo python3 -I.
Uses verified OEM packages only inside the existing relay. No apt changes.
Use --fetch without sudo first. The default test lasts until reboot. --undo stops it and removes the override.
--keep makes a successful test persistent. Close all camera clients first.
"""
import hashlib
import os
import pwd
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
import xml.etree.ElementTree as ET
UNIT = 'v4l2-relayd@default.service'
TMP = Path('/run/systemd/system')/(UNIT+'.d')/'85-hp-hi556-test.conf'
PERM = Path('/etc/systemd/system')/(UNIT+'.d')/TMP.name
ROOT = Path('/var/lib/hp-hi556-2604-test-v1')
LIB = 'usr/lib/x86_64-linux-gnu'
HERE = Path(__file__).resolve().parent
PKGS = HERE / '.cache' / 'debs'
if HERE == Path('/usr/lib/hp-hi556-camera'):
    # Keep downloads out of the system package tree.
    user = int(os.environ['SUDO_UID']) if os.geteuid() == 0 and 'SUDO_UID' in os.environ else os.getuid()
    PKGS = Path(pwd.getpwuid(user).pw_dir) / '.cache/hp-hi556-camera/debs'
BASE = 'https://ppa.launchpadcontent.net/oem-solutions-group/intel-ipu6/ubuntu/'


def packages():
    lines = (HERE / 'packages.sha256').read_text().splitlines()
    if len(lines) != 24:
        raise ValueError('Unexpected OEM package list')
    for line in lines:
        digest, relative = line.split()
        yield PKGS / Path(relative).name, digest, relative


def fetch():
    import urllib.request
    if os.geteuid() == 0:
        raise SystemExit('Download the archives as a normal user.')
    PKGS.mkdir(parents=True, exist_ok=True)
    for filename, digest, relative in packages():
        if filename.exists() and hashlib.sha256(filename.read_bytes()).hexdigest() == digest:
            continue
        print('Fetching', filename.name, flush=True)
        with urllib.request.urlopen(BASE + relative, timeout=40) as stream:
            data = stream.read(16_000_000)
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError('Unexpected contents for ' + filename.name)
        filename.write_bytes(data)
    print('Verified all 24 OEM packages. No package manager changes.')


def run(*args, **kw):
    return subprocess.run(args, check=True, **kw)


def prepare(dest, account=None):
    for filename, digest, _ in packages():
        if account:
            # Read the user's download as that user, before checking its hash.
            data = run('/usr/bin/head', '-c', '16000000', str(filename), user=account.pw_uid,
                       group=account.pw_gid, extra_groups=[], capture_output=True, timeout=10).stdout
        else:
            data = filename.read_bytes()
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError('Unexpected package contents for '+filename.name)
        with tempfile.NamedTemporaryFile(dir=dest.parent, suffix='.deb') as package:
            package.write(data)
            package.flush()
            run('/usr/bin/dpkg-deb', '--extract', package.name, str(dest))
    cfg = dest/'etc/camera/ipu6ep/libcamhal_profile.xml'
    original = cfg.read_text()
    if original.count('hi556-uf-1,') != 1:
        raise ValueError('Unexpected sensor list')
    cfg.write_text(original.replace('hi556-uf-1,', 'hi556-uf-1,hi556-uf-3,'))
    ET.parse(cfg)
    for item in ['usr/lib/libcamhal/plugins/ipu6ep.so', LIB+'/gstreamer-1.0/libgsticamerasrc.so',
                 'etc/camera/ipu6ep/sensors/hi556-uf.xml', 'etc/camera/ipu6ep/HI556_CJFLE25_ADL.aiqb',
                 'etc/camera/ipu6ep/HI556_1BG502T3_ADL.aiqb']:
        if not (dest/item).is_file():
            raise ValueError(item+' missing')
    (dest/'verified').write_text('HI556 26.04 v1\n')


def config(temporary):
    return f'''# HP Spectre 16 HI556 on IPU6EP port 3
[Service]
BindReadOnlyPaths={ROOT}/usr/lib/libcamhal:/usr/lib/libcamhal
BindReadOnlyPaths={ROOT}/etc/camera/ipu6ep:/etc/camera/ipu6ep
BindReadOnlyPaths={ROOT}/{LIB}/gstreamer-1.0/libgsticamerasrc.so:/{LIB}/gstreamer-1.0/libgsticamerasrc.so
Environment=LD_LIBRARY_PATH={ROOT}/{LIB}
Environment=GST_REGISTRY=/tmp/hi556-test-registry.bin
DeviceAllow=/dev/dma_heap/system rw
Restart={"no" if temporary else "on-failure"}
RestartSec=5s
LimitCORE=0
'''


def write_new(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('x') as f:
        f.write(content)


def ctl(*args):
    run('/usr/bin/systemctl', *args)


def stop_test():
    ctl('stop', UNIT)
    for path in (TMP, PERM):
        if path.exists() and path.read_text() == config(path == TMP):
            path.unlink()
    ctl('daemon-reload')
    if (ROOT/'verified').is_file():
        shutil.rmtree(ROOT)


def logs():
    out = subprocess.run(['/usr/bin/journalctl', '--no-pager', '-b', '-u', UNIT,
                         '--since', '-40s', '-n', '300', '-o', 'cat'], capture_output=True, text=True)
    print('\n'.join([l[:220] for l in out.stdout.splitlines() if 'invalid media format' not in l and any(s in l.lower(
    ) for s in ['hi556', 'error', 'failed', 'denied', 'err]', 'timeout', 'not found', 'no such', 'segv'])][-20:]))


def main():
    mode = sys.argv[1:] or ['--test']
    if mode == ['--fetch']:
        fetch()
        return
    if mode not in (['--test'], ['--undo'], ['--keep']):
        raise SystemExit('Use --fetch, --test, --keep or --undo')
    uid = int(os.environ.get('SUDO_UID', '0'))
    if os.geteuid() != 0 or not uid:
        raise SystemExit('Use sudo from your regular account.')
    acct = pwd.getpwuid(uid)
    os.environ.clear()
    os.environ.update(PATH='/usr/sbin:/usr/bin:/sbin:/bin', HOME='/root', LC_ALL='C')
    os.umask(0o022)
    os.chdir('/')
    for path in (TMP, PERM):
        if path.exists() and path.read_text() != config(path == TMP):
            raise SystemExit('Unrecognized override '+str(path))
    if ROOT.is_symlink() or (ROOT.exists() and
                             (not (ROOT/'verified').is_file() or (ROOT/'verified').read_text() != 'HI556 26.04 v1\n')):
        raise SystemExit('Unrecognized directory '+str(ROOT))
    if mode == ['--undo']:
        if TMP.exists() or PERM.exists() or ROOT.exists():
            stop_test()
        print('Removed test files. Original relay configuration retained and service left stopped.')
        return
    if mode == ['--keep']:
        if not TMP.exists() or not (ROOT/'passed').exists() or PERM.exists():
            raise SystemExit('Run the test successfully first.')
        ctl('is-active', '--quiet', UNIT)
        if Path('/sys/module/hi556/srcversion').read_text().strip() != '2313631B391A80AE6F270C5':
            sys.exit('Expected the tested delayed module in memory.')
        write_new(PERM, config(False))
        try:
            TMP.unlink()
            ctl('daemon-reload')
        except BaseException:
            if not TMP.exists():
                write_new(TMP, config(True))
            PERM.unlink()
            ctl('daemon-reload')
            raise
        print('The tested relay will start at boot. Use --undo to remove it.')
        return
    if TMP.exists() or PERM.exists():
        raise SystemExit('Override already present. Use --undo before retesting.')
    if '16-f1' not in Path('/sys/class/dmi/id/product_name').read_text() or 'VERSION_CODENAME=resolute' not in Path('/etc/os-release').read_text():
        raise SystemExit('Unexpected laptop or OS.')
    if Path('/sys/class/video4linux/video0/name').read_text().strip() != 'Intel MIPI Camera':
        raise SystemExit('Expected Intel MIPI Camera at video0.')
    if not Path('/dev/ipu-psys0').exists():
        raise SystemExit('Missing IPU6 processing device.')
    if subprocess.run(['systemctl', 'is-active', '--quiet', UNIT]).returncode == 0:
        raise SystemExit(
            'Relay already running. Close camera applications and check the service first.')
    if not Path('/etc/camera/ipu6ep').is_dir() or not Path('/'+LIB+'/gstreamer-1.0/libgsticamerasrc.so').exists():
        sys.exit('Missing overlay destinations. This script targets an upgraded 24.10 installation.')
    if not ROOT.exists():
        with tempfile.TemporaryDirectory(dir='/var/lib') as tmp:
            dest = Path(tmp)/'driver'
            dest.mkdir()
            prepare(dest, acct)
            dest.rename(ROOT)
    (ROOT/'passed').unlink(missing_ok=True)
    write_new(TMP, config(True))
    try:
        ctl('daemon-reload')
        subprocess.run(['systemctl', 'reset-failed', UNIT])
        ctl('start', UNIT)
        print('Testing 30 frames as', acct.pw_name, 'without displaying or saving video.', flush=True)
        opts = dict(user=uid, group=acct.pw_gid, extra_groups=os.getgrouplist(acct.pw_name, acct.pw_gid),
                    env={'PATH': '/usr/bin:/bin', 'HOME': acct.pw_dir, 'LC_ALL': 'C'})
        for _ in range(30):
            info = run('v4l2-ctl', '-d', '/dev/video0', '-D',
                       capture_output=True, text=True, **opts).stdout
            if 'Video Capture' in info:
                break
            time.sleep(.3)
        else:
            raise RuntimeError('The relay did not make video0 readable.')
        run('/usr/bin/timeout', '-k', '2', '18', '/usr/bin/gst-launch-1.0', '-q', 'v4l2src',
            'device=/dev/video0', 'num-buffers=30', '!', 'fakesink', 'sync=false', **opts)
        ctl('is-active', '--quiet', UNIT)
        (ROOT/'passed').touch()
        print('PASS: 30 frames delivered through /dev/video0. Temporary until reboot. Next run check-webcam.py --delay.')
    except BaseException as err:
        print('Test failed:', err)
        logs()
        stop_test()
        raise SystemExit('Test override removed. Original relay left stopped.')


if __name__ == '__main__':
    main()
