# Troubleshooting and Recovery

## After the session starts

Useful checks:

```sh
glxinfo -B            # GPU renderer (mesa-utils)
bluetoothctl show     # Bluetooth adapter
powerprofilesctl get  # active power profile (power-profiles-daemon)
systemctl status bluetooth systemd-timesyncd fstrim.timer power-profiles-daemon
niri validate -c ~/.config/niri/config.kdl
```

Quickshell is managed as a systemd user unit:

```sh
systemctl --user restart quickshell.service   # reload
systemctl --user status quickshell.service    # state
journalctl --user -u quickshell.service -e    # logs
qs list                                        # running Quickshell instances
qs -p ~/.config/quickshell ipc call lock open  # lock the screen (same as Mod+Shift+L)
qs -p ~/.config/quickshell ipc call idle status  # armed timeouts + inhibit holders
qs -p ~/.config/quickshell ipc call sleep status # delay inhibitor + watcher state
qs -p ~/.config/quickshell ipc call powerprofile status # active power profile
qs -p ~/.config/quickshell ipc call battery status     # battery percentage + state (or unavailable)
systemd-inhibit --list                           # the delay inhibitor should appear (who: monarch, mode: delay)
```

A Quickshell restart is required after the installer adds new
`pragma Singleton` files (such as the lock module): hot-reload does not
refresh the qmldir cache, so a restarted shell is the only way the new
singletons register.

Polkit prompts (in-shell since polkit-gnome was replaced): check the agent
registered — `journalctl --user -u quickshell.service | grep PolkitService`
should show `registered at /org/monarch/PolkitAgent`. If prompts stopped
appearing, another agent probably holds the session (the log line says so).

**Monitor brightness (DDC/CI) not controllable.** In order of likelihood:

1. The monitor's OSD has DDC/CI disabled (common default on gaming
   monitors) — enable it in the monitor's own menu.
2. `ddcutil detect` prints nothing — check `ls /dev/i2c-*` (the i2c-dev
   module must be loaded; the installer modprobes it and loads it at
   boot), and that the current user can read the node (`ls -la /dev/i2c-*`
   should show a `+` ACL for the logged-in user; re-run the installer to
   re-apply the udev rule).
3. `ddcutil detect` finds the display but `ddcutil getvcp 10` fails —
   some monitors refuse DDC while their OSD menu is open.

`qs -p ~/.config/quickshell ipc call brightness status` reports what the
shell sees. With nothing controllable, the bar widget stays hidden and
the service stays quiet — that is the designed fallback, not a failure.

**If Niri does not start from the TTY** check `niri validate -c
~/.config/niri/config.kdl` and `journalctl --user -b`; the TTY shell stays
available, so fix the problem and re-run `niri-session`.

**Abandoned prompts cost a failed-login strike.** `pam_faillock` counts a
cancelled or abandoned authentication prompt (and a wrong password) as a
failed login; at the default `deny=3`, three of them lock the account —
TTYs included — for `unlock_time`. The dialog's two-step Escape exists to
avoid spending strikes on stray keypresses. If you ever burn strikes while
testing prompts, reset the counter with
`sudo faillock --user "$USER" --reset` and check it with
`faillock --user "$USER"`.

If Quickshell dies while the screen is locked, the ext-session-lock
protocol keeps the session locked with no password field — that is the
security property of the protocol. Recovery is a TTY (Ctrl+Alt+F3): log in
and end the session from there (`loginctl terminate-session`, then log in
again on the TTY and run `niri-session`). This is the known trade-off of an
in-shell lock
screen (swaylock, as a separate process, did not share it).

## Rolling back

- Restore a backed up file: `cp ~/.config/niri/config.kdl.monarch.bak ~/.config/niri/config.kdl`
  (or the matching `.monarch.bak.<timestamp>` file).
- Undo the managed `.bashrc` block by removing everything between
  `# >>> monarch >>>` and `# <<< monarch <<<`. If installed with
  `--autostart`, remove the same marker block from `~/.bash_profile` (or
  restore `~/.bash_profile.monarch.bak`) to go back to manual
  `niri-session` startup.
- Undo the dark colour scheme with
  `gsettings reset org.gnome.desktop.interface color-scheme` (the installer
  prints the previous value whenever it changes the key) and by deleting
  `~/.config/gtk-3.0/settings.ini`.
- Remove generated files:
  ```sh
  systemctl --user disable --now quickshell.service
  rm -f ~/.config/niri/config.kdl \
        ~/.config/niri/monitor.kdl \
        ~/.config/quickshell/shell.qml \
        ~/.config/quickshell/Theme.qml \
        ~/.config/quickshell/Glyphs.qml \
        ~/.config/quickshell/lock/ \
        ~/.config/quickshell/system/ \
        ~/.config/quickshell/notifications/ \
        ~/.config/quickshell/polkit/ \
        ~/.config/quickshell/network/ \
        ~/.config/quickshell/bluetooth/ \
        ~/.config/quickshell/brightness/ \
        ~/.config/quickshell/audio/ \
        ~/.config/quickshell/launcher/ \
        ~/.config/quickshell/clipboard/ \
        ~/.config/quickshell/wallpaper/ \
        ~/.config/quickshell/calendar/ \
        ~/.config/systemd/user/quickshell.service \
        ~/.config/gtk-3.0/settings.ini
  sudo rm -f /etc/systemd/zram-generator.conf \
             /etc/systemd/logind.conf.d/monarch.conf \
             /etc/systemd/system/getty@.service.d/numlock.conf \
             /etc/pam.d/qslock \
             /etc/modules-load.d/monarch-i2c.conf \
             /etc/udev/rules.d/70-monarch-i2c-uaccess.rules \
             /etc/xdg/mimeapps.list
  systemctl --user daemon-reload
  sudo systemctl daemon-reload
  ```
  Restore `/etc/bluetooth/main.conf` from `/etc/bluetooth/main.conf.monarch.bak` if you
  want to undo `AutoEnable=true`. The bundled default wallpaper can be removed
  with `rm -f ~/Pictures/wallpapers/wallpaper.jpg` (other wallpapers and the
  `~/Pictures` directories are left alone).
- Restore `/etc/pam.d/login` from `/etc/pam.d/login.monarch.bak` to drop
  the `pam_gnome_keyring` hooks. `getty@tty1` is the default login path, so
  no display manager needs to be re-enabled.
- With `--gaming`, restore `/etc/pacman.conf` from
  `/etc/pacman.conf.monarch.bak` (or its timestamped variant) if you want to
  remove `[multilib]`, and optionally remove your user from the `input` group:
  `sudo gpasswd -d "$USER" input`. Gaming packages can be removed with
  `sudo pacman -Rns steam lutris vice` and, if installed,
  `sudo pacman -Rns xpadneo-dkms`.
- Packages are ordinary pacman packages and can be removed with `pacman -Rns`.
