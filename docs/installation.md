# Installation Details

This page documents what Monarch installs, optional package sets, system
services, and removable-media/tray integration.

## What gets installed

Packages (pacman):

| Purpose                  | Packages                                                                                                                                                                                                                                        |
| ------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Tooling                  | `base-devel`, `git`, `sudo`, `man-pages`, `pacman-contrib`, `rsync`, `python`                                                                                                                                                                   |
| Networking / firewall    | `networkmanager`, `ufw`, `openssh`                                                                                                                                                                                                              |
| Memory / system          | `zram-generator`, `jq`                                                                                                                                                                                                                          |
| Power management         | `upower`, `power-profiles-daemon` (bar indicators for battery percentage/state and the clickable power profile, both via native Quickshell UPower bindings)                                                                                     |
| Removable media          | `udisks2` + `udiskie`, with `dosfstools`, `exfatprogs`, and `ntfs-3g` for FAT/exFAT/NTFS support                                                                                                                                                |
| Compositor / Wayland     | `niri`, `xwayland-satellite`                                                                                                                                                                                                                    |
| Display config           | `nwg-displays` (GUI for output layout; bound to `Mod+Shift+D`, writes `~/.config/niri/monitor.kdl`)                                                                                                                                             |
| Portals                  | `xdg-desktop-portal`, `xdg-desktop-portal-gnome`, `xdg-desktop-portal-gtk`                                                                                                                                                                      |
| File manager             | `nautilus` (dependency of `xdg-desktop-portal-gnome`; bound to `Mod+E`)                                                                                                                                                                         |
| Auth / secrets           | `polkit` (daemon — the agent is in-shell), `gnome-keyring`, `seahorse`                                                                                                                                                                          |
| Bluetooth                | `bluez`, `bluez-utils` (daemon stack; status, pairing and connect/disconnect are in-shell)                                                                                                                                                      |
| Audio                    | `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `wireplumber`, `sof-firmware`, `rtkit`, `pavucontrol`; output switching and default-output volume are in-shell (`AudioService`/`AudioPopup`), with `pavucontrol` for per-app mixing and profiles |
| Screen lock              | none — the in-shell Quickshell lock screen authenticates via `/etc/pam.d/qslock`                                                                                                                                                                |
| Brightness               | `brightnessctl` (laptop backlights) + `ddcutil` (desktop monitors via DDC/CI; the installer loads i2c-dev and grants the seat user udev access) — control is in-shell                                                                           |
| Idle / suspend           | in-shell Quickshell idle service (auto-lock, monitor blank, D-Bus inhibit bridge); `python-gobject` for the bridge, `systemd-inhibit`/`gdbus` (systemd, glib2) for lock-before-suspend                                                          |
| Clipboard                | `cliphist` (text and image clipboard entries captured by the Niri `wl-paste` watchers)                                                                                                                                                          |
| Wallpaper                | `awww`                                                                                                                                                                                                                                          |
| Notifications            | none — the in-shell Quickshell notification daemon; `libnotify` keeps `notify-send` working for the wallpaper service and udiskie                                                                                                               |
| Tray / volume            | `libappindicator`, `udiskie` tray; network status + Wi-Fi control are in-shell (bar widget + picker); Quickshell bar volume control                                                                                                             |
| Shell                    | `quickshell`                                                                                                                                                                                                                                    |
| Browser                  | `firefox` (bound to `Mod+W`)                                                                                                                                                                                                                    |
| Default bindings / tools | `alacritty`, `brightnessctl`, `wl-clipboard`, `xdg-utils`, `perl-file-mimeinfo` (generic `xdg-open` MIME lookup; defaults in `/etc/xdg/mimeapps.list`; launcher, clipboard and wallpaper pickers are in-shell)                                  |
| XDG user directories     | `xdg-user-dirs` (`xdg-user-dirs-update` seeds `~/Pictures`, `~/Documents`, etc. on a fresh home; `~/Pictures/wallpapers` and `~/Pictures/screenshots` are always created)                                                                       |
| Editor / tools           | `micro` (`EDITOR`/`VISUAL=micro`), `eza`                                                                                                                                                                                                        |
| CLI quality of life      | `bat`, `btop`, `fd`, `fzf`, `git-delta`, `htop`, `man-db`, `ripgrep`, `unzip`, `wget`, `zip`                                                                                                                                                    |
| Image viewer             | `imv` (default handler for common image types via `/etc/xdg/mimeapps.list`)                                                                                                                                                                     |
| Graphics                 | `mesa-utils`, plus `vulkan-radeon` (AMD) or `vulkan-intel`                                                                                                                                                                                      |
| CPU microcode            | `intel-ucode` (Intel) or `amd-ucode` (AMD), selected automatically at install time                                                                                                                                                              |
| Fonts / icons            | `ttf-dejavu`, `ttf-jetbrains-mono-nerd`, `adwaita-icon-theme`, `noto-fonts-emoji`                                                                                                                                                               |

Monarch does not install a display manager. `getty@tty1` provides a text
login, and `/etc/pam.d/login` carries the `pam_gnome_keyring` hooks so the
login keyring unlocks with the login password. After logging in, run
`niri-session` to start the desktop. With `--autostart`, a managed block in
`~/.bash_profile` starts `niri-session` automatically after login on `tty1`
only (SSH/pts logins and other TTYs remain plain shells); quitting Niri
returns to the login shell there. Existing `~/.bash_profile` content is
preserved, and the block is kept if the installer is later re-run without
`--autostart`.

The installer detects
`GenuineIntel` or `AuthenticAMD` from `/proc/cpuinfo` and adds the matching
`intel-ucode` or `amd-ucode` package. These packages have no extra runtime
dependencies; current Arch `mkinitcpio`/`dracut` setups include microcode in
the combined initramfs automatically. Systems using a separate bootloader
microcode entry (for example certain systemd-boot or EFISTUB setups) may still
need `/boot/intel-ucode.img` or `/boot/amd-ucode.img` added before the main
initrd.

No AUR packages are installed by default, and `paru` is not built unless an
option selects AUR packages:

- With `--extras`: `zed`, `obsidian`, and `yazi` from the official
  repositories, plus `brave-bin` and `ziggity` from the AUR.
- With `--gaming`: `xpadneo-dkms` from the AUR.

With `--extras`, the Niri bindings `Mod+Y` (Yazi), `Mod+Z` (Zed), `Mod+G`
(Ziggity), `Mod+N` (Obsidian), and `Mod+B` (Brave) are added to the deployed
Niri config. Later runs without `--extras` keep existing extras bindings
rather than deleting them.

With `--gaming`: `steam`, `lutris`, `vice`, `linux-headers`, plus the matching
`lib32-vulkan-radeon` or `lib32-vulkan-intel` when an AMD/Intel GPU is
detected. The `[multilib]` repository is enabled in `/etc/pacman.conf` first
(a backup is written to `/etc/pacman.conf.monarch.bak` or a timestamped
variant). `xpadneo-dkms` is also installed from the AUR. `linux-headers` matches the default
`linux` kernel; if you run `linux-lts`, `linux-zen`, or another kernel, install
the matching headers package for DKMS.

## System services

System services enabled: `NetworkManager`, `ufw` (default deny incoming,
allow outgoing + SSH), `bluetooth`, `systemd-timesyncd` (unless `chrony` is
already enabled), `upower`, `power-profiles-daemon`, `fstrim.timer`,
`getty@tty1` (text login; no greetd/display manager) and the PipeWire user
units (`pipewire`, `pipewire-pulse`, `wireplumber`).
`quickshell.service` is started by Niri at session startup rather
than enabled through systemd. The script skips user-unit
activation with a warning if no systemd user manager is reachable.

## Removable media and tray applets

`udisks2` provides the D-Bus daemon and the `udisksctl` command-line tool;
`udiskie` runs at session startup to automount removable media and send
mount/unmount notifications through the shell's in-shell notification daemon. Mounted devices appear under
`/run/media/$USER/...`. `dosfstools`, `exfatprogs`, and `ntfs-3g` provide
filesystem support for FAT, exFAT, and NTFS removable media. Manual control
remains available with tools such as `udisksctl mount -b /dev/sdX1`,
`udiskie-mount`, and `udiskie-umount`. Udiskie runs with
`--smart-tray --appindicator` so it registers a StatusNotifierItem that the
Quickshell bar displays only while a handled device is present (when idle,
udiskie marks the item `Passive`, and the bar filters out Passive tray items;
the icon is hidden when no USB/removable media is connected); clicking its tray icon
opens the udiskie device/action menu (mount, unmount, open, etc.). Its tray
icon comes from the Adwaita icon theme (`drive-removable-media`
by default); individual icon names or paths can be overridden with the
`icon_names` section in `~/.config/udiskie/config.yml`. Network status and
control are in-shell: the bar's network widget (ethernet glyph or Wi-Fi
signal bars) opens a picker with wired rows, the Wi-Fi radio toggle, the
scanned network list (with an inline password field for new secured
networks), and an "Edit connections…" launcher for `nm-connection-editor`.

## Gaming support (`--gaming`)

`--gaming` installs `steam`, `lutris`, `vice`, and `linux-headers`, enables
`[multilib]` in `/etc/pacman.conf` (backing up the original), and adds the
32-bit Vulkan driver matching the detected AMD/Intel GPU. Steam runs through
niri's XWayland integration (`xwayland-satellite`, already installed); Lutris
and Vice are regular Wayland/XWayland apps.

- `xpadneo-dkms` (Bluetooth Xbox controller driver) is installed from the AUR
  together with the gaming stack.
- `--gaming` adds your user to the `input` group for controller access; log out
  and back in for that change to apply.
- NVIDIA users need to install `nvidia-open` (or `nvidia-open-dkms`) and
  `lib32-nvidia-utils` manually; Monarch does not configure NVIDIA drivers.
- If `--gaming` newly enables `[multilib]` while `--skip-upgrade` is set, the
  installer still runs a database-only refresh (`pacman -Sy`) so multilib
  packages can be resolved; it does not upgrade the system.
