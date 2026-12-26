# Omarchy fixes for the 2017 13" MacBook Pro (A1708)

Hardware notes and small installers for running Omarchy on a 2017 13-inch MacBook Pro without Touch Bar. Nothing here is a distro. It is the set of fixes that machine actually needed after the stock install.

## Verified hardware and OS

| Item | Value |
| --- | --- |
| Model | MacBookPro14,1 (A1708), 2017 13" MacBook Pro |
| CPU | Intel Core i7-7660U |
| GPU | Intel Iris Plus Graphics 640 |
| Wi-Fi / Bluetooth | Broadcom BCM4350 |
| Audio | Cirrus Logic CS8409 |
| OS | Omarchy 4.6.3 |
| Kernel | 7.3.10-6-omarchy |

Keyboard and trackpad come from the in-kernel `applespi` driver. The keyboard backlight shows up as `spi::kbd_backlight`.

## Layout

```
audio/install-audio-dkms.sh
audio/linux73-jacktbl-linked-list.patch
bluetooth/macbook-bt-heal.sh
bluetooth/macbook-bt-heal.service
bluetooth/install-bt-heal.sh
hyprland/macbook-kbd-backlight.lua
```

## Audio: built-in speakers

The stock `snd-hda-codec-cs8409` module does not drive the CS8409 speaker amp on this MacBook. The replacement is [davidjo/snd_hda_macbookpro](https://github.com/davidjo/snd_hda_macbookpro).

Two things break a naive install on this kernel:

1. Linux 7.3 changed `codec->jacktbl` from an array (`jacktbl.list` / `jacktbl.used`) into a linked list (`jacktbl` / `jacktbl_last` / `jacktbl_used`). The upstream driver does not build until that is patched. The patch is `audio/linux73-jacktbl-linked-list.patch`, made against upstream commit `1931615d723899f64b352e9e7ed2368c21c49728`.
2. Upstream `dkms.sh` symlinks `/usr/src/snd_hda_macbookpro-0.1` at whatever directory you ran it from. If that directory is `/tmp`, the next reboot deletes the source and DKMS reports the module as broken. Kernel updates then cannot rebuild it.

`audio/install-audio-dkms.sh` avoids both. It clones that upstream commit, applies the patch, copies the result into `/usr/src/snd_hda_macbookpro-0.1` as a real directory, and registers DKMS against that path. It refuses to finish if DKMS source resolves under `/tmp` or `/var/tmp`.

```bash
sudo pacman -S --needed dkms linux-omarchy-headers git patch base-devel
sudo bash audio/install-audio-dkms.sh
sudo reboot
```

After reboot, check that the loaded module is the DKMS one, not the in-tree copy:

```bash
dkms status
modinfo -n snd-hda-codec-cs8409
ls -ld /usr/src/snd_hda_macbookpro-0.1
```

`modinfo -n` should point under `updates/dkms`, and `/usr/src/snd_hda_macbookpro-0.1` should be a directory, not a symlink.

## Bluetooth: controller missing after boot

The BCM4350 Bluetooth side is UART. On a fresh boot it can miss its window, and `bluetoothctl list` shows no controller. Reloading `hci_uart` brings it back.

`bluetooth/macbook-bt-heal.sh` waits up to five seconds for a controller. If none appears, it unloads and reloads `hci_uart`, twice at most, and logs to the journal under `macbook-bt-heal`. `bluetooth/macbook-bt-heal.service` runs that script once at boot, after `bluetooth.service`.

```bash
sudo bash bluetooth/install-bt-heal.sh
journalctl -t macbook-bt-heal -b
bluetoothctl list
```

The installer copies the script to `/usr/local/sbin/macbook-bt-heal`, the unit to `/etc/systemd/system/macbook-bt-heal.service`, and enables the service.

## Keyboard backlight

Omarchy's Hyprland config does not bind the MacBook keyboard-light keys. F5 and F6 send `XF86KbdBrightnessDown` and `XF86KbdBrightnessUp`. Add the two lines from `hyprland/macbook-kbd-backlight.lua` to `~/.config/hypr/bindings.lua`:

```lua
o.bind("XF86KbdBrightnessUp", "Keyboard brightness up", "brightnessctl -d 'spi::kbd_backlight' set +10%", { locked = true, repeating = true })
o.bind("XF86KbdBrightnessDown", "Keyboard brightness down", "brightnessctl -d 'spi::kbd_backlight' set 10%-", { locked = true, repeating = true })
```

`brightnessctl` talks to `spi::kbd_backlight`. Check the device name with `brightnessctl --list` if the keys do nothing.

## FaceTime HD camera

The 720p FaceTime HD camera needs the out-of-tree `facetimehd` driver plus Apple's firmware. On this machine both are DKMS/packages, and the module is installed for kernel 7.3.10-6-omarchy:

- `facetimehd-dkms`
- `facetimehd-firmware-fetcher` (firmware lands in `/usr/lib/firmware/facetimehd/`)

A kernel update rebuilds `facetimehd` through DKMS as long as the matching headers are installed. If `/dev/video0` disappears after an update, check `dkms status` and reinstall `linux-omarchy-headers` for the new kernel before rebuilding.

## Fan control

This model has one `applesmc` fan. [jimg4/fan-control](https://github.com/jimg4/fan-control) (Omarchy plugin id `dimef.fan-control`) drives it.

The bar plugin alone does not spin the fan. The root service does:

```bash
omarchy plugin add https://github.com/jimg4/fan-control --enable
sudo ~/.config/omarchy/plugins/dimef.fan-control/daemon/install-system.sh
```

That installs `/usr/local/bin/fanctl`, `/etc/systemd/system/fan-control.service`, and `/etc/fan-control/config.json`, then enables the service. The unit only starts when `/sys/devices/platform/applesmc.768` exists, and `ExecStopPost` hands the fan back to the SMC if the daemon stops.

```bash
systemctl status fan-control.service
fanctl status
```

## Do not install macbook12-spi-driver-dkms

`macbook12-spi-driver-dkms` is the old out-of-tree SPI keyboard/trackpad driver. Modern kernels ship `applespi` in-tree, and the out-of-tree copy no longer builds. See [omacom/omarchy issue #9831](https://github.com/omacom/omarchy/issues/9831).

On this machine the package is still present and DKMS lists it as merely "added", while `applespi` is the module that is loaded. Leave the in-tree driver alone. If a keyboard script tries to install `macbook12-spi-driver-dkms`, skip it.

## License

MIT. See `LICENSE`. The audio driver itself is davidjo's, under its own license; this repo only carries the Linux 7.3 patch and an installer that fetches that source.
