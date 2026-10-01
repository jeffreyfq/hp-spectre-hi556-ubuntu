# HP Spectre hi556 webcam on Ubuntu 24.10

A tested workaround for the integrated webcam on an **HP Spectre x360 16-f1xxx**, using Intel IPU6 and a Hynix hi556 sensor. The kernel recognized the camera, but capture timed out until the sensor startup delay was increased.

**Verified:** direct capture, capture through the virtual webcam, and a clear live picture in a camera application. Permanent installation and capture after reboot were also verified. Cheese needed the separate launcher workaround below after reboot.

## Tested system

| Component | Tested value |
| --- | --- |
| Laptop | HP Spectre x360 2-in-1 16-f1xxx, board 891D |
| BIOS | F.16 |
| OS | Ubuntu 24.10 |
| Kernel | `6.11.0-29-generic` |
| Camera processor | Intel Alder Lake IPU6, PCI `8086:465d` |
| Sensor | Hynix hi556, ACPI `INT3537`, CSI port 3, two lanes |
| Secure Boot | Disabled |
| Compiler | GCC 14 |

Ubuntu 24.10 reached end of support on July 10, 2025. This repository records a workaround for that existing system. It does not establish support for other laptops, kernel versions, or Ubuntu releases.

## Source and change

`hi556.c` comes from [Intel's official ipu6-drivers repository](https://github.com/intel/ipu6-drivers/blob/71bddb5158fb7f0bd244ad7aa6b2efab024531a7/drivers/media/i2c/hi556.c), commit `71bddb5158fb7f0bd244ad7aa6b2efab024531a7`.

The sole driver change is in `hi556_power_on()`:

```diff
- msleep_interruptible(25);
+ /* HP Spectre test: allow the camera bridge to finish powering up. */
+ msleep(300);
```

See `hi556-startup-delay.patch` for the exact diff. Intel's source revision is newer than the stock Ubuntu sensor module; this is not an exact-source rebuild of that installed module.

[The driver bug for this exact HP model](https://bugzilla.redhat.com/show_bug.cgi?id=2333647) reports that the camera needs at least 200 ms for its handshake and startup. The [modern INT3472 patch](https://gitlab.com/cki-project/kernel-ark/-/merge_requests/4650) extends the handshake regulator delay. Ubuntu 6.11 uses an older GPIO handshake implementation, so this workaround instead waits 300 ms in the sensor driver after power and reset signals. It is an adaptation of the timing fix, rather than the literal modern upstream patch.

## Required camera software

The successful test used Ubuntu's packaged IPU6 modules and the legacy Intel camera HAL pipeline:

- `linux-modules-ipu6-6.11.0-29-generic`
- `libcamhal0` and `libcamhal-common`
- `gstreamer1.0-icamera`
- `v4l2-relayd` and `v4l2loopback-dkms`
- `gstreamer1.0-tools` and `v4l-utils`
- `linux-headers-6.11.0-29-generic`, `make`, and `gcc-14`

Camera packages were available from the already-configured `oem-solutions-group/intel-ipu6` PPA for **oracular**. Repositories are not added by these scripts. Verify package availability and release compatibility before installing.

The system also needed missing HAL and GStreamer packages restored, deleted relay files restored, and `hi556-uf-3` added to `availableSensors` in `/etc/camera/ipu6ep/libcamhal_profile.xml` alongside `hi556-uf-1`. Back up that file before editing. Its sensor templates already use the selected CSI port dynamically.

The packaged HAL configures `/etc/v4l2-relayd` with:

```sh
VIDEOSRC="icamerasrc buffer-count=7"
FORMAT=NV12
WIDTH=1280
HEIGHT=720
FRAMERATE=30/1
CARD_LABEL="Intel MIPI Camera"
```

The loopback options in `/etc/modprobe.d/v4l2-relayd.conf` must match:

```text
options v4l2loopback exclusive_caps=1 card_label="Intel MIPI Camera"
```

The installed package supplies `/usr/lib/modules-load.d/v4l2-relayd.conf` containing `v4l2loopback`. The test assumes these existing camera settings are in place; it does not configure the entire camera stack.

## Build and temporarily test

These scripts intentionally check the tested laptop family and exact kernel. Review and adapt them before trying another system.

```sh
make
sudo bash test-driver.sh
```

Close camera applications and open the camera privacy shutter first. The script reads only the HP camera shutter input device's switch state, loads media dependencies, temporarily replaces the running sensor module, and captures 30 processed frames followed by 10 frames through the virtual webcam. Frames are discarded; no photos are saved.

The test has time limits. On failure, it attempts to restore the installed Ubuntu modules. If a busy module cannot unload, close camera applications and reboot.

After a successful test, select **Intel MIPI Camera** in an application and check the picture. The temporary driver remains loaded until reboot or:

```sh
sudo bash restore-driver.sh
```

Rebooting restores the stock driver unless you perform the permanent installation below.

## Install for the current kernel

Only after a successful temporary test and visual image check:

```sh
sudo bash install-driver.sh
```

The installer verifies that the tested module is currently loaded, copies it to `/lib/modules/6.11.0-29-generic/updates/hp-webcam/hi556.ko`, runs `depmod`, refreshes that kernel's initramfs, and enables the camera relay at boot. The stock Ubuntu module is preserved.

This installation is specific to **6.11.0-29-generic**. It does not register with DKMS or automatically apply to new kernels. Reassess native support before rebuilding for another kernel. Secure Boot signing is not provided.

To undo:

```sh
sudo bash undo-install.sh
```

## What the successful test showed

On October 1, 2026, the direct GStreamer pipeline reached EOS after approximately 1.6 seconds, the virtual webcam test reached EOS after approximately 1 second, and the user confirmed a clear live picture. HAL warnings about NVM, controls, media format, and AIQD cache remained, but did not prevent these captures.

No compiled binaries, local machine logs, camera images, or credentials are included in this repository.

## Cheese after reboot

After reboot the patched sensor and virtual webcam still worked, but Cheese selected a PipeWire camera source and reported `can't negotiate buffers on port` / `VIDIOC_REQBUFS Invalid argument`. On the tested KDE Wayland desktop, Cheese also produced Clutter and pixman rendering errors.

The PipeWire plugin backport below repairs buffer negotiation. The Cheese launcher now retains only `GDK_BACKEND=x11` for the separate rendering issue, and finds the virtual camera by label. PipeWire remains available to Cheese.

To install the user-specific app-menu and terminal launcher, run **without sudo**:

```sh
bash install-cheese-launcher.sh
hash -r
cheese
```

Close any existing Cheese process before reopening. Existing launcher files are backed up with a `.before-webcam-fix` suffix. To undo, run `bash undo-cheese-launcher.sh` without sudo.

## PipeWire 1.2.4 camera-plugin backport

PipeWire 1.2.4 imports shared buffers using V4L2 USERPTR, which v4l2loopback 0.13.2 rejects. The official PipeWire fixes add an MMAP/copy fallback, probe the driver's buffer limit, and use a separate first-frame flag. This repository adapts these three upstream commits to the 1.2.4 source:

- [Probe buffer limits, 877c262](https://github.com/PipeWire/pipewire/commit/877c262e7877defff9462d4ece1c44d87bbc3caf)
- [First-frame flag, b9df297](https://github.com/PipeWire/pipewire/commit/b9df297e2a2704934bd7d9e04f754eb6ea161576)
- [MMAP fallback, b2dd733](https://github.com/PipeWire/pipewire/commit/b2dd733520667f90896cc0eb10f3614d4f7f961a)

Only the `libspa-v4l2.so` camera plugin is compiled. PipeWire's daemon and audio plugins remain the packaged versions. Build requirements: `build-essential`, `curl`, `patch`, `pkg-config`, `libudev-dev`, `libsystemd-dev`. The build verifies the downloaded source archive's SHA-256 before applying the backport.

```sh
bash pipewire/build.sh
bash pipewire/install.sh
```

Run the installer **without sudo**. It supports PipeWire **1.2.4 only**, installs under `~/.local/lib/hp-webcam-spa-1.2.4`, and creates user systemd overrides for **both PipeWire and WirePlumber**. Both processes load the camera plugin. Other SPA plugins resolve to the packaged system directory. Restarting these services briefly interrupts audio. The override persists across login and reboot.

On the tested machine, a `pipewiresrc` pipeline captured **30 frames at 1280×720, NV12, 30 fps** and reached EOS successfully. The user also confirmed a clear live picture in Cheese using its PipeWire source. No camera images were saved. PipeWire, PipeWire Pulse, and WirePlumber remained active with the speaker and microphone available.

To undo the plugin override, or before upgrading PipeWire:

```sh
bash pipewire/undo.sh
```

This restores the packaged plugin and restarts the user services. Recheck native support when moving to a newer PipeWire release rather than carrying this 1.2.4 plugin forward.

## License

The Intel driver preserves its original copyright and GPL-2.0 SPDX identifier. The accompanying scripts and build instructions are supplied under GPL-2.0-only; see `LICENSE`. The PipeWire source changes retain its MIT license; see `pipewire/COPYING`.
