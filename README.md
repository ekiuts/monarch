# Monarch

Transform a fresh Arch Linux base install into a Wayland desktop:

```
Wayland  ->  Niri (compositor)  ->  Quickshell (desktop shell / top bar)
```

The repository keeps the canonical configs under `configs/` and the installer
logic in `delta.sh`. `./build.sh` generates the self-contained `install.sh`
(gitignored, not checked in), which can be copied to a fresh machine and run
on its own.

Most packages come from the **official Arch repositories**. At the time of
writing this is niri 26.04 and Quickshell 0.3.2, both in `extra`. The default
browser is Firefox from the official repositories. There is no display
manager: the machine boots to a text login on `tty1`, and `niri-session`
starts the desktop after login (or pass `--autostart` to start it
automatically from `~/.bash_profile`). No AUR packages are
installed by default: `--extras` adds `brave-bin` and `ziggity` from the AUR,
while `--gaming` adds `xpadneo-dkms` from the AUR. With `--extras`, the
installer also adds the personal extras (`zed`, `obsidian`, `yazi`,
`brave-bin`, `ziggity`) together with their Niri key bindings. With `--gaming`,
it enables the `multilib` repository and installs the Steam/Lutris/Vice gaming
stack.

## Requirements

- A fresh Arch Linux install (the `base` package set, `ID=arch` in `/etc/os-release`).
- Run as a **regular user** that can use `sudo`. The script installs `sudo`
  itself (via `su`) if it is missing on a fresh base.
- Network access to the Arch mirrors.

## Usage

```sh
./build.sh                      # generate ./install.sh from delta.sh and configs/
./install.sh                    # install / re-run idempotently (no AUR packages)
./install.sh --dry-run          # show what would happen, change nothing
./install.sh --extras           # also install Zed, Ziggity, Obsidian, Yazi, Brave and their key bindings
./install.sh --gaming           # also enable multilib and install Steam, Lutris, Vice, headers
./install.sh --autostart        # start niri-session automatically after tty1 login (~/.bash_profile block)
./install.sh --skip-upgrade     # skip DB refresh/full upgrade (see note in installation docs for --gaming)
./install.sh --help
```

The script is idempotent: files that already match are left alone, and running
it again only changes what differs. Existing files are copied to
`<file>.monarch.bak` first (or `<file>.monarch.bak.<timestamp>` if that backup name
already exists). `~/.bashrc` and `~/.gitconfig` are updated through marked
managed blocks instead of being replaced as a whole.

The installer prints its progress (and, with `--dry-run`, the commands it
would run) and backs up anything it changes. It builds and installs
unpinned AUR code; it prints a warning and asks for confirmation when run
interactively.

After installing, reboot, log in at the `tty1` text prompt, and run
`niri-session` (or install with `--autostart` to have the session start
automatically after login on `tty1`).

![desktop](desktop.webp)

## Documentation

| Document                                   | Contents                                                               |
| ------------------------------------------ | ---------------------------------------------------------------------- |
| [Installation](docs/installation.md)       | Package breakdown, extras, gaming support, services, removable media   |
| [Configuration](docs/configuration.md)     | Files written, session wiring, GPUs, theming, wallpaper, Quickshell    |
| [Key bindings](docs/keybindings.md)        | Default Niri bindings and `--extras` bindings                          |
| [Development](docs/development.md)         | Building `install.sh`, generated artifacts, placeholder/config mapping |
| [Troubleshooting](docs/troubleshooting.md) | Session checks, logs, and rolling back changes                         |
