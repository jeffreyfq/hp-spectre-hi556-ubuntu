# HP Spectre 16 HI556 webcam on Kubuntu 26.04

A workaround for an HP Spectre x360 16-f1xxx that could stream once and then freeze on the next camera open. The Intel IPU6EP relay now uses the kernel 7 capture layout and CSI-2 port 3. The HI556 sensor waits 300 ms after reset. Firefox and Kamoso can use the resulting **Intel MIPI Camera** at `/dev/video0`.

**Verified after reboot on one upgraded laptop.** The source installer persisted the DKMS driver and relay. All six post-reboot camera opens passed with stock PipeWire and direct V4L2. The Debian package remains experimental pending a full installation test. Save work before testing a kernel module.

| Version | Where to start |
| --- | --- |
| Ubuntu 26.04.1, `7.0.0-48-generic` | [Binary prerelease and checksum](https://github.com/jeffreyfq/hp-spectre-hi556-ubuntu/releases/tag/v7.0.14.1-1) · [Files changed and test results](CHANGES.md) |
| Ubuntu 24.10, `6.11.0-29-generic` | [Original 6.11 branch](https://github.com/jeffreyfq/hp-spectre-hi556-ubuntu/tree/ubuntu-24.10-kernel-6.11) |

## Check compatibility first

- HP board `891D`, Intel IPU6EP `8086:465d`, Hynix HI556 sensor, port 3. Ubuntu 26.04 on amd64 with the exact kernel above and matching headers.
- This targets an upgraded installation with Intel camera files, `/dev/ipu-psys0`, enabled `v4l2-relayd.service` and a V4L2 loopback camera already configured. See [the required settings](CHANGES.md). A clean Ubuntu installation may lack these components. The tool checks them and stops if missing.
- Secure Boot was off on the test machine. The trial loads an unsigned module and taints the kernel until reboot. Skip the trial on systems that require signed modules. Review the code and package before running anything as root.
- The existing kernel IPU6 driver and Ubuntu PipeWire 1.6.2 worked. Skip the 6.11 branch's PipeWire backport and Cheese scripts.

## Install the setup tool

Download the `.deb` and its `.sha256` file into the same folder. Open a terminal there and run the following commands one at a time. The package ships a compiled trial driver and matching source. Installing it leaves activation to you.

```sh
sha256sum --check hp-hi556-camera_7.0.14.1-1_amd64.deb.sha256
sudo apt install ./hp-hi556-camera_7.0.14.1-1_amd64.deb
hp-hi556-setup check
```

Continue only if the checks pass. Close all camera apps. Fetch the 24 pinned OEM packages as your desktop user. No repository is added to APT. The test stops the existing relay, briefly opens the camera, reloads the sensor and capture modules, then checks repeated capture. Move a hand in view. Frames are processed in memory.

```sh
hp-hi556-setup fetch
sudo systemctl stop v4l2-relayd@default.service
sudo hp-hi556-setup test
hp-hi556-setup pipewire
```

Expect three opens with 90 changing frames each and a suspended sensor after closing. Try Firefox and Kamoso separately. Select **Intel MIPI Camera**. Close both before continuing. If any test fails, see rollback below.

### Keep a successful trial

Run this before rebooting. The command installs the DKMS driver and saves the relay override. It does not reboot the laptop.

```sh
sudo hp-hi556-setup install
```

Reboot when convenient. Check the installed path, the loaded driver and both capture paths.

```sh
modinfo -n hi556
cat /sys/module/hi556/srcversion
sudo hp-hi556-setup verify
hp-hi556-setup pipewire
```

Expect `updates/dkms/hi556.ko` (possibly compressed) and `2313631B391A80AE6F270C5`. DKMS only targets amd64 Ubuntu `7.0.0-*-generic` kernels with the same stock HI556 source ID. Review changed sources and kernels before porting. Only `7.0.0-48-generic` has been tested. Do not downgrade a newer kernel for this package.

### Roll back

Close camera apps. Run undo **before** removing the package. It stops the relay, removes this setup's overrides and private OEM tree, and removes its DKMS version if installed. Reboot to return to the original driver. Previous relay settings remain, including any existing issues. The download cache is in `~/.cache/hp-hi556-camera/debs`.

```sh
sudo hp-hi556-setup undo
sudo apt remove hp-hi556-camera
```

For troubleshooting, use `journalctl -b -u v4l2-relayd@default.service` and `dkms status`. A camera light that stays on after closing apps is a reason to stop the relay and inspect the log.

## Run directly from this checkout

Run these from the repository root instead of installing the package. The build needs `build-essential`, matching headers and `dkms`. See `build-deb.sh` for runtime dependencies. Use a trusted checkout and build locally.

```sh
python3 -I preflight.py
make
python3 -I relay.py --fetch
sudo systemctl stop v4l2-relayd@default.service
sudo python3 -I relay.py --test
sudo python3 -I check-webcam.py --delay
python3 -I check-webcam.py --pipewire
```

If a successful temporary relay and delayed driver are already running, start here. To persist the trial run `sudo bash install.sh`. After reboot use `sudo python3 -I check-webcam.py --verify` and `python3 -I check-webcam.py --pipewire`. Undo an installed setup with `sudo bash install.sh --undo` and reboot. To undo a temporary trial before installation run `sudo python3 -I check-webcam.py --restore` followed by `sudo python3 -I relay.py --undo`.

Build the Debian package with `bash build-deb.sh` on the target kernel. Output goes to `dist/`. The build uses a temporary directory and excludes Intel packages, captured media and user configuration.

## License and provenance

The [Linux v7.0.14 HI556 source](https://github.com/gregkh/linux/blob/v7.0.14/drivers/media/i2c/hi556.c) retains Intel's copyright and GPL-2.0 identifier. The new scripts and instructions are GPL-2.0-only under [LICENSE](LICENSE). The older PipeWire changes stay on the [6.11 branch](https://github.com/jeffreyfq/hp-spectre-hi556-ubuntu/tree/ubuntu-24.10-kernel-6.11). Intel OEM binaries are downloaded separately and retain their own terms.
