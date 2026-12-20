#!/usr/bin/python3
"""HP 891D camera diagnostic. Requires the temporary 26.04 Intel relay test.
No files are installed. No images are displayed or saved. Kernel changes last
until reboot. To go back now, use --restore with camera apps closed.
--delay directly tests the unsigned 300 ms module after a known stock failure.
"""
import hashlib
import os
import pwd
import sys
import tempfile
import time
import subprocess as sp
from pathlib import Path as P
unit = 'v4l2-relayd@default.service'
stock = '9F2DC501C597DE5DF353513'
delayed = '2313631B391A80AE6F270C5'
driver = P(__file__).resolve().parent/'hi556.ko'
sensor = P('/sys/module/hi556/srcversion')


def run(*cmd, **kwargs):
    return sp.run(cmd, check=True, **kwargs)


def ctl(*cmd):
    run('systemctl', *cmd, unit)


def read(p):
    return P(p).read_text().strip()


def wait_idle():
    for _ in range(30):
        sensors = [p.parent for p in P(
            '/sys/class/video4linux').glob('v4l-subdev*/name') if read(p).startswith('hi556 ')]
        if len(sensors) == 1 and read(sensors[0]/'device/power/runtime_status') == 'suspended':
            return True
        time.sleep(.25)
    return False


def sample(source, account, count=90):
    # Reduce to luma thumbnails inside GStreamer. Keep only checksums for comparison.
    cmd = ['timeout', '-k', '2', '12', 'gst-launch-1.0', '-q']+source+[
        'num-buffers='+str(count), '!', 'videoconvertscale', '!',
        'video/x-raw,width=160,height=90,format=GRAY8', '!', 'fdsink', 'fd=1', 'sync=false']
    opts = {}
    if account:
        opts = dict(user=account.pw_uid, group=account.pw_gid,
                    extra_groups=os.getgrouplist(account.pw_name, account.pw_gid),
                    env={'HOME': account.pw_dir, 'LC_ALL': 'C', 'PATH': '/usr/bin:/bin'})
    start = time.monotonic()
    result = sp.run(cmd, stdout=sp.PIPE, **opts)
    data = result.stdout
    size = 160*90
    n = len(data)//size
    hashes = [hashlib.sha256(data[i*size:(i+1)*size]).digest() for i in range(n)]
    print(f'{n}/{count} frames, {len(set(hashes))} distinct, {time.monotonic()-start:.1f} s', flush=True)
    return (result.returncode == 0 and n == count and
            len(set(hashes[:30])) > 5 and len(set(hashes[-30:])) > 5)


def test(account):
    sp.run(['systemctl', 'reset-failed', unit], stderr=sp.DEVNULL)
    ctl('start')
    for _ in range(40):
        if read('/sys/devices/virtual/video4linux/video0/state') == 'capture':
            break
        time.sleep(.25)
    else:
        print('No readable virtual camera.')
        return False
    for i in range(3):
        print('Camera open', i+1, flush=True)
        if not sample(['v4l2src', 'device=/dev/video0'], account):
            return False
        if i == 0:
            time.sleep(.3)
        elif i == 1:
            time.sleep(4)
    if not wait_idle():
        print('Camera did not suspend after the last close.')
        return False
    ctl('is-active', '--quiet')
    return True


def switch(path=None):
    # Avoid unloading unrelated dependencies. Never force module removal.
    run('rmmod', 'intel_ipu6_isys')
    try:
        run('rmmod', 'hi556')
        if path is not None:
            run('insmod', path)
        else:
            run('modprobe', 'hi556')
    finally:
        if not sensor.exists():
            run('modprobe', 'hi556')
        run('modprobe', 'intel_ipu6_isys')
        run('udevadm', 'settle', '--timeout=10')
    if read(sensor) != (delayed if path else stock):
        raise RuntimeError('Unexpected sensor module')
    time.sleep(1)


def test_pipewire():
    if os.geteuid() == 0:
        sys.exit('Run this test as the desktop user without sudo.')
    import json
    objects = json.loads(run('pw-dump', capture_output=True).stdout)
    nodes = [obj['info']['props']['node.name'] for obj in objects
             if obj['type'] == 'PipeWire:Interface:Node' and
             obj['info']['props'].get('object.path') == 'v4l2:/dev/video0' and
             obj['info']['props'].get('media.class') == 'Video/Source']
    if len(nodes) != 1 or read('/sys/class/video4linux/video0/name') != 'Intel MIPI Camera':
        sys.exit('Expected one Intel MIPI camera source in PipeWire.')
    if not wait_idle():
        sys.exit('Close camera apps before testing.')
    for delay in (.3, 4, 0):
        if not sample(['pipewiresrc', 'target-object=' + nodes[0]], None):
            sys.exit('PipeWire capture failed.')
        time.sleep(delay)
    if not wait_idle():
        sys.exit('Camera did not suspend after closing.')
    print('PipeWire passed three opens. Sensor suspended.')


