# Configuration and Files

This page lists the files Monarch writes and documents the session wiring and
theming defaults.

## Files written

| File                                                      | Purpose                                                                                                                                                                                                                                                                                                                    |
| --------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `~/.config/niri/config.kdl`                               | niri defaults (glass-friendly background, rounded windows, blur, autostart, key bindings); includes `monitor.kdl` for output overrides                                                                                                                                                                                     |
| `~/.config/niri/monitor.kdl`                              | User-owned Niri output layout configuration. Created empty when missing and never overwritten by the installer; `nwg-displays` (`Mod+Shift+D`) manages it through the `include "monitor.kdl"` directive in `config.kdl`                                                                                                    |
| `~/.config/quickshell/shell.qml`                          | Quickshell top bar (one per screen) with launcher, CPU/memory, power profile, battery, workspace pills (optional active window title commented out), date/time, notification bell, volume/microphone, brightness, bluetooth, network, system tray, stay-awake indicator, a centered Fuzzel-styled power menu (Lock, Stay awake, session actions), the session lock (`Lock { }`) and its IPC handler |
| `~/.config/quickshell/Theme.qml`                          | Glass theme tokens (`#161b22` background, `#e8edf5` text, `#8bd5ff` accent, JetBrainsMono)                                                                                                                                                                                                                                 |
| `~/.config/quickshell/Glyphs.qml`                         | Central Nerd Font icon codepoints (`String.fromCodePoint(0x…)`) for the Quickshell modules; QML references semantic names (`Glyphs.bell`, `Glyphs.volumeHigh`) instead of pasting raw private-use-area glyphs                                                                                                              |
| `~/.config/quickshell/lock/`                              | In-shell screen lock, `Lock.qml` (WlSessionLock), `LockService.qml` (PAM auth state), `LockSurface.qml` (per-screen UI: blurred wallpaper or solid `#161b22`, clock, glass password card)                                                                                                                                  |
| `~/.config/quickshell/system/`                            | In-shell idle + suspend locking, `IdleService.qml` (idle auto-lock at 300 s, monitor blank at 360 s, inhibit-aware), `SleepService.qml` (logind delay inhibitor: lock before suspend), `inhibit-bridge.py` (owns the `org.freedesktop.ScreenSaver` D-Bus names so browsers can suppress the idle lock during playback)     |
| `~/.config/systemd/user/quickshell.service`               | Runs Quickshell with restart-on-failure; started by Niri                                                                                                                                                                                                                                                                   |
| `~/.bashrc`                                               | Managed Monarch block (`# >>> monarch >>>` / `# <<< monarch <<<`) with eza/grep aliases and prompt; content outside the markers is preserved                                                                                                                                                                         |
| `~/.bash_profile`                                         | Only with `--autostart`: managed block (`# >>> monarch >>>` / `# <<< monarch <<<`) that runs `niri-session` after login on `/dev/tty1` (plain shells elsewhere); existing content outside the markers is preserved and re-runs without `--autostart` keep the block                                                    |
| `~/.config/gtk-3.0/settings.ini`                          | GTK3 dark preference (`gtk-application-prefer-dark-theme=1`) and Adwaita icon theme; GTK3 reads neither GSettings nor XSettings under niri                                                                                                                                                                                 |
| `~/.config/quickshell/notifications/`                     | In-shell notification daemon, `NotificationService.qml` (owns `org.freedesktop.Notifications`, popup queue, mako-compatible synchronous-replace and progress hints) + `NotificationCard.qml` (glass popup card) + `NotificationCenter.qml` (history popup with DND toggle and Clear all)                                   |
| `~/.config/quickshell/polkit/`                            | In-shell polkit authentication agent, `PolkitService.qml` (registers with polkitd; one agent per session), `PolkitDialog.qml` (glass prompt on the focused monitor), `polkitModel.js` (pure message/prompt formatting, unit-tested)                                                                                        |
| `~/.config/quickshell/network/`                           | In-shell network state + picker: `NetworkService.qml` (native reactive `Quickshell.Networking`, the nmcli-shaped contract, Monarch's additive `hasWifiDevice`), `NetworkPopup.qml` (Monarch-native picker: wired rows, Wi-Fi toggle, scanned list, password field, editor launcher) — replaces nm-applet               |
| `~/.config/quickshell/bluetooth/`                         | In-shell bluetooth picker: `BluetoothPopup.qml` (Monarch-native, behaviour mirroring quickshell-bar's BluetoothView) — adapter power, scan, CONNECTED/PAIRED/AVAILABLE sections, per-row connect/disconnect/pair/forget (with confirm), device battery; replaces blueman                                                 |
| `~/.config/quickshell/brightness/`                        | In-shell brightness (Monarch-native): `BrightnessService.qml` (hybrid — laptop backlight via sysfs/brightnessctl, desktop monitors via ddcutil DDC/CI; hides when neither is controllable) + `BrightnessPopup.qml` (slider per display)                                                                                  |
| `~/.config/quickshell/audio/`                             | In-shell audio output picker (Monarch-native): `AudioService.qml` (native `Quickshell.Services.Pipewire` sink list, `preferredDefaultAudioSink` switching, live volume/mute, `PwObjectTracker`) + `AudioPopup.qml` (per-output rows, active-output volume slider, `pavucontrol` footer for per-app mixing and profiles)  |
| `~/.config/quickshell/launcher/`                          | In-shell app launcher, `LauncherService.qml` (frecency-ranked app search with `=` calculator and `?` web-search modes; emoji mode dropped) + `Launcher.qml` (centered popup, exclusive keyboard focus, per-monitor) — replaces fuzzel's launcher role                                                                      |
| `~/.config/quickshell/clipboard/`                         | In-shell clipboard history, `ClipboardService.qml` (cliphist-backed list/decode/delete) + `ClipboardPopup.qml` (searchable popup; Enter copies via wl-copy, Shift+Del removes, image entries decode thumbnails) — replaces the fuzzel-dmenu pipeline behind Mod+V                                                          |
| `~/.config/quickshell/wallpaper/`                         | In-shell wallpaper service + picker (Monarch-native): `WallpaperService.qml` persists the selected path in Quickshell state, applies it through awww, feeds the lock screen and handles the legacy symlink migration; `WallpaperPopup.qml` lists `~/Pictures/wallpapers/` and hands picks to the service                 |
| `~/.config/quickshell/calendar/`                          | In-shell month calendar popup (Monarch-native): `CalendarPopup.qml` (click the bar's date/time; today highlighted, month/year navigation, click a day to select it) + `calendarModel.js` (pure grid/date helpers, unit-tested)                                                                                           |
| `~/.local/state/quickshell/.../wallpaper.json`            | Persisted wallpaper selection (`Quickshell.statePath("wallpaper.json")`, one per shell instance)                                                                                                                                                                                                                           |
| `~/Pictures/wallpapers/wallpaper.jpg`                     | Bundled default wallpaper, written only when the file does not already exist; the wallpaper picker lists `~/Pictures/wallpapers/` and `WallpaperService` falls back to this path. `~/Pictures/screenshots/` is also created for niri screenshots                                                                           |
| `~/.config/user-dirs.dirs`                                | Created by `xdg-user-dirs-update` on a fresh home when missing (standard XDG user directories); an existing file is left untouched                                                                                                                                                                                         |
| `~/.local/state/quickshell/.../notification-history.json` | Persisted compact notification history (`Quickshell.statePath("notification-history.json")`, one per shell instance): timestamp, app name/icon, summary, body and urgency, capped at `historyLimit` (200)                                                                                                                  |
| `/etc/modules-load.d/monarch-i2c.conf`                  | Loads i2c-dev at boot (the GPU's DDC buses for ddcutil)                                                                                                                                                                                                                                                                    |
| `/etc/udev/rules.d/70-monarch-i2c-uaccess.rules`        | uaccess tag on the i2c-dev nodes: the active seat user can run ddcutil without a group or re-login (same mechanism as `/dev/rfkill`)                                                                                                                                                                                       |
| `/etc/systemd/zram-generator.conf`                        | zram swap (`min(ram / 2, 8192)`, zstd)                                                                                                                                                                                                                                                                                     |
| `/etc/systemd/logind.conf.d/monarch.conf`               | Lid/power/suspend key handling for systemd-logind                                                                                                                                                                                                                                                                          |
| `/etc/pam.d/qslock`                                       | PAM conversation for the in-shell lock screen (`auth include system-local-login`: inherits faillock, without the TTY-only `pam_nologin`/keyring hooks)                                                                                                                                                                     |
| `/etc/pam.d/login`                                        | TTY login stack plus `pam_gnome_keyring` auth/session `auto_start` and password hooks, unlocking `login.keyring` with the login password                                                                                                                                                                                   |
| `/etc/xdg/mimeapps.list`                                  | System-wide default applications for `xdg-open` / GIO: Firefox (web + PDF), Nautilus (directories), imv (images); per-user `~/.config/mimeapps.list` overrides it                                                                                                                                                          |
| `/etc/bluetooth/main.conf`                                | Merges `[Policy] AutoEnable=true` into the existing BlueZ config (backed up first)                                                                                                                                                                                                                                         |
| `/etc/pacman.conf`                                        | Only with `--gaming`: enables `[multilib]` (backup written first)                                                                                                                                                                                                                                                          |
| `/etc/systemd/system/getty@.service.d/numlock.conf`       | Num Lock on for TTY logins (non-fatal `ExecStartPre`)                                                                                                                                                                                                                                                                      |

The generated `install.sh` (a gitignored build artifact) embeds all files from
`configs/`; there is no manual copy to keep in sync.

## Session wiring

- There is no display manager: `getty@tty1` offers a text login on VT1.
  After authenticating, run `niri-session` from the shell; it starts
  `niri.service` through the systemd user manager and returns to the shell
  when Niri exits. `exit` logs out. With `--autostart`, the managed
  `~/.bash_profile` block runs `niri-session` automatically on `/dev/tty1`
  so the login goes straight into the desktop.
- Niri owns the session environment through its `environment {}` block in
  `configs/niri/config.kdl`. At startup `spawn-sh-at-startup` imports
  `WAYLAND_DISPLAY`, `DISPLAY`, `XDG_CURRENT_DESKTOP`, `XDG_SESSION_TYPE`,
  `NIRI_SOCKET`, `QT_QPA_PLATFORM`, `QT_WAYLAND_DISABLE_WINDOWDECORATION`,
  `MOZ_ENABLE_WAYLAND`, `ELECTRON_OZONE_PLATFORM_HINT`, `XCURSOR_THEME`,
  `XCURSOR_SIZE`, `EDITOR` and `VISUAL` into the systemd user manager (and the
  D-Bus activation environment when `dbus-update-activation-environment` is
  available), then starts `quickshell.service`.
- `quickshell.service` is not enabled through systemd; Niri is the sole owner
  of its lifecycle. The unit remains `PartOf=graphical-session.target` so it
  stops when the session stops.
- On upgrades from older Monarch versions, an existing
  `~/.config/environment.d/60-Monarch.conf` is backed up and removed because
  Niri now owns the environment.
- Privilege prompts are in-shell (`~/.config/quickshell/polkit/`): the shell
  registers as the session's polkit agent (replacing polkit-gnome) and shows
  a glass auth dialog on the focused
  monitor — overlay layer, exclusive keyboard focus, clicks outside
  refocus rather than dismiss. Cancelling is two-step on purpose:
  abandoning a polkit prompt costs a failed-login strike under
  `pam_faillock` (three lock the account, TTYs included), so Escape asks
  for confirmation. `gnome-keyring-daemon` is started by PAM
  (`pam_gnome_keyring.so auto_start` in `/etc/pam.d/login`) through the
  systemd user socket; niri must not spawn a second daemon.
- Screen locking is manual via `Mod+Shift+L`, which runs
  `qs -p ~/.config/quickshell ipc call lock open` against the running
  Quickshell and shows the in-shell lock screen (`~/.config/quickshell/lock/`):
  the blurred wallpaper (or a solid `#161b22` background when no wallpaper
  is set) behind a clock and a glass password card that
  authenticates through `/etc/pam.d/qslock`. Because the lock lives in the
  shell process, it survives shell hot-reloads; the flip side is that a
  Quickshell crash while locked leaves the session locked (recovery is a
  TTY — see [Troubleshooting](troubleshooting.md)).
- Notifications are in-shell too (`~/.config/quickshell/notifications/`):
  the shell owns the `org.freedesktop.Notifications` bus name and
  renders popup cards top-right under the bar — glass card, at most 5
  visible, 5 s default timeout (per-sender timeouts honoured, hover pauses
  the countdown), Critical urgency sticky. The mako-compatible
  synchronous-replace and `int:value` progress hints are honoured, so
  volume-style senders can replace their popups and draw a progress bar.
  The service also persists a compact history as JSON
  (`notification-history.json`, exposed as `NotificationService.history`,
  capped at 200 entries). The bar bell opens the in-shell notification
  center (`NotificationCenter.qml`): the history newest first with relative
  timestamps, per-row remove, Clear all (dismisses live notifications and
  empties history), and a Do-not-disturb toggle (DND state resets on shell
  reload by design; while active the bar bell switches to a bell-slash
  glyph). History rows are action-free snapshots, so they can be reviewed
  or removed but not used to replay notification actions.
- Network status and control are in-shell (`~/.config/quickshell/network/`):
  the bar's widget shows an ethernet glyph while wired,
  Wi-Fi signal bars + percent on Wi-Fi, and dims with no connectivity.
  Clicking it opens the picker — wired device rows (click toggles the
  connection), the Wi-Fi radio toggle, the scanned network list (click
  connects, clicking the active network disconnects, right-click forgets a
  saved profile), an inline password field for new secured networks, and
  an "Edit connections…" launcher for `nm-connection-editor`. All state is
  reactive via native `Quickshell.Networking` — no polling, no nmcli
  parsing.
- Bluetooth is in-shell the same way (`~/.config/quickshell/bluetooth/`):
  the bar shows a bluetooth glyph — dim with the radio off, accent when
  the radio is on, accent plus a dot while a device is connected, and
  hidden with no adapter — that opens a picker —
  adapter power, a scan toggle, and devices grouped into CONNECTED /
  PAIRED / AVAILABLE with per-row Connect / Disconnect / Pair / Forget
  (forget needs a second confirming click) and battery percentage where a
  device reports it. All of it rides the native `Quickshell.Bluetooth`
  module; `bluetoothctl` remains the CLI fallback.
- The app launcher is in-shell (`~/.config/quickshell/launcher/`):
  Mod+D and the bar's logo button open a centered, glass popup with
  exclusive keyboard focus — fuzzy, frecency-ranked app search (`=`
  prefix evaluates arithmetic and copies the result; `?` searches the web),
  ranking persisted across reboots. `qs -p ~/.config/quickshell ipc call launcher toggle`
  is the IPC surface. Desktop entries with `Terminal=true` (such as htop and btop)
  are wrapped in `alacritty -e`, matching fuzzel's old behavior. The
  clipboard-history picker is in-shell the same way
  (`~/.config/quickshell/clipboard/`, cliphist-backed: Niri starts
  `wl-paste --watch --type text/plain` and `--type image` watchers into
  `cliphist`; Enter copies the selection via wl-copy, Shift+Del removes
  entries, image entries decode thumbnails), as is the wallpaper service + picker
  (`~/.config/quickshell/wallpaper/`, `WallpaperService.qml` owning state and
  awww application, `WallpaperPopup.qml` listing ~/Pictures/wallpapers) —
  fuzzel is fully replaced.
- The calendar is in-shell (`~/.config/quickshell/calendar/`): clicking
  the bar's date/time opens a month grid with today highlighted, the
  locale's first weekday, month/year navigation (arrows or PageUp/PageDown),
  a Today shortcut (`T`/`Home`), and click-a-day selection; Escape or the
  backdrop closes it.
- Brightness is in-shell (`~/.config/quickshell/brightness/`): the bar
  shows a sun glyph + level when something is controllable — a laptop
  backlight, or desktop monitors via DDC/CI (ddcutil; the installer sets
  up the i2c-dev module and seat-user udev access). Clicking it opens a
  slider popup (one row per display; the write applies on release because
  DDC round trips take about a second). The XF86 brightness keys step it
  through the shell's IPC. If a monitor's brightness is not controllable,
  check its OSD for a "DDC/CI" setting and `ddcutil detect` — see the
  troubleshooting docs.
- `udiskie` still automounts removable media, reports mount/unmount
  events through the in-shell notification daemon, and provides a tray
  menu in the Quickshell bar's system tray; `--smart-tray` keeps that icon
  hidden until a handled device is connected (udiskie marks the item
  `Passive`, which the bar filters out since Quickshell lists all registered
  StatusNotifierItems). `awww-daemon` manages the
  wallpaper; the in-shell `WallpaperService` (`~/.config/quickshell/wallpaper/`)
  persists the selected path in Quickshell state (falling back to
  `~/Pictures/wallpapers/wallpaper.jpg`, which the installer seeds with the
  bundled default image if it is missing) and applies it through awww once
  the daemon is ready. Press `Mod+P` to pick a wallpaper from
  `~/Pictures/wallpapers/`: Up/Down (and PageUp/PageDown/Home/End) move
  the selection, Enter/Return applies it, and clicking works as before.
  The pick is persisted, applies immediately through awww's fade, and
  shows on the lock screen. If no image resolves,
  Niri uses its solid `#161b22` background. The old
  `~/.config/niri/wallpaper.jpg` symlink is no longer created; if one exists
  from an earlier install it is read once and removed.
- Idle handling lives in the shell too (`~/.config/quickshell/system/`):
  after 300 s of inactivity the session locks (the in-shell lock screen),
  and after 360 s the monitors blank via niri's
  `power-off-monitors` action; input wakes them without unlocking (waking is
  not authentication). Apps holding an idle inhibit — the Wayland
  idle-inhibit-v1 protocol, or the `org.freedesktop.ScreenSaver` D-Bus names
  the inhibit bridge owns, e.g. a browser playing windowed video — suppress
  the cycle. `qs -p ~/.config/quickshell ipc call idle status` reports the
  armed timeouts and current holders; `idle disable` / `toggle` keep the
  session awake. The power menu's "Stay awake" row toggles the same switch
  (showing `on` while active), and while it is enabled the bar shows a
  coffee-cup indicator between the date/time and the power button; clicking
  the indicator restores idle handling.
- Suspend locks first: SleepService holds a logind delay inhibitor, so
  every suspend path — the power menu's Suspend entry, the lid switch and
  the power/suspend keys from `logind.conf` — waits until the lock screen
  covers every output before the machine sleeps, and the desktop is never
  visible on resume. `loginctl lock-session` also locks (the inbound logind
  Lock signal is honoured); `loginctl unlock-session` is deliberately
  ignored, because it would drop the lock without PAM ever running.
  `qs -p ~/.config/quickshell ipc call sleep status` reports the inhibitor
  and watcher state.
- Volume is owned by the PipeWire stack and controlled in-shell: the bar's
  volume widget is the live feedback — icon and percentage update on every
  change, from any source. Left click opens the in-shell audio output picker
  (`~/.config/quickshell/audio/`): it lists the PipeWire sinks, clicking a
  row switches the preferred/default output, and a slider adjusts the active
  output's volume. Its "Advanced (pavucontrol)…" footer launches `pavucontrol`
  for per-app volume, output profiles and moving streams that are already
  playing. Right click toggles mute, and scrolling steps the volume (clamped
  at 100%). The XF86 audio keys call the shell's IPC targets
  (`qs ipc call volume up|down|mute`, `mic toggle|mute|unmute`), which
  drive the default sink/source through Quickshell's Pipewire objects
  natively — no helper process, and they work while the session is locked.
  A mic-off glyph appears in the bar while the default source is muted.
  `pasystray` is not used: it is an XEmbed/GTK status icon, which Quickshell’s
  StatusNotifierItem tray does not host.
- Power profile: `power-profiles-daemon`'s active profile is surfaced as a
  small bar indicator next to CPU/memory via the native
  `Quickshell.Services.UPower` `PowerProfiles` binding (reactive over D-Bus,
  no polling) — leaf in green for `power-saver`, gauge in accent blue for
  `balanced`, speedometer in warm amber for `performance`. Click it to cycle
  power-saver → balanced → performance (or power-saver → balanced when
  `hasPerformanceProfile` is false). `qs -p ~/.config/quickshell ipc call
  powerprofile status` reports the active profile and `... powerprofile
  cycle` does the same as clicking.
- Battery: UPower's aggregate `DisplayDevice` is shown next to the power
  profile on laptops via the native `Quickshell.Services.UPower` binding
  (D-Bus reactive, no polling) — a state/level glyph (charging, full, 80/60/
  20, alert) plus percentage. Charging uses the accent colour, ≤20% turns
  amber, ≤10% turns red, and the widget is hidden on desktops or systems
  without a laptop battery. `qs -p ~/.config/quickshell ipc call battery
  status` reports percentage and state (or `unavailable`).
- Quickshell is a systemd user unit, so it can be managed easily:
  ```sh
  systemctl --user restart quickshell.service   # reload
  systemctl --user status quickshell.service    # state
  journalctl --user -u quickshell.service -e    # logs
  ```
- GPU support: `mesa` (pulled in by niri/Quickshell) provides OpenGL and
  VA-API; `install.sh` installs the matching Vulkan driver for AMD
  (`vulkan-radeon`) or Intel (`vulkan-intel`), and with `--gaming` also the
  32-bit driver (`lib32-vulkan-radeon` / `lib32-vulkan-intel`). NVIDIA GPUs
  are not auto-configured; install `nvidia-open` (or `nvidia-open-dkms`)
  manually, plus `lib32-nvidia-utils` for gaming.
- niri reloads `config.kdl` automatically on save; validate it with:
  ```sh
  niri validate -c ~/.config/niri/config.kdl
  ```
- See [Troubleshooting](troubleshooting.md) for post-session checks.

## Theming defaults

- Desktop background: solid `#161b22` (`layout { background-color "#161b22"; }`).
- Window rules: 10px rounded corners, 90% opacity, clipped geometry, background
  blur (xray off) with `noise 0.02` / `saturation 1.2`; floating windows use
  12px corners and 85% opacity.
- Bar: floating 48 px glass pill with `Qt.rgba(0.10, 0.12, 0.16, 0.38)`
  background and rounded corners. Items are grouped left-to-right as:
  logo/launcher | CPU, memory and power-profile indicator | workspace pills
  (and the optional focused-window title, commented out by default) …
  combined date/time (`ddd d MMM  HH:mm`) | notification bell … battery,
  volume/microphone, brightness, bluetooth, network and system tray |
  stay-awake indicator (only while enabled) | power button. Separators
  appear only between visible groups. CPU and memory are read from `/proc`
  with Quickshell `FileView`; niri state is fetched with `niri msg -j` every
  2 seconds; battery and power profile are reactive
  `Quickshell.Services.UPower` bindings over D-Bus. Hovering a bar control
  shows a shared glass tooltip just below the bar: the state lives on the
  shell root, and one transparent overlay `PanelWindow` per screen renders
  it with an empty input mask (`Region {}`) and `focusable: false`, so it
  never intercepts clicks or keyboard focus.
- Power menu: clicking the power button opens a centered full-screen overlay
  with a Fuzzel-palette card (background `#1a202b` at 90% alpha, 2px
  `#ffffff40` border, radius 14, selection `#8bd5ff33`) and Nerd Font icons for
  Lock, Stay awake, Log out, Suspend, Reboot, and Shutdown. Lock invokes the
  in-shell lock directly; Stay awake toggles idle handling and shows `on`
  while active. Escape or clicking the backdrop closes it; Up/Down cycle the
  selection and Return/Enter runs it. The action list and Fuzzel palette
  colors are defined in `shell.qml`.
- The popups and the launcher share the glass palette and the
  `JetBrainsMono Nerd Font` family; fuzzel is gone.
- The lock screen uses the glass palette from `~/.config/quickshell/Theme.qml`:
  the blurred image from `WallpaperService.wallpaperUrl` behind a 45% `#161b22`
  overlay — or solid `#161b22` when no wallpaper is set — with a
  JetBrainsMono clock and a glass password card matching the bar pill
  (`Qt.rgba(0.10, 0.12, 0.16, 0.38)` fill, `Qt.rgba(1, 1, 1, 0.18)`
  border).
- System colour scheme: `org.gnome.desktop.interface color-scheme` is set to
  `prefer-dark`. `xdg-desktop-portal-gnome` (picked by niri’s own
  `niri-portals.conf`) exposes it as `org.freedesktop.appearance color-scheme`,
  which Chromium/Brave/Electron read first — falling back to the GTK theme
  while it is unset — and which GTK4/libadwaita read directly, so apps set to
  "match the system" render dark. GTK3 has no GSettings bridge (and niri runs
  no XSettings manager), so `~/.config/gtk-3.0/settings.ini` carries the same
  preference for GTK3 apps. Qt apps are not covered and keep Qt’s light
  default.
