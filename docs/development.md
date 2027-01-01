# Development and Release

## Building and releasing

`install.sh` is a generated file and is gitignored, so stale build output is
never committed. Edit `delta.sh` for installer logic and the files under
`configs/` for the deployed configuration, then run:

```sh
./build.sh                                      # regenerate ./install.sh (gitignored)
./build.sh --check                              # verify ./install.sh is up to date (CI)
./build.sh --output dist/monarch-install.sh   # single-file release artifact
./tests/test_config_deployment.sh               # run installer config regression tests
```

`./build.sh --check` requires an existing `./install.sh`; after a fresh
checkout, run `./build.sh` first. The regression test script builds its own
temporary installer from the current `delta.sh` and `configs/`.

`build.sh` expands the `@@CONFIG:<path>@@` placeholders in `delta.sh`
with the corresponding files from `configs/` and adds the generated-file notice.
Binary assets (the default wallpaper) use `@@CONFIG_BASE64:<path>@@`, which
embeds base64 inside a heredoc that the installer decodes with `base64 -d`.
The resulting `install.sh` is self-contained: it embeds every config and does
not need the repository to run.

Canonical config files:

| Placeholder                                        | File                                                       |
| -------------------------------------------------- | ---------------------------------------------------------- |
| `niri/config.kdl`                                  | `configs/niri/config.kdl`                                  |
| `quickshell/shell.qml`                             | `configs/quickshell/shell.qml`                             |
| `quickshell/Theme.qml`                             | `configs/quickshell/Theme.qml`                             |
| `quickshell/Glyphs.qml`                            | `configs/quickshell/Glyphs.qml`                            |
| `quickshell/lock/Lock.qml`                         | `configs/quickshell/lock/Lock.qml`                         |
| `quickshell/lock/LockService.qml`                  | `configs/quickshell/lock/LockService.qml`                  |
| `quickshell/lock/LockSurface.qml`                  | `configs/quickshell/lock/LockSurface.qml`                  |
| `quickshell/system/IdleService.qml`                | `configs/quickshell/system/IdleService.qml`                |
| `quickshell/system/SleepService.qml`               | `configs/quickshell/system/SleepService.qml`               |
| `quickshell/system/inhibit-bridge.py`              | `configs/quickshell/system/inhibit-bridge.py`              |
| `quickshell/notifications/NotificationService.qml` | `configs/quickshell/notifications/NotificationService.qml` |
| `quickshell/notifications/NotificationCard.qml`    | `configs/quickshell/notifications/NotificationCard.qml`    |
| `quickshell/notifications/NotificationCenter.qml`  | `configs/quickshell/notifications/NotificationCenter.qml`  |
| `quickshell/polkit/PolkitService.qml`              | `configs/quickshell/polkit/PolkitService.qml`              |
| `quickshell/polkit/PolkitDialog.qml`               | `configs/quickshell/polkit/PolkitDialog.qml`               |
| `quickshell/polkit/polkitModel.js`                 | `configs/quickshell/polkit/polkitModel.js`                 |
| `quickshell/network/NetworkService.qml`            | `configs/quickshell/network/NetworkService.qml`            |
| `quickshell/network/NetworkPopup.qml`              | `configs/quickshell/network/NetworkPopup.qml`              |
| `quickshell/bluetooth/BluetoothPopup.qml`          | `configs/quickshell/bluetooth/BluetoothPopup.qml`          |
| `quickshell/brightness/BrightnessService.qml`      | `configs/quickshell/brightness/BrightnessService.qml`      |
| `quickshell/brightness/BrightnessPopup.qml`        | `configs/quickshell/brightness/BrightnessPopup.qml`        |
| `quickshell/audio/AudioService.qml`                | `configs/quickshell/audio/AudioService.qml`                |
| `quickshell/audio/AudioPopup.qml`                  | `configs/quickshell/audio/AudioPopup.qml`                  |
| `quickshell/launcher/LauncherService.qml`          | `configs/quickshell/launcher/LauncherService.qml`          |
| `quickshell/launcher/Launcher.qml`                 | `configs/quickshell/launcher/Launcher.qml`                 |
| `quickshell/clipboard/ClipboardService.qml`        | `configs/quickshell/clipboard/ClipboardService.qml`        |
| `quickshell/clipboard/ClipboardPopup.qml`          | `configs/quickshell/clipboard/ClipboardPopup.qml`          |
| `quickshell/wallpaper/WallpaperService.qml`        | `configs/quickshell/wallpaper/WallpaperService.qml`        |
| `quickshell/wallpaper/WallpaperPopup.qml`          | `configs/quickshell/wallpaper/WallpaperPopup.qml`          |
| `wallpaper.jpg` (base64)                           | `configs/wallpaper.jpg`                                    |
| `quickshell/calendar/CalendarPopup.qml`            | `configs/quickshell/calendar/CalendarPopup.qml`            |
| `quickshell/calendar/calendarModel.js`             | `configs/quickshell/calendar/calendarModel.js`             |
| `systemd/modules-load-i2c-dev.conf`                | `configs/systemd/modules-load-i2c-dev.conf`                |
| `udev/70-monarch-i2c-uaccess.rules`                | `configs/udev/70-monarch-i2c-uaccess.rules`                |
| `systemd/user/quickshell.service`                  | `configs/systemd/user/quickshell.service`                  |
| `systemd/zram-generator.conf`                      | `configs/systemd/zram-generator.conf`                      |
| `systemd/logind.conf`                              | `configs/systemd/logind.conf`                              |
| `bash/bashrc-block.bash`                           | `configs/bash/bashrc-block.bash`                           |
| `bash/bash_profile-block.bash`                     | `configs/bash/bash_profile-block.bash`                     |
| `gtk-3.0/settings.ini`                             | `configs/gtk-3.0/settings.ini`                             |
| `pam.d/qslock`                                     | `configs/pam.d/qslock`                                     |
| `pam.d/login`                                      | `configs/pam.d/login`                                      |
| `xdg/mimeapps.list`                                | `configs/xdg/mimeapps.list`                                |
| `systemd/getty-numlock.conf`                       | `configs/systemd/getty-numlock.conf`                       |
| `niri/extras-binds.kdl`                            | `configs/niri/extras-binds.kdl`                            |

| `write_monitor_config` creates `~/.config/niri/monitor.kdl` empty when |
| missing and never overwrites it; `nwg-displays` manages the file through the |
| `include "monitor.kdl"` directive in `configs/niri/config.kdl`. The repo's |
| `configs/niri/monitor.kdl` is a comment-only placeholder so the canonical |
| config validates locally; it is not deployed directly. |
