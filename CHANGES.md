# Changes from Ubuntu 24.10 to Kubuntu 26.04.1

## What fixed the frozen preview

The HI556 sensor at `4-0028` (ACPI `INT3537:00`) uses **CSI-2 port 3**. The old installation already had the correct port. Its camera profile described the legacy `CSI2 BE SOC` pipeline. The kernel 7 IPU6 driver exposes `Intel IPU6 CSI2 3` and `Intel IPU6 ISYS Capture`. The newer Intel sensor XML includes that route under `mediaCfg="1"`.

The updated relay alone initially delivered 90/90 distinct frames. The next open delivered 1/90 and stalled for 12 seconds. In `hi556_resume()` the stock post-reset sleep was 5–5.5 ms. With 300 ms the sensor delivered three consecutive 90/90 runs. On kernel 6.11 the corresponding change was in `hi556_power_on()`, from 25 ms to 300 ms.

The newer Intel bundle includes HI556 AIQB tuning files. The camera still reported NVM warnings. Per-device calibration and absolute colour accuracy remain unverified.

## Source files

| File | Change |
| --- | --- |
| `hi556.c`, `hi556-startup-delay.patch` | Linux stable v7.0.14 with one post-reset delay change. Reverse the patch to recover upstream. |
| `Makefile`, `dkms.conf` | Build only `hi556`. Limit automatic rebuilds to matching stock source and kernel family. |
| `packages.sha256`, `relay.py` | Pin OEM package checksums, extract privately, add `hi556-uf-3` alongside `hi556-uf-1` and supply the relay drop-in. |
| `preflight.py`, `check-webcam.py` | Check compatibility, test the temporary module, detect repeated frames and verify sensor suspend. |
| `install.sh` | Install the tested module with DKMS and persist the relay. Includes rollback. |
| `build-deb.sh`, `hp-hi556-setup` | Build an amd64 package and provide the setup command. |

## Machine files

| Path | Action |
| --- | --- |
| `/var/lib/hp-hi556-2604-test-v1/` | Private OEM files and trial markers. The directory survives reboot for reuse. Undo removes it. |
| `etc/camera/ipu6ep/libcamhal_profile.xml` within that tree | Add port 3. The packaged `sensors/hi556-uf.xml` already supports ISYS and stays unchanged. |
| `/run/systemd/system/v4l2-relayd@default.service.d/85-hp-hi556-test.conf` | Trial. Bind the private `/usr/lib/libcamhal`, `/etc/camera/ipu6ep` and `libgsticamerasrc.so` into the relay only. Set a private library search path and permit access to `/dev/dma_heap/system`. |
| `/etc/systemd/system/v4l2-relayd@default.service.d/85-hp-hi556-test.conf` | Install replaces the runtime override with this persistent copy and enables restart on failure. |
| `/usr/src/hp-hi556-7.0.14.1/`, `/var/lib/dkms/hp-hi556/` | Sources and DKMS-managed builds. DKMS manages the original module backup. |
| `/lib/modules/<kernel>/updates/dkms/hi556.ko*` | Persistent replacement after installation. The temporary trial loads only into memory. |
| `/usr/bin/hp-hi556-setup`, `/usr/lib/hp-hi556-camera/`, `/usr/share/doc/hp-hi556-camera/` | Debian package command, payload and documentation. |
| `~/.config/systemd/user/{pipewire,wireplumber}.service.d/90-hp-webcam.conf` | On the test laptop both old overrides were renamed with a `.disabled` suffix. The package leaves user files alone. |

The existing `/etc/v4l2-relayd.d/default.conf` remained unchanged.

```ini
VIDEOSRC=icamerasrc buffer-count=7
FORMAT=NV12
WIDTH=1280
HEIGHT=720
FRAMERATE=30/1
CARD_LABEL=Intel MIPI Camera
```

The existing `/etc/modprobe.d/v4l2-relayd.conf` contains `options v4l2loopback exclusive_caps=1 card_label="Intel MIPI Camera"`. The setup leaves that file, the system camera XML, application preferences, udev rules and APT sources alone.

## Verification

- Kubuntu 26.04.1, Linux `7.0.0-48-generic`, BIOS F.16. Temporary V4L2 trial passed. Firefox and Kamoso showed live video with the initial setup.
- Disabled both legacy overrides and restarted the user media services. Verified PipeWire 1.6.2 and WirePlumber 0.5.13 loaded `/usr/lib/x86_64-linux-gnu/spa-0.2/v4l2/libspa-v4l2.so`. Stock PipeWire then delivered 90 distinct frames on each of three opens and the sensor suspended. The old backport is unnecessary for this test.
- After installing from the checkout and rebooting into `7.0.0-48-generic`, the loaded HI556 source ID matched the patched module in `updates/dkms/hi556.ko.zst`. The Intel relay started automatically with the persistent port 3 override and recorded zero restarts.
- As an ordinary desktop user, opened `/dev/video0` three times directly and three more times through stock PipeWire. Each open returned 90 distinct frames out of 90. The sensor suspended after each set. The relay still logged missing NVM and `hi556-uf_VIDEO.aiqd` files.
- The reboot test covered the source installer. Installation through the Debian package, automatic rebuilds on a later kernel and other laptops remain unverified.

## Checksums and provenance

| Item | Value |
| --- | --- |
| Upstream `hi556.c` SHA-256 | `50fe41ab9d4f896c35318ba2e5b3cd13148b7320b9808f3c19f7265eed62a821` |
| Patched `hi556.c` SHA-256 | `47b409145d38fb337746be47cce8654a62e683b8e6d65ac6c2289d2fddabf167` |
| Stock and patched srcversion | `9F2DC501C597DE5DF353513` → `2313631B391A80AE6F270C5` |
| Intel OEM development PPA | [Resolute signed index](https://ppa.launchpadcontent.net/oem-solutions-group/intel-ipu6/ubuntu/dists/resolute/InRelease), snapshot 2026-11-19 |
| Signing key fingerprint | `23CBDB455F3792D18EF17E63A630CA96910990FF` |
| `main/binary-amd64/Packages.gz` SHA-256 | `38cb193881c2aa5d72b9672ad8dc455803962e0289f3002621a0813ae4bb7d9e` |

The manifest pins 24 files from this snapshot. Download and extraction check the hashes. The PPA can retire old builds. Review updated packages against signed metadata before changing the manifest.