def main():
    if sys.argv[1:] == ['--pipewire']:
        test_pipewire()
        return
    if os.geteuid() != 0 or not int(os.getenv('SUDO_UID', '0')):
        sys.exit('Run with sudo python3 -I')
    account = pwd.getpwuid(int(os.environ['SUDO_UID']))
    os.environ.clear()
    os.environ.update(PATH='/usr/sbin:/usr/bin:/sbin:/bin', HOME='/root', LC_ALL='C')
    os.chdir('/')
    if os.uname().release != '7.0.0-48-generic' or read('/sys/class/dmi/id/board_name') != '891D':
        sys.exit('This test is only for HP 891D on kernel 7.0.0-48-generic.')
    if sys.argv[1:] == ['--restore']:
        if run('modinfo', '-F', 'srcversion', 'hi556', text=True, capture_output=True).stdout.strip() != stock:
            sys.exit('For a DKMS installation, use sudo bash install.sh --undo and reboot.')
        ctl('stop')
        if read(sensor) == delayed:
            switch()
        print('Relay stopped. Sensor module:', read(sensor))
        return
    direct = sys.argv[1:] == ['--delay']
    if sys.argv[1:] not in ([], ['--verify']) and not direct:
        sys.exit('Unexpected option')
    if sys.argv[1:] == ['--verify']:
        if not wait_idle():
            sys.exit('Close all camera apps before verification.')
        if not test(account):
            ctl('stop')
            sys.exit('Repeated capture failed. Close all camera apps and check the relay log.')
        print('Repeated capture passed.')
        return
    if not P('/run/systemd/system/'+unit+'.d/85-hp-hi556-test.conf').exists():
        sys.exit('Temporary Intel relay configuration not present. Stop and review.')
    if read(sensor) not in (stock, delayed):
        sys.exit('Unexpected HI556 module.')
    if read('/sys/devices/virtual/video4linux/video0/name') != 'Intel MIPI Camera':
        sys.exit('Unexpected video device.')
    ctl('stop')
    if not wait_idle():
        sys.exit('Sensor is busy. Close all camera apps first.')
    ok = False
    changed = False
    try:
        if not direct or read(sensor) == delayed:
            print('Testing current sensor driver. Move your hand in front of the lens.')
            ok = test(account)
            if ok:
                print('PASS. Relay left ready. Check one app at a time.')
                return
            ctl('stop')
            if read(sensor) != stock or not wait_idle():
                sys.exit('No further changes. Inspect the relay log.')
            print('The current driver failed the repeated capture test.')
            print('Optional: temporarily load an unsigned HI556 module with a 300 ms delay.')
            print('This taints the running kernel until reboot. Save open work first.')
            if input('Type DELAY to test it, or press Enter to leave the camera off: ') != 'DELAY':
                return
        print('Testing unsigned HI556 module for this boot only.', flush=True)
        data = driver.read_bytes()
        # The binary hash varies with the build directory. Verify the locally built
        # copy against the tested source ID and the running kernel before loading.
        if hashlib.sha256(driver.with_name('hi556.c').read_bytes()).hexdigest() != '47b409145d38fb337746be47cce8654a62e683b8e6d65ac6c2289d2fddabf167':
            sys.exit('Sensor source has changed. Review before building.')
        with tempfile.TemporaryDirectory(dir='/run', prefix='hi556-') as folder:
            # insmod needs a file with no open writers. write_bytes closes it.
            mod = P(folder)/'hi556.ko'
            mod.write_bytes(data)
            mod.chmod(0o400)
            for field, expected in [('name', 'hi556'), ('srcversion', delayed), ('vermagic', os.uname().release)]:
                value = run('modinfo', '-F', field, str(mod),
                            capture_output=True, text=True).stdout.split()[0]
                if value != expected:
                    sys.exit('Mismatch in module '+field)
            changed = True
            switch(str(mod))
        print('Testing 300 ms startup delay.')
        ok = test(account)
        if ok:
            print('PASS with delay. Temporary until reboot. Check applications individually.')
        else:
            sys.exit('Delay did not resolve the stream. Restoring the stock driver.')
    finally:
        if not ok:
            ctl('stop')
            if changed and sensor.exists() and read(sensor) == delayed:
                switch()
            print('Camera relay stopped.')


if __name__ == '__main__':
    try:
        main()
    except (sp.CalledProcessError, OSError, RuntimeError) as exc:
        print('Camera test error:', exc, file=sys.stderr)
        print('Loaded HI556:', read(sensor) if sensor.exists() else 'not loaded', file=sys.stderr)
        sys.exit(1)
