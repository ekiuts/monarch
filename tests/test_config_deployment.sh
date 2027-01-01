#!/usr/bin/env bash
# Regression tests for install.sh config deployment.
set -Eeuo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

# Build a fresh installer from delta.sh + configs/ so the tests never depend
# on a stale checkout-local install.sh (which is gitignored).
readonly INSTALLER="$TMP_ROOT/install.sh"
"$REPO_DIR/build.sh" --output "$INSTALLER" >/dev/null

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

pass() {
    printf 'ok - %s\n' "$*"
}

# Run write_niri_config() from install.sh in an isolated HOME, passing the
# given installer flags through parse_args().
run_niri_config() {
    local home="$1"
    shift
    HOME="$home" bash -c '
        source "$1"
        shift
        parse_args "$@"
        write_niri_config
    ' _ "$INSTALLER" "$@"
}

assert_bindings_present() {
    local config="$1"
    local binding
    for binding in Mod+Y Mod+Z Mod+G Mod+N Mod+B; do
        grep -q "^[[:space:]]*${binding}[[:space:]]" "$config" ||
            fail "missing ${binding} binding in $config"
    done
}

# The bar has one shared styled tooltip overlay: a click-through,
# non-focusable PanelWindow per screen driven by shared state and hover
# handlers on the controls.
test_shared_tooltip() {
    local home="$TMP_ROOT/tooltip-home"
    local shell="$home/.config/quickshell/shell.qml"
    mkdir -p "$home"

    HOME="$home" bash -c 'source "$1"; write_quickshell_config' \
        _ "$INSTALLER" >/dev/null

    grep -q 'property string tooltipText' "$shell" ||
        fail "shell.qml has no shared tooltip text state"
    grep -q 'function showTooltip' "$shell" ||
        fail "shell.qml has no showTooltip helper"
    grep -q 'function hideTooltip' "$shell" ||
        fail "shell.qml has no hideTooltip helper"
    grep -q 'mask: Region {}' "$shell" ||
        fail "tooltip overlay is not click-through (missing empty Region mask)"
    grep -q 'focusable: false' "$shell" ||
        fail "tooltip overlay is not non-focusable"
    grep -q 'exclusionMode: ExclusionMode.Ignore' "$shell" ||
        fail "tooltip overlay does not ignore the exclusive zone"
    grep -q 'onEntered: root.showTooltip' "$shell" ||
        fail "bar widgets have no tooltip hover handlers"
    if [[ "$(grep -c 'onEntered: root.showTooltip' "$shell")" -lt 10 ]]; then
        fail "too few bar widgets have tooltip hover handlers"
    fi
    grep -q 'root.hideTooltip()' "$shell" ||
        fail "tooltips are never hidden"

    pass "shared click-through tooltip overlay is wired to bar widgets"
}

# udiskie uses SmartTray so its StatusNotifierItem is hidden while no
# handled USB/removable device is connected.
test_udiskie_smart_tray() {
    local home="$TMP_ROOT/udiskie-home"
    local config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    run_niri_config "$home" >/dev/null
    HOME="$home" bash -c 'source "$1"; write_quickshell_config' \
        _ "$INSTALLER" >/dev/null

    grep -q 'spawn-at-startup "udiskie" "--smart-tray" "--appindicator"' "$config" ||
        fail "niri config does not run udiskie with --smart-tray"
    if grep -q 'spawn-at-startup "udiskie" "--tray"' "$config"; then
        fail "niri config still uses udiskie's always-visible --tray"
    fi
    local shell="$home/.config/quickshell/shell.qml"
    grep -q 'Status.Passive' "$shell" ||
        fail "shell.qml does not filter Passive status tray items"
    grep -q 'model: root.visibleTrayItems' "$shell" ||
        fail "tray Repeater does not use root.visibleTrayItems"

    pass "udiskie smart tray hides the icon when no device is connected"
}

# Opt-in --autostart writes a managed ~/.bash_profile block that starts
# niri-session only after a tty1 login, preserves existing content, is
# idempotent, and is left alone by runs without the flag.
test_autostart_bash_profile() {
    local home="$TMP_ROOT/autostart-home"
    local fresh="$TMP_ROOT/autostart-fresh"
    local dry="$TMP_ROOT/autostart-dry"
    local stub_bin="$home/stub-bin"
    local profile="$home/.bash_profile"
    local before after login_out login_rc
    mkdir -p "$home" "$fresh" "$dry" "$stub_bin"
    printf 'export KEEP_ME=1\nexport PATH="%s:/usr/bin:/bin"\n' "$stub_bin" >"$profile"

    before="$(cat "$profile"; printf x)"
    HOME="$home" bash -c 'source "$1"; parse_args; write_bash_profile_config' \
        _ "$INSTALLER" >/dev/null 2>&1
    [[ "$(cat "$profile"; printf x)" == "$before" ]] ||
        fail "no-flag run modified an existing .bash_profile"
    if grep -qF '# >>> monarch >>>' "$profile"; then
        fail "no-flag run added an autostart block to .bash_profile"
    fi

    HOME="$home" bash -c 'source "$1"; shift; parse_args "$@"; write_bash_profile_config' \
        _ "$INSTALLER" --autostart >/dev/null 2>&1
    grep -qxF 'export KEEP_ME=1' "$profile" ||
        fail "--autostart dropped existing .bash_profile content"
    grep -qxF '# >>> monarch >>>' "$profile" ||
        fail "--autostart did not add the managed block start marker"
    grep -qxF '# <<< monarch <<<' "$profile" ||
        fail "--autostart did not add the managed block end marker"
    grep -q 'niri-session' "$profile" ||
        fail "--autostart block does not start niri-session"
    grep -q '"/dev/tty1"' "$profile" ||
        fail "--autostart block is not restricted to /dev/tty1"
    [[ -f "$profile.monarch.bak" ]] ||
        fail "--autostart did not back up the existing .bash_profile"

    before="$(cat "$profile"; printf x)"
    HOME="$home" bash -c 'source "$1"; shift; parse_args "$@"; write_bash_profile_config' \
        _ "$INSTALLER" --autostart >/dev/null 2>&1
    after="$(cat "$profile"; printf x)"
    [[ "$before" == "$after" ]] || fail "--autostart rerun changed .bash_profile"

    HOME="$home" bash -c 'source "$1"; parse_args; write_bash_profile_config' \
        _ "$INSTALLER" >/dev/null 2>&1
    after="$(cat "$profile"; printf x)"
    [[ "$before" == "$after" ]] ||
        fail "no-flag rerun removed an existing autostart block"

    HOME="$fresh" bash -c 'source "$1"; parse_args; write_bash_profile_config' \
        _ "$INSTALLER" >/dev/null 2>&1
    [[ ! -e "$fresh/.bash_profile" ]] ||
        fail "no-flag run created .bash_profile"

    HOME="$dry" bash -c 'source "$1"; shift; parse_args "$@"; write_bash_profile_config' \
        _ "$INSTALLER" --dry-run --autostart >/dev/null 2>&1
    [[ ! -e "$dry/.bash_profile" ]] ||
        fail "dry run created .bash_profile"

    # Regression: niri-session re-execs a login shell to import its
    # environment; that shell sources .bash_profile again. Without the
    # exported guard the block recursively starts niri-session and hangs the
    # login. Simulate both with stubs in a real login shell.
    cat >"$stub_bin/niri-session" <<'EOF'
#!/bin/sh
if [ "$1" != '-l' ]; then
    exec "$SHELL" -l -c "exec $0 -l $*"
fi
echo FAKE_NIRI_SESSION
EOF
    chmod +x "$stub_bin/niri-session"

    cat >"$stub_bin/tty" <<'EOF'
#!/bin/sh
echo /dev/tty1
EOF
    chmod +x "$stub_bin/tty"

    login_out="$(timeout 5 env -i HOME="$home" SHELL=/bin/bash \
        /bin/bash -l -c 'echo LOGIN_SHELL_REACHED' 2>&1)" && login_rc=0 || login_rc=$?
    [[ "$login_rc" -eq 0 ]] ||
        fail "--autostart login shell hung (exit $login_rc)"
    [[ "$(grep -c 'FAKE_NIRI_SESSION' <<<"$login_out")" -eq 1 ]] ||
        fail "--autostart did not start niri-session exactly once: $login_out"
    grep -qxF 'LOGIN_SHELL_REACHED' <<<"$login_out" ||
        fail "--autostart did not return control to the login shell"

    # A login on another TTY must stay a plain shell.
    cat >"$stub_bin/tty" <<'EOF'
#!/bin/sh
echo /dev/tty2
EOF
    login_out="$(timeout 5 env -i HOME="$home" SHELL=/bin/bash \
        /bin/bash -l -c 'echo LOGIN_SHELL_REACHED' 2>&1)" && login_rc=0 || login_rc=$?
    [[ "$login_rc" -eq 0 ]] || fail "non-tty1 login shell failed (exit $login_rc)"
    if grep -q 'FAKE_NIRI_SESSION' <<<"$login_out"; then
        fail "--autostart started niri-session on a non-tty1 login"
    fi

    pass "opt-in --autostart writes/preserves managed .bash_profile block"
}

test_extras_survive_no_flag_run() {
    local home="$TMP_ROOT/extras-home"
    local config="$home/.config/niri/config.kdl"
    local before after binding
    mkdir -p "$home/.config/niri"

    run_niri_config "$home" --extras >/dev/null
    assert_bindings_present "$config"

    before="$(cat "$config"; printf x)"
    run_niri_config "$home" >/dev/null
    after="$(cat "$config"; printf x)"

    [[ "$before" == "$after" ]] ||
        fail "no-flag run changed the Niri config from a previous --extras run"
    assert_bindings_present "$config"
    for binding in Mod+Y Mod+Z Mod+G Mod+N Mod+B; do
        grep -q "^[[:space:]]*${binding}[[:space:]]" "$config" ||
            fail "no-flag run deleted ${binding} binding"
    done
    [[ ! -e "$config.monarch.bak" ]] ||
        fail "unchanged no-flag run unexpectedly backed up $config"

    pass "no-flag install keeps bindings from a previous --extras install"
}

test_plain_install_has_no_extras_bindings() {
    local home="$TMP_ROOT/plain-home"
    local config="$home/.config/niri/config.kdl"
    local binding
    mkdir -p "$home/.config/niri"

    run_niri_config "$home" >/dev/null
    [[ -f "$config" ]] || fail "no-flag run did not write $config"
    for binding in Mod+Y Mod+Z Mod+G Mod+N Mod+B; do
        if grep -q "^[[:space:]]*${binding}[[:space:]]" "$config"; then
            fail "plain install unexpectedly contains ${binding} binding"
        fi
    done
    if grep -q '@@EXTRAS_BINDS@@' "$config"; then
        fail "plain install left the @@EXTRAS_BINDS@@ placeholder in $config"
    fi

    pass "plain install does not add extras bindings or leave its placeholder"
}

test_lock_is_manual_only() {
    local home="$TMP_ROOT/lock-home"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    HOME="$home" bash -c '
        source "$1"
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    grep -q 'Mod+Shift+L.*qs .*ipc call lock open' "$niri_config" ||
        fail "niri config is missing the Mod+Shift+L in-shell lock keybinding"
    if grep -qi swaylock "$niri_config"; then
        fail "niri config still references swaylock"
    fi
    if grep -q 'spawn-at-startup "swayidle"' "$niri_config"; then
        fail "niri config still starts swayidle automatically"
    fi

    pass "screen locking is manual via Mod+Shift+L (in-shell Quickshell lock)"
}

# swaylock is fully replaced: the repo ships no swaylock config, the
# installer defines no deploy function for it, and a config left by an
# earlier release is backed up and removed.
test_swaylock_fully_removed() {
    local home="$TMP_ROOT/swaylock-home"
    local legacy="$home/.config/swaylock/config"
    mkdir -p "$home/.config/swaylock"
    printf 'color=#161b22\n' > "$legacy"

    [[ ! -e "$REPO_DIR/configs/swaylock" ]] ||
        fail "configs/swaylock still exists in the repository"
    # 2>/dev/null: a missing function makes the sourced installer's ERR trap
    # print "Monarch failed (exit 1)" on stderr before exiting; that noise is
    # the expected outcome here, not a real failure.
    if HOME="$home" bash -c 'source "$1" && declare -F write_swaylock_config >/dev/null' \
        _ "$INSTALLER" 2>/dev/null; then
        fail "install.sh still defines write_swaylock_config"
    fi

    HOME="$home" bash -c '
        source "$1"
        remove_legacy_swaylock_config
    ' _ "$INSTALLER" >/dev/null

    [[ ! -f "$legacy" ]] ||
        fail "legacy swaylock config was not removed"
    [[ -f "$legacy.monarch.bak" ]] ||
        fail "legacy swaylock config was removed without a backup"

    pass "swaylock fully replaced by the in-shell lock"
}

# The lock module files deploy, singleton pragmas stay on line 1 (a pragma
# below a header comment silently registers the file as a non-singleton
# type), and shell.qml imports/instantiates the lock and its IPC handler.
test_lock_module_deploys() {
    local home="$TMP_ROOT/lockmod-home"
    local qml_dir="$home/.config/quickshell"
    local f
    mkdir -p "$home"

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_theme
        write_quickshell_lock
        write_quickshell_config
    ' _ "$INSTALLER" >/dev/null

    for f in Theme.qml lock/Lock.qml lock/LockService.qml lock/LockSurface.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    for f in Theme.qml lock/LockService.qml; do
        head -n 1 "$qml_dir/$f" | grep -qx 'pragma Singleton' ||
            fail "$f does not start with pragma Singleton on line 1"
    done
    grep -q 'import qs.lock' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.lock"
    grep -q 'Lock { }' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate Lock"
    grep -q 'target: "lock"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the lock IPC handler"

    pass "quickshell lock module deploys with singletons intact"
}

# The system module (idle + suspend locking) deploys with singleton pragmas
# on line 1, the inhibit bridge alongside, and shell.qml bootstrapping both
# services plus their IPC handlers.
test_idle_sleep_module_deploys() {
    local home="$TMP_ROOT/idlesleep-home"
    local qml_dir="$home/.config/quickshell"
    local f
    mkdir -p "$home"

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_system
        write_quickshell_config
    ' _ "$INSTALLER" >/dev/null

    for f in system/IdleService.qml system/SleepService.qml system/inhibit-bridge.py; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    for f in system/IdleService.qml system/SleepService.qml; do
        head -n 1 "$qml_dir/$f" | grep -qx 'pragma Singleton' ||
            fail "$f does not start with pragma Singleton on line 1"
    done
    grep -q 'import qs.system' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.system"
    grep -q 'IdleService.bootstrap()' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bootstrap IdleService"
    grep -q 'SleepService.bootstrap()' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bootstrap SleepService"
    grep -q 'target: "idle"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the idle IPC handler"
    grep -q 'target: "sleep"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the sleep IPC handler"
    grep -q 'visible: !IdleService.enabled' "$qml_dir/shell.qml" ||
        fail "shell.qml has no stay-awake bar indicator"
    grep -q 'onClicked: IdleService.toggle()' "$qml_dir/shell.qml" ||
        fail "stay-awake bar indicator does not toggle idle handling"

    local power_actions power_action_fn
    power_actions="$(awk '/readonly property var powerActions/,/^    \]/' "$qml_dir/shell.qml")"
    grep -q 'label: "Lock"' <<<"$power_actions" ||
        fail "power menu is missing the Lock entry"
    grep -q 'action: "lock"' <<<"$power_actions" ||
        fail "power menu Lock entry is not wired to an action"
    grep -q 'label: "Stay awake"' <<<"$power_actions" ||
        fail "power menu is missing the Stay awake entry"
    grep -q 'action: "toggleIdle"' <<<"$power_actions" ||
        fail "power menu Stay awake entry is not wired to an action"
    power_action_fn="$(awk '/^    function runPowerAction\(index\)/,/^    }/' "$qml_dir/shell.qml")"
    grep -q 'LockService.lock()' <<<"$power_action_fn" ||
        fail "power menu Lock action does not call LockService.lock()"
    grep -q 'IdleService.toggle()' <<<"$power_action_fn" ||
        fail "power menu Stay awake action does not call IdleService.toggle()"

    pass "quickshell idle/sleep module deploys with singletons intact"
}

# The in-shell notification daemon deploys (singleton pragma on line 1),
# shell.qml wires the popup stack and the focused-screen binding, and mako
# is fully replaced: no package line, no deploy function, no niri spawn,
# and a config left by an earlier release is backed up and removed.
test_notifications_module_deploys() {
    local home="$TMP_ROOT/notifications-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    local legacy="$home/.config/mako/config"
    mkdir -p "$home/.config/mako"
    printf 'background-color=#161b22\n' > "$legacy"

    [[ ! -e "$REPO_DIR/configs/mako" ]] ||
        fail "configs/mako still exists in the repository"
    if grep -qE '^[[:space:]]+mako$' "$INSTALLER"; then
        fail "install.sh still installs the mako package"
    fi
    # 2>/dev/null: a missing function makes the sourced installer's ERR trap
    # print "Monarch failed (exit 1)" on stderr before exiting; that noise is
    # the expected outcome here, not a real failure.
    if HOME="$home" bash -c 'source "$1" && declare -F write_mako_config >/dev/null' \
        _ "$INSTALLER" 2>/dev/null; then
        fail "install.sh still defines write_mako_config"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_notifications
        write_quickshell_config
        write_niri_config
        remove_legacy_mako_config
    ' _ "$INSTALLER" >/dev/null 2>&1

    local f
    for f in notifications/NotificationService.qml notifications/NotificationCard.qml \
        notifications/NotificationCenter.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/notifications/NotificationService.qml" | grep -qx 'pragma Singleton' ||
        fail "NotificationService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.notifications' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.notifications"
    grep -q 'NotificationService.currentScreen' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bind NotificationService.currentScreen"
    grep -q 'NotificationCard {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not delegate to NotificationCard"
    grep -q 'NotificationCenter {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate NotificationCenter"
    grep -q 'openNotificationCenter' "$qml_dir/shell.qml" ||
        fail "shell.qml has no notification center open wiring"
    grep -q 'onCloseRequested: root.closeNotificationCenter()' "$qml_dir/shell.qml" ||
        fail "NotificationCenter is not wired to closeNotificationCenter"
    if ! awk '/^    function closeModals\(\)/,/^    }/' "$qml_dir/shell.qml" |
        grep -q 'root.notificationCenterOpen = false'; then
        fail "closeModals does not close the notification center"
    fi
    grep -q 'NotificationService.dndEnabled' "$qml_dir/shell.qml" ||
        fail "bar bell does not reflect Do-not-disturb state"
    grep -q 'NotificationService.toggleDnd()' "$qml_dir/notifications/NotificationCenter.qml" ||
        fail "NotificationCenter has no Do-not-disturb toggle"
    grep -q 'NotificationService.removeHistoryEntry' "$qml_dir/notifications/NotificationCenter.qml" ||
        fail "NotificationCenter cannot remove individual history entries"
    grep -q 'NotificationService.clearHistory()' "$qml_dir/notifications/NotificationCenter.qml" ||
        fail "NotificationCenter cannot clear history"
    grep -q 'NotificationService.clearAll()' "$qml_dir/notifications/NotificationCenter.qml" ||
        fail "NotificationCenter Clear all does not dismiss live notifications"
    grep -q 'function relativeTimeFor' "$qml_dir/notifications/NotificationService.qml" ||
        fail "NotificationService does not expose relativeTimeFor for history rows"
    grep -q 'function removeHistoryEntry' "$qml_dir/notifications/NotificationService.qml" ||
        fail "NotificationService does not expose removeHistoryEntry"
    grep -q '^import Quickshell.Io$' "$qml_dir/notifications/NotificationService.qml" ||
        fail "NotificationService.qml is missing the Quickshell.Io import for FileView"
    grep -q 'notification-history.json' "$qml_dir/notifications/NotificationService.qml" ||
        fail "NotificationService.qml does not persist notification history"
    grep -q 'property var history: \[\]' "$qml_dir/notifications/NotificationService.qml" ||
        fail "NotificationService.qml does not expose history"
    grep -q 'historyLimit' "$qml_dir/notifications/NotificationService.qml" ||
        fail "NotificationService.qml does not cap persisted history"
    if grep -q 'spawn-at-startup "mako"' "$niri_config"; then
        fail "niri config still spawns mako"
    fi
    [[ ! -f "$legacy" ]] ||
        fail "legacy mako config was not removed"
    [[ -f "$legacy.monarch.bak" ]] ||
        fail "legacy mako config was removed without a backup"

    pass "in-shell notifications deploy; mako fully replaced"
}

# The wallpaper service + picker deploy (singleton pragma on line 1), the
# shell/lock wiring uses WallpaperService, the installer no longer creates
# the old symlink or script, and the legacy script cleanup exists.
test_wallpaper_picker() {
    local home="$TMP_ROOT/wallpaper-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    [[ ! -e "$REPO_DIR/configs/bin/monarch-wallpaper" ]] ||
        fail "configs/bin/monarch-wallpaper still exists in the repository"
    if grep -qE 'WALLPAPER_CONFIG|write_wallpaper_link|WALLPAPER_SCRIPT|@@CONFIG:bin/monarch-wallpaper@@' "$INSTALLER"; then
        fail "install.sh still deploys the wallpaper symlink or script"
    fi
    if ! HOME="$home" bash -c 'source "$1" && declare -F remove_legacy_wallpaper_script >/dev/null' \
        _ "$INSTALLER" 2>/dev/null; then
        fail "install.sh no longer defines remove_legacy_wallpaper_script"
    fi
    if ! awk '/^remove_legacy_wallpaper_script\(\)/,/^}/' "$INSTALLER" | grep -q 'sudo cp'; then
        fail "remove_legacy_wallpaper_script does not back up with sudo"
    fi
    if ! awk '/^remove_legacy_wallpaper_script\(\)/,/^}/' "$INSTALLER" | grep -q 'sudo rm'; then
        fail "remove_legacy_wallpaper_script does not remove with sudo"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_wallpaper
        write_quickshell_lock
        write_quickshell_config
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    local f
    for f in wallpaper/WallpaperService.qml wallpaper/WallpaperPopup.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/wallpaper/WallpaperService.qml" | grep -qx 'pragma Singleton' ||
        fail "WallpaperService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.wallpaper' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.wallpaper"
    grep -q 'WallpaperService.bootstrap()' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bootstrap WallpaperService"
    grep -q 'WallpaperService.wallpaperUrl' "$qml_dir/lock/LockSurface.qml" ||
        fail "LockSurface.qml does not read WallpaperService.wallpaperUrl"
    if grep -q 'niri/wallpaper.jpg' "$qml_dir/lock/LockSurface.qml"; then
        fail "LockSurface.qml still reads the legacy wallpaper symlink"
    fi
    grep -q 'Quickshell.screens\[0\].name' "$qml_dir/shell.qml" ||
        fail "focusedOutput has no first-screen fallback before the niri poll lands"
    grep -q 'WallpaperService.setWallpaper' "$qml_dir/wallpaper/WallpaperPopup.qml" ||
        fail "WallpaperPopup.qml does not hand picks to WallpaperService"
    if grep -q 'monarch-wallpaper' "$qml_dir/wallpaper/WallpaperPopup.qml"; then
        fail "WallpaperPopup.qml still invokes monarch-wallpaper"
    fi
    grep -q 'Qt.Key_Up' "$qml_dir/wallpaper/WallpaperPopup.qml" ||
        fail "WallpaperPopup.qml does not handle the Up arrow"
    grep -q 'Qt.Key_Down' "$qml_dir/wallpaper/WallpaperPopup.qml" ||
        fail "WallpaperPopup.qml does not handle the Down arrow"
    grep -q 'panel.applySelected()' "$qml_dir/wallpaper/WallpaperPopup.qml" ||
        fail "WallpaperPopup.qml does not apply the keyboard selection"
    grep -q 'spawn-at-startup "awww-daemon"' "$niri_config" ||
        fail "niri config no longer starts awww-daemon"
    if grep -qE 'awww img|spawn.*wallpaper\.jpg' "$niri_config"; then
        fail "niri config still applies wallpaper itself"
    fi

    pass "wallpaper service/picker deploy; symlink and script removed"
}

# xdg-user-dirs is installed and the installer seeds the default wallpaper
# and the ~/Pictures subdirectories without overwriting user files.
test_xdg_user_dirs_and_default_wallpaper() {
    local home="$TMP_ROOT/user-dirs-home"
    local dry="$TMP_ROOT/user-dirs-dry"
    local dest="$home/Pictures/wallpapers/wallpaper.jpg"
    mkdir -p "$home" "$dry"

    grep -qE '^[[:space:]]+xdg-user-dirs[[:space:]]*$' "$INSTALLER" ||
        fail "install.sh does not install xdg-user-dirs"

    HOME="$home" bash -c 'source "$1" && configure_user_dirs && write_default_wallpaper' \
        _ "$INSTALLER" >/dev/null 2>&1
    [[ -f "$dest" ]] || fail "default wallpaper was not written to $dest"
    cmp -s "$REPO_DIR/configs/wallpaper.jpg" "$dest" ||
        fail "deployed default wallpaper does not match configs/wallpaper.jpg"
    [[ -d "$home/Pictures/screenshots" ]] ||
        fail "installer did not create ~/Pictures/screenshots"

    printf 'custom' >"$dest"
    HOME="$home" bash -c 'source "$1" && write_default_wallpaper' _ "$INSTALLER" >/dev/null 2>&1
    [[ "$(cat "$dest")" == "custom" ]] ||
        fail "write_default_wallpaper overwrote an existing wallpaper"

    HOME="$dry" bash -c 'source "$1" && DRY_RUN=1 && configure_user_dirs && write_default_wallpaper' \
        _ "$INSTALLER" >/dev/null 2>&1
    [[ ! -e "$dry/Pictures/wallpapers/wallpaper.jpg" ]] ||
        fail "dry run created the default wallpaper"

    pass "xdg-user-dirs wired; default wallpaper seeded and preserved on re-run"
}

# WallpaperService runtime contract (skipped without a Wayland session):
# migrates the legacy symlink into persisted state, applies through awww,
# removes the old symlink, and setWallpaper persists/applies a new pick.
test_wallpaper_service_runtime() {
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        printf 'ok - wallpaper service assertions skipped (no Wayland session)\n'
        return 0
    fi

    local dir="$TMP_ROOT/wallpaper-runtime"
    local home="$dir/home"
    local stubs="$dir/bin"
    local state="$dir/state"
    local log
    mkdir -p "$dir/config/wallpaper" "$home/Pictures/wallpapers" \
        "$home/.config/niri" "$stubs" "$state"
    cp "$REPO_DIR/configs/quickshell/wallpaper/WallpaperService.qml" \
        "$dir/config/wallpaper/"

    printf '#!/bin/sh\necho "$@" >> "%s/awww.log"\nexit 0\n' "$dir" > "$stubs/awww"
    printf '#!/bin/sh\necho "$@" >> "%s/notify.log"\nexit 0\n' "$dir" > "$stubs/notify-send"
    chmod +x "$stubs/awww" "$stubs/notify-send"
    printf 'fake' > "$home/Pictures/wallpapers/forest.jpg"
    printf 'fake' > "$home/Pictures/wallpapers/ocean.jpg"
    ln -s "$home/Pictures/wallpapers/forest.jpg" "$home/.config/niri/wallpaper.jpg"

    cat > "$dir/config/shell.qml" <<'EOF'
import QtQuick
import Quickshell
import qs.wallpaper
ShellRoot {
    Component.onCompleted: WallpaperService.bootstrap();
    Timer {
        interval: 600
        running: true
        onTriggered: {
            WallpaperService.setWallpaper(
                Quickshell.env("HOME") + "/Pictures/wallpapers/ocean.jpg");
        }
    }
    Timer {
        interval: 1800
        running: true
        onTriggered: {
            console.log("WPTEST_URL=" + WallpaperService.wallpaperUrl);
            console.log("WPTEST_OK");
            Qt.quit();
        }
    }
}
EOF

    log="$(HOME="$home" XDG_STATE_HOME="$state" PATH="$stubs:$PATH" \
        timeout 15 qs -p "$dir/config" 2>&1 || true)"
    if ! grep -q "WPTEST_OK" <<<"$log"; then
        printf '%s\n' "$log" | tail -10 >&2
        fail "WallpaperService runtime test did not finish"
    fi
    grep -q "WPTEST_URL=file://.*ocean.jpg" <<<"$log" ||
        fail "WallpaperService.wallpaperUrl did not update to the pick"
    grep -q 'img .*forest\.jpg' "$dir/awww.log" ||
        fail "WallpaperService did not apply the migrated legacy wallpaper"
    grep -q 'img .*ocean\.jpg' "$dir/awww.log" ||
        fail "WallpaperService did not apply the picked wallpaper"
    [[ ! -e "$home/.config/niri/wallpaper.jpg" && ! -L "$home/.config/niri/wallpaper.jpg" ]] ||
        fail "WallpaperService did not remove the migrated legacy symlink"
    grep -Rqs '"path":"/.*ocean\.jpg"' "$state" ||
        fail "WallpaperService did not persist the picked wallpaper"
    grep -q 'Set to ocean\.jpg' "$dir/notify.log" ||
        fail "WallpaperService did not send the wallpaper toast"

    pass "WallpaperService migrates legacy symlink, persists and applies picks"
}

# The in-shell polkit agent deploys (singleton pragma on line 1), shell.qml
# wires the per-monitor dialog and the bootstrap, and polkit-gnome is fully
# replaced: no package line, no niri spawn.
test_polkit_module_deploys() {
    local home="$TMP_ROOT/polkit-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    if grep -qE '^[[:space:]]+polkit-gnome$' "$INSTALLER"; then
        fail "install.sh still installs the polkit-gnome package"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_polkit
        write_quickshell_config
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    local f
    for f in polkit/PolkitService.qml polkit/PolkitDialog.qml polkit/polkitModel.js; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/polkit/PolkitService.qml" | grep -qx 'pragma Singleton' ||
        fail "PolkitService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.polkit' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.polkit"
    grep -q 'PolkitService.bootstrap()' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bootstrap PolkitService"
    grep -q 'PolkitDialog {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate PolkitDialog"
    if grep -q 'polkit-gnome' "$niri_config"; then
        fail "niri config still spawns polkit-gnome"
    fi

    pass "in-shell polkit agent deploys; polkit-gnome fully replaced"
}

# polkitModel.js is pure formatting logic; assert its contract through a
# throwaway windowless Quickshell instance that quits immediately.
# Skipped when no Wayland session is available.
test_polkit_model() {
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        printf 'ok - polkit model assertions skipped (no Wayland session)\n'
        return 0
    fi

    local dir="$TMP_ROOT/polkit-model"
    local log
    mkdir -p "$dir"
    cp "$REPO_DIR/configs/quickshell/polkit/polkitModel.js" "$dir/"

    cat > "$dir/shell.qml" <<'EOF'
import QtQuick
import Quickshell
import "polkitModel.js" as PolkitModel
ShellRoot {
    Component.onCompleted: {
        let fails = 0;
        function expect(label, got, want) {
            if (got !== want) {
                console.log("POLKITMODEL_FAIL " + label + " got [" + got + "] want [" + want + "]");
                fails++;
            }
        }
        expect("pkexec needed",
            PolkitModel.authorizationLabel("Authentication is needed to run `/usr/bin/pacman' as the super user"),
            "Authorize running '/usr/bin/pacman'");
        expect("pkexec required",
            PolkitModel.authorizationLabel("Authentication is required to run `/usr/bin/foo' as the super user"),
            "Authorize running '/usr/bin/foo'");
        expect("custom passthrough",
            PolkitModel.authorizationLabel("Allow drive formatting?"),
            "Allow drive formatting?");
        expect("empty message", PolkitModel.authorizationLabel(""), "");
        expect("null message", PolkitModel.authorizationLabel(null), "");
        expect("prompt colon+space", PolkitModel.promptLabel("Password: ", "Password"), "Password");
        expect("prompt colon", PolkitModel.promptLabel("Password:"), "Password");
        expect("prompt other label", PolkitModel.promptLabel("Verification code: "), "Verification code");
        expect("prompt empty", PolkitModel.promptLabel("", "Password"), "Password");
        expect("prompt null", PolkitModel.promptLabel(null, "Password"), "Password");
        expect("prompt custom fallback", PolkitModel.promptLabel(null, "PIN"), "PIN");
        if (fails > 0) {
            console.log("POLKITMODEL_ASSERTIONS_FAILED " + fails);
        } else {
            console.log("POLKITMODEL_OK");
        }
        Qt.quit();
    }
}
EOF

    log="$(timeout 15 qs -p "$dir" 2>&1 || true)"
    if grep -q "POLKITMODEL_OK" <<<"$log" && ! grep -q "POLKITMODEL_FAIL" <<<"$log"; then
        pass "polkitModel.js formatting contract holds (11 assertions)"
    else
        grep "POLKITMODEL_" <<<"$log" || true
        fail "polkitModel.js assertions failed"
    fi
}

# Volume and mic control go through the shell's IPC (native PipeWire) and
# the bar's live widget is the feedback; monarch-volume is fully removed.
test_volume_ipc_replaces_script() {
    local home="$TMP_ROOT/volume-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    [[ ! -e "$REPO_DIR/configs/bin/monarch-volume" ]] ||
        fail "configs/bin/monarch-volume still exists in the repository"
    # The removal function and the "Replaces ..." comments legitimately name
    # the old script; the deploy path must be gone.
    if grep -qE 'write_volume_script|@@CONFIG:bin/monarch-volume@@|VOLUME_SCRIPT' "$INSTALLER"; then
        fail "install.sh still deploys monarch-volume"
    fi
    # 2>/dev/null: a missing function makes the sourced installer's ERR trap
    # print "Monarch failed (exit 1)" on stderr before exiting; that noise is
    # the expected outcome here, not a real failure.
    if ! HOME="$home" bash -c 'source "$1" && declare -F remove_legacy_volume_script >/dev/null' \
        _ "$INSTALLER" 2>/dev/null; then
        fail "install.sh no longer defines remove_legacy_volume_script"
    fi
    # The removal targets root-owned /usr/local/bin, so it must use sudo for
    # the backup and the removal (regression guard: a plain-cp version
    # aborts the whole install with "Permission denied").
    if ! awk '/^remove_legacy_volume_script\(\)/,/^}/' "$INSTALLER" | grep -q 'sudo cp'; then
        fail "remove_legacy_volume_script does not back up with sudo"
    fi
    if ! awk '/^remove_legacy_volume_script\(\)/,/^}/' "$INSTALLER" | grep -q 'sudo rm'; then
        fail "remove_legacy_volume_script does not remove with sudo"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_config
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    local target
    for target in volume mic; do
        grep -q "target: \"$target\"" "$qml_dir/shell.qml" ||
            fail "shell.qml does not register the $target IPC handler"
    done
    grep -q 'stepVolume' "$qml_dir/shell.qml" ||
        fail "shell.qml has no native volume control helper"
    grep -q 'micMuted' "$qml_dir/shell.qml" ||
        fail "shell.qml has no mic mute indicator"
    if grep -qE 'spawn.*monarch-volume|execDetached.*monarch-volume' "$niri_config" "$qml_dir/shell.qml"; then
        fail "volume still routes through monarch-volume"
    fi
    grep -q 'ipc call volume up' "$niri_config" ||
        fail "XF86AudioRaiseVolume is not bound to the volume IPC"
    grep -q 'ipc call mic toggle' "$niri_config" ||
        fail "XF86AudioMicMute is not bound to the mic IPC"

    pass "volume/mic are native in-shell; monarch-volume fully removed"
}

# The in-shell network module deploys (singleton pragma on line 1), the bar
# widget and picker are wired, the network IPC target exists, and nm-applet
# is fully replaced: no package, no niri spawn, a stop function for the
# running instance, and nm-connection-editor is now an explicit package.
test_network_module_deploys() {
    local home="$TMP_ROOT/network-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    if grep -qE '^[[:space:]]+network-manager-applet$' "$INSTALLER"; then
        fail "install.sh still installs the network-manager-applet package"
    fi
    if ! grep -qE '^[[:space:]]+nm-connection-editor$' "$INSTALLER"; then
        fail "install.sh does not explicitly install nm-connection-editor"
    fi
    if ! HOME="$home" bash -c 'source "$1" && declare -F stop_legacy_nm_applet >/dev/null' \
        _ "$INSTALLER" 2>/dev/null; then
        fail "install.sh no longer defines stop_legacy_nm_applet"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_network
        write_quickshell_config
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    local f
    for f in network/NetworkService.qml network/NetworkPopup.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/network/NetworkService.qml" | grep -qx 'pragma Singleton' ||
        fail "NetworkService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.network' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.network"
    grep -q 'NetworkPopup {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate NetworkPopup"
    grep -q 'openNetworkPicker' "$qml_dir/shell.qml" ||
        fail "shell.qml has no network picker wiring"
    grep -q 'target: "network"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the network IPC handler"
    if grep -qE 'spawn.*nm-applet' "$niri_config"; then
        fail "niri config still spawns nm-applet"
    fi

    pass "in-shell network module deploys; nm-applet fully replaced"
}

# The in-shell bluetooth picker deploys, the bar widget and picker are
# wired, the bluetooth IPC target exists, and blueman is fully replaced:
# no package, no niri window rule.
test_bluetooth_module_deploys() {
    local home="$TMP_ROOT/bluetooth-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    if grep -qE '^[[:space:]]+blueman$' "$INSTALLER"; then
        fail "install.sh still installs the blueman package"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_bluetooth
        write_quickshell_config
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    [[ -f "$qml_dir/bluetooth/BluetoothPopup.qml" ]] ||
        fail "missing $qml_dir/bluetooth/BluetoothPopup.qml"
    grep -q 'import qs.bluetooth' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.bluetooth"
    grep -q 'BluetoothPopup {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate BluetoothPopup"
    grep -q 'openBluetoothPicker' "$qml_dir/shell.qml" ||
        fail "shell.qml has no bluetooth picker wiring"
    grep -q 'target: "bluetooth"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the bluetooth IPC handler"
    if grep -q 'blueman' "$niri_config"; then
        fail "niri config still has a blueman window rule"
    fi

    pass "in-shell bluetooth picker deploys; blueman fully replaced"
}

# The in-shell brightness module deploys (singleton pragma on line 1), the
# bar widget, popup and IPC are wired, the brightness keys go through IPC,
# and the installer carries the ddcutil package and the i2c enablement.
test_brightness_module_deploys() {
    local home="$TMP_ROOT/brightness-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    if ! grep -qE '^[[:space:]]+ddcutil$' "$INSTALLER"; then
        fail "install.sh does not install ddcutil"
    fi
    # The generated installer embeds the expanded file contents, not the
    # @@CONFIG:@@ placeholders.
    grep -q 'i2c-dev' "$INSTALLER" ||
        fail "install.sh is missing the i2c-dev module load"
    grep -q 'TAG+="uaccess"' "$INSTALLER" ||
        fail "install.sh is missing the i2c udev rule"

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_brightness
        write_quickshell_config
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    local f
    for f in brightness/BrightnessService.qml brightness/BrightnessPopup.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/brightness/BrightnessService.qml" | grep -qx 'pragma Singleton' ||
        fail "BrightnessService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.brightness' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.brightness"
    grep -q 'BrightnessPopup {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate BrightnessPopup"
    grep -q 'BrightnessService.bootstrap()' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bootstrap BrightnessService"
    grep -q 'target: "brightness"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the brightness IPC handler"
    grep -q 'ipc call brightness up' "$niri_config" ||
        fail "XF86MonBrightnessUp is not bound to the brightness IPC"
    if grep -qE 'spawn.*brightnessctl' "$niri_config"; then
        fail "brightness keys still spawn brightnessctl directly"
    fi

    pass "in-shell brightness deploys; keys go through IPC"
}

# The in-shell audio module deploys (singleton pragma on line 1), the bar's
# volume widget opens the picker, audio IPC exists, switching uses the native
# Pipewire preferred-default property, and pavucontrol remains the advanced
# footer.
test_audio_module_deploys() {
    local home="$TMP_ROOT/audio-home"
    local qml_dir="$home/.config/quickshell"
    mkdir -p "$home"

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_audio
        write_quickshell_config
    ' _ "$INSTALLER" >/dev/null

    local f
    for f in audio/AudioService.qml audio/AudioPopup.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/audio/AudioService.qml" | grep -qx 'pragma Singleton' ||
        fail "AudioService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.audio' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.audio"
    grep -q 'AudioPopup {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate AudioPopup"
    grep -q 'AudioService.bootstrap()' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bootstrap AudioService"
    grep -q 'target: "audio"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the audio IPC handler"
    grep -q 'openAudioPicker(bar.screen.name)' "$qml_dir/shell.qml" ||
        fail "bar volume widget click does not open the audio picker"
    if grep -qE 'execDetached\(\["pavucontrol"\]\)' "$qml_dir/shell.qml"; then
        fail "shell.qml still launches pavucontrol directly from the bar"
    fi
    grep -q 'preferredDefaultAudioSink = node' "$qml_dir/audio/AudioService.qml" ||
        fail "AudioService does not switch via Pipewire.preferredDefaultAudioSink"
    grep -q 'PwObjectTracker' "$qml_dir/audio/AudioService.qml" ||
        fail "AudioService does not bind sink audio state with PwObjectTracker"
    grep -q 'isSink' "$qml_dir/audio/AudioService.qml" ||
        fail "AudioService does not filter PipeWire sinks"
    grep -q 'execDetached(\["pavucontrol"\])' "$qml_dir/audio/AudioPopup.qml" ||
        fail "AudioPopup has no pavucontrol advanced footer"

    pass "in-shell audio output picker deploys; volume widget wired to it"
}

# The power-profiles-daemon bar indicator is wired natively (power profile
# via Quickshell.Services.UPower PowerProfiles, no CLI polling), and the
# battery indicator uses UPower's reactive DisplayDevice.
test_power_profile_indicator() {
    local home="$TMP_ROOT/powerprofile-home"
    local qml_dir="$home/.config/quickshell"
    mkdir -p "$home"

    if ! grep -qE '^[[:space:]]+power-profiles-daemon[[:space:]]*$' "$INSTALLER"; then
        fail "install.sh does not install power-profiles-daemon"
    fi
    if ! grep -qE '^[[:space:]]+upower[[:space:]]*$' "$INSTALLER"; then
        fail "install.sh does not install upower"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_glyphs
        write_quickshell_config
    ' _ "$INSTALLER" >/dev/null

    grep -q 'powerSaver: String.fromCodePoint(0xF032A)' "$qml_dir/Glyphs.qml" ||
        fail "Glyphs.qml is missing the power-saver glyph"
    grep -q 'powerBalanced: String.fromCodePoint(0xF029A)' "$qml_dir/Glyphs.qml" ||
        fail "Glyphs.qml is missing the balanced glyph"
    grep -q 'powerPerformance: String.fromCodePoint(0xF04C5)' "$qml_dir/Glyphs.qml" ||
        fail "Glyphs.qml is missing the performance glyph"
    grep -q 'import Quickshell.Services.UPower' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import Quickshell.Services.UPower"
    grep -q 'PowerProfiles.profile = PowerProfile.Balanced' "$qml_dir/shell.qml" ||
        fail "shell.qml does not switch profiles via native PowerProfiles"
    grep -q 'PowerProfiles.hasPerformanceProfile' "$qml_dir/shell.qml" ||
        fail "shell.qml does not respect hasPerformanceProfile"
    if grep -q 'powerprofilesctl' "$qml_dir/shell.qml"; then
        fail "shell.qml still shells out to powerprofilesctl"
    fi

    grep -q 'id: powerProfileControl' "$qml_dir/shell.qml" ||
        fail "shell.qml has no power-profile bar indicator"
    grep -q 'cyclePowerProfile()' "$qml_dir/shell.qml" ||
        fail "power-profile indicator has no click handler"
    grep -q 'target: "powerprofile"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the powerprofile IPC handler"

    grep -q 'batteryCharging: String.fromCodePoint(0xF0084)' "$qml_dir/Glyphs.qml" ||
        fail "Glyphs.qml is missing the battery charging glyph"
    grep -q 'batteryFull: String.fromCodePoint(0xF0079)' "$qml_dir/Glyphs.qml" ||
        fail "Glyphs.qml is missing the battery full glyph"
    grep -q 'batteryAlert: String.fromCodePoint(0xF0083)' "$qml_dir/Glyphs.qml" ||
        fail "Glyphs.qml is missing the battery alert glyph"
    grep -q 'UPower.displayDevice' "$qml_dir/shell.qml" ||
        fail "shell.qml does not bind UPower.displayDevice for the battery"
    grep -q 'isLaptopBattery' "$qml_dir/shell.qml" ||
        fail "shell.qml does not hide the battery indicator when no laptop battery exists"
    grep -q 'id: batteryControl' "$qml_dir/shell.qml" ||
        fail "shell.qml has no battery bar indicator"
    grep -q 'visible: root.batteryVisible' "$qml_dir/shell.qml" ||
        fail "battery indicator does not use the batteryVisible guard"
    grep -q 'UPowerDeviceState.Charging' "$qml_dir/shell.qml" ||
        fail "shell.qml does not use UPowerDeviceState for charging state"
    grep -q 'target: "battery"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the battery IPC handler"

    pass "native power-profile + battery bar indicators wired (UPower)"
}

# The in-shell launcher deploys (singleton pragma on line 1), shell.qml
# wires the popup, IPC and the logo button, Mod+D goes through IPC, and no
# fuzzel launcher spawn remains.
test_launcher_module_deploys() {
    local home="$TMP_ROOT/launcher-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    mkdir -p "$home"

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_launcher
        write_quickshell_config
        write_niri_config
    ' _ "$INSTALLER" >/dev/null

    local f
    for f in launcher/LauncherService.qml launcher/Launcher.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/launcher/LauncherService.qml" | grep -qx 'pragma Singleton' ||
        fail "LauncherService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.launcher' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.launcher"
    grep -q 'Launcher {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate Launcher"
    grep -q 'target: "launcher"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the launcher IPC handler"
    if grep -q 'fuzzelProc' "$qml_dir/shell.qml"; then
        fail "shell.qml still spawns fuzzel for the launcher"
    fi
    grep -q 'runInTerminal' "$qml_dir/launcher/LauncherService.qml" ||
        fail "LauncherService does not handle desktop entries with Terminal=true"
    grep -q 'readonly property string terminal: "alacritty"' \
        "$qml_dir/launcher/LauncherService.qml" ||
        fail "LauncherService does not launch Terminal=true entries in alacritty"
    grep -q 'ipc call launcher toggle' "$niri_config" ||
        fail "Mod+D is not bound to the launcher IPC"
    if grep -qE 'spawn.*"fuzzel"' "$niri_config"; then
        fail "niri config still spawns fuzzel"
    fi

    pass "in-shell launcher deploys; Mod+D goes through IPC"
}

# The in-shell calendar popup deploys, shell.qml wires the popup and the
# bar date/time click, and the close-all-modals path includes it.
test_calendar_popup_deploys() {
    local home="$TMP_ROOT/calendar-home"
    local qml_dir="$home/.config/quickshell"
    mkdir -p "$home"

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_calendar
        write_quickshell_config
    ' _ "$INSTALLER" >/dev/null

    local f
    for f in calendar/CalendarPopup.qml calendar/calendarModel.js; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    grep -q 'import qs.calendar' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.calendar"
    grep -q 'CalendarPopup {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate CalendarPopup"
    grep -q 'openCalendar' "$qml_dir/shell.qml" ||
        fail "shell.qml has no calendar open wiring"
    grep -q 'onCloseRequested: root.closeCalendar()' "$qml_dir/shell.qml" ||
        fail "CalendarPopup is not wired to closeCalendar"
    if ! awk '/^    function closeModals\(\)/,/^    }/' "$qml_dir/shell.qml" |
        grep -q 'root.calendarOpen = false'; then
        fail "closeModals does not close the calendar popup"
    fi
    grep -q 'CalendarModel.monthCells' "$qml_dir/calendar/CalendarPopup.qml" ||
        fail "CalendarPopup does not use calendarModel.js"

    pass "in-shell calendar popup deploys and is wired to the bar clock"
}

# calendarModel.js grid/date math, asserted through a throwaway Quickshell
# instance (same pattern as polkitModel.js). Skipped without Wayland.
test_calendar_model() {
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        printf 'ok - calendar model assertions skipped (no Wayland session)\n'
        return 0
    fi

    local dir="$TMP_ROOT/calendar-model"
    local log
    mkdir -p "$dir"
    cp "$REPO_DIR/configs/quickshell/calendar/calendarModel.js" "$dir/"

    cat > "$dir/shell.qml" <<'EOF'
import QtQuick
import Quickshell
import "calendarModel.js" as CalendarModel
ShellRoot {
    Component.onCompleted: {
        let fails = 0;
        function expect(label, got, want) {
            if (got !== want) {
                console.log("CALENDARMODEL_FAIL " + label + " got [" + got + "] want [" + want + "]");
                fails++;
            }
        }
        function count(cells, key) {
            return cells.filter(c => c[key]).length;
        }

        // Month arithmetic across year boundaries.
        let next = CalendarModel.addMonths(2026, 11, 1);
        expect("dec->jan year", next.year, 2027);
        expect("dec->jan month", next.month, 0);
        let prev = CalendarModel.addMonths(2026, 0, -1);
        expect("jan->dec year", prev.year, 2025);
        expect("jan->dec month", prev.month, 11);
        let yearStep = CalendarModel.addMonths(2024, 1, 12);
        expect("12-month step year", yearStep.year, 2025);
        expect("12-month step month", yearStep.month, 1);

        // Leap year February has 29 in-month cells, non-leap has 28.
        let feb24 = CalendarModel.monthCells(2024, 1, 1, new Date(2024, 1, 29));
        expect("feb 2024 days", count(feb24, "inMonth"), 29);
        expect("feb 2024 today", count(feb24, "isToday"), 1);
        let feb25 = CalendarModel.monthCells(2025, 1, 1, null);
        expect("feb 2025 days", count(feb25, "inMonth"), 28);

        // Monday-first grid for December 2026: Dec 1 is Tuesday, so the
        // first cell is Monday Nov 30 and the grid is 5 weeks long.
        let decMon = CalendarModel.monthCells(2026, 11, 1, new Date(2026, 11, 30));
        expect("dec monday cells", decMon.length, 35);
        expect("dec monday first day", decMon[0].day, 30);
        expect("dec monday first month", decMon[0].month, 10);
        expect("dec monday first out", decMon[0].inMonth, false);
        let decMonToday = decMon.filter(c => c.isToday);
        expect("dec monday today count", decMonToday.length, 1);
        expect("dec monday today day", decMonToday[0].day, 30);
        expect("dec monday today month", decMonToday[0].month, 11);

        // Sunday-first grid for the same month shifts the leading days.
        let decSun = CalendarModel.monthCells(2026, 11, 0, null);
        expect("dec sunday first day", decSun[0].day, 29);
        expect("dec sunday first month", decSun[0].month, 10);
        expect("dec sunday cells", decSun.length, 35);

        // A month starting on the first weekday begins in-month.
        let jun = CalendarModel.monthCells(2026, 5, 1, null);
        expect("jun monday first day", jun[0].day, 1);
        expect("jun monday first in", jun[0].inMonth, true);

        expect("same day", CalendarModel.isSameDay(
            new Date(2026, 11, 30, 1), new Date(2026, 11, 30, 23)), true);
        expect("different day", CalendarModel.isSameDay(
            new Date(2026, 11, 30), new Date(2026, 11, 31)), false);
        expect("null day", CalendarModel.isSameDay(null, new Date()), false);

        if (fails > 0) {
            console.log("CALENDARMODEL_ASSERTIONS_FAILED " + fails);
        } else {
            console.log("CALENDARMODEL_OK");
        }
        Qt.quit();
    }
}
EOF

    log="$(timeout 15 qs -p "$dir" 2>&1 || true)"
    if grep -q "CALENDARMODEL_OK" <<<"$log" && ! grep -q "CALENDARMODEL_FAIL" <<<"$log"; then
        pass "calendarModel.js grid/date contract holds (24 assertions)"
    else
        grep "CALENDARMODEL_" <<<"$log" || true
        fail "calendarModel.js assertions failed"
    fi
}

# Icon glyphs live in one singleton as String.fromCodePoint(0x...) values;
# no QML file under configs/quickshell may contain raw private-use-area glyph
# characters (they render as tofu in editors without a Nerd Font and are
# hard to review in diffs).
test_glyph_constants() {
    local home="$TMP_ROOT/glyphs-home"
    local qml_dir="$home/.config/quickshell"
    mkdir -p "$home"

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_glyphs
        write_quickshell_config
    ' _ "$INSTALLER" >/dev/null

    [[ -f "$qml_dir/Glyphs.qml" ]] ||
        fail "missing $qml_dir/Glyphs.qml"
    head -n 1 "$qml_dir/Glyphs.qml" | grep -qx 'pragma Singleton' ||
        fail "Glyphs.qml does not start with pragma Singleton on line 1"
    grep -q 'String.fromCodePoint(0x' "$qml_dir/Glyphs.qml" ||
        fail "Glyphs.qml does not define codepoint constants"
    grep -qE '^import qs([[:space:]]|$)' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import the qs root module for Glyphs"
    grep -q 'Glyphs\.volumeHigh' "$qml_dir/shell.qml" ||
        fail "shell.qml does not use Glyphs for the volume icon"
    grep -q 'Glyphs\.bellOff' "$qml_dir/shell.qml" ||
        fail "shell.qml does not use Glyphs for the DND bell icon"

    local raw
    raw="$(python3 - "$REPO_DIR/configs/quickshell" <<'PY'
import pathlib
import sys

bad = []
for path in sorted(pathlib.Path(sys.argv[1]).rglob("*.qml")):
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if any(0xE000 <= ord(c) <= 0xF8FF or 0xF0000 <= ord(c) <= 0xFFFFD for c in line):
            bad.append(f"{path}:{lineno}")
print("\n".join(bad))
PY
)"
    [[ -z "$raw" ]] || fail "raw Nerd Font glyph literals remain: $raw"

    pass "icon glyphs centralize in Glyphs.qml; no raw PUA glyphs in QML"
}
# formatting, web routing, rejection of invalid expressions, and a
# non-empty app list for an empty query. Skipped without a Wayland session.
test_launcher_router() {
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        printf 'ok - launcher router assertions skipped (no Wayland session)\n'
        return 0
    fi

    local dir="$TMP_ROOT/launcher-router"
    local log
    # qs.launcher resolves from the launcher/ subdirectory of the config
    # root, like the deployed layout.
    mkdir -p "$dir/launcher"
    cp "$REPO_DIR/configs/quickshell/launcher/LauncherService.qml" "$dir/launcher/"

    cat > "$dir/shell.qml" <<'EOF'
import QtQuick
import Quickshell
import qs.launcher
ShellRoot {
    id: test
    property int fails: 0
    property int waits: 0

    function expect(label, got, want) {
        if (got !== want) {
            console.log("LAUNCHERTEST_FAIL " + label + " got [" + got + "] want [" + want + "]");
            test.fails++;
        }
    }
    function check(label, cond) {
        if (!cond) { console.log("LAUNCHERTEST_FAIL " + label); test.fails++; }
    }

    // Phase 1: deterministic router behaviour, assert immediately.
    Component.onCompleted: {
        LauncherService.query = "=2+2";
        check("calc row", LauncherService.filtered.length === 1
            && LauncherService.filtered[0].kind === "calc");
        expect("calc result", LauncherService.filtered[0].text, "4");

        LauncherService.query = "=0.1+0.2";
        expect("calc precision", LauncherService.filtered[0].text, "0.3");

        LauncherService.query = "=alert(1)";
        check("calc rejects identifiers", LauncherService.filtered.length === 0);

        LauncherService.query = "?hello world";
        check("web row", LauncherService.filtered.length === 1
            && LauncherService.filtered[0].kind === "web"
            && LauncherService.filtered[0].text === "hello world");

        LauncherService.query = "zzzz-definitely-not-an-app";
        check("no matches for garbage", LauncherService.filtered.length === 0);

        const termCmd = LauncherService._terminalCommand({
            command: ["htop"], workingDirectory: ""
        });
        check("terminal wrapper", termCmd.length === 3
            && termCmd[0] === "alacritty"
            && termCmd[1] === "-e"
            && termCmd[2] === "htop");
        const termCwd = LauncherService._terminalCommand({
            command: ["btop"], workingDirectory: "/tmp"
        });
        check("terminal wrapper cwd", termCwd.length === 5
            && termCwd[0] === "alacritty"
            && termCwd[1] === "--working-directory"
            && termCwd[2] === "/tmp"
            && termCwd[3] === "-e"
            && termCwd[4] === "btop");

        // Phase 2: apps enumerate asynchronously so poll briefly
        // before asserting.
        appWait.running = true;
    }

    Timer {
        id: appWait
        interval: 500
        repeat: true
        onTriggered: {
            LauncherService.query = "";
            if (LauncherService.filtered.length > 0 || test.waits > 20) {
                appWait.running = false;
                test.check("apps present", LauncherService.filtered.length > 0
                    && LauncherService.filtered[0].kind === "app");
                if (test.fails > 0) {
                    console.log("LAUNCHERTEST_ASSERTIONS_FAILED " + test.fails);
                } else {
                    console.log("LAUNCHERTEST_OK");
                }
                Qt.quit();
            }
            test.waits++;
        }
    }
}
EOF

    log="$(timeout 15 qs -p "$dir" 2>&1 || true)"
    if grep -q "LAUNCHERTEST_OK" <<<"$log" && ! grep -q "LAUNCHERTEST_FAIL" <<<"$log"; then
        pass "LauncherService router contract holds (8 assertions)"
    else
        grep "LAUNCHERTEST_" <<<"$log" || true
        # Show the tail on failure: an empty log means the instance never
        # reached its assertions (load failure, timeout).
        printf '%s\n' "$log" | tail -6 >&2
        fail "LauncherService router assertions failed"
    fi
}

# The clipboard and wallpaper modules deploy, their popups and IPC are
# wired, the binds go through IPC, and fuzzel is fully removed: no package,
# no config, no spawns, a legacy-config removal with backup.
test_clipboard_wallpaper_fuzzel_removed() {
    local home="$TMP_ROOT/stage2-home"
    local qml_dir="$home/.config/quickshell"
    local niri_config="$home/.config/niri/config.kdl"
    local legacy="$home/.config/fuzzel/fuzzel.ini"
    mkdir -p "$home/.config/fuzzel"
    printf 'width=500\n' > "$legacy"

    if grep -qE '^[[:space:]]+fuzzel$' "$INSTALLER"; then
        fail "install.sh still installs the fuzzel package"
    fi
    if grep -qE 'deploy_user_file.*FUZZEL|@@CONFIG:fuzzel/fuzzel.ini@@' "$INSTALLER"; then
        fail "install.sh still deploys fuzzel.ini"
    fi
    if ! HOME="$home" bash -c 'source "$1" && declare -F remove_legacy_fuzzel_config >/dev/null' \
        _ "$INSTALLER" 2>/dev/null; then
        fail "install.sh no longer defines remove_legacy_fuzzel_config"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_quickshell_clipboard
        write_quickshell_wallpaper
        write_quickshell_config
        write_niri_config
        remove_legacy_fuzzel_config
    ' _ "$INSTALLER" >/dev/null 2>&1

    local f
    for f in clipboard/ClipboardService.qml clipboard/ClipboardPopup.qml wallpaper/WallpaperService.qml wallpaper/WallpaperPopup.qml; do
        [[ -f "$qml_dir/$f" ]] ||
            fail "missing $qml_dir/$f"
    done
    head -n 1 "$qml_dir/clipboard/ClipboardService.qml" | grep -qx 'pragma Singleton' ||
        fail "ClipboardService.qml does not start with pragma Singleton on line 1"
    grep -q 'import qs.clipboard' "$qml_dir/shell.qml" ||
        fail "shell.qml does not import qs.clipboard"
    grep -q 'ClipboardPopup {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate ClipboardPopup"
    grep -q 'WallpaperPopup {' "$qml_dir/shell.qml" ||
        fail "shell.qml does not instantiate WallpaperPopup"
    grep -q 'target: "clipboard"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the clipboard IPC handler"
    grep -q 'target: "wallpaper"' "$qml_dir/shell.qml" ||
        fail "shell.qml does not register the wallpaper IPC handler"
    grep -q 'ipc call clipboard toggle' "$niri_config" ||
        fail "Mod+V is not bound to the clipboard IPC"
    grep -q 'ipc call wallpaper toggle' "$niri_config" ||
        fail "Mod+P is not bound to the wallpaper IPC"
    if grep -qE 'spawn.*fuzzel|fuzzelProc' "$niri_config" "$qml_dir/shell.qml"; then
        fail "fuzzel is still spawned somewhere"
    fi
    [[ ! -f "$legacy" ]] ||
        fail "legacy fuzzel.ini was not removed"
    [[ -f "$legacy.monarch.bak" ]] ||
        fail "legacy fuzzel.ini was removed without a backup"

    pass "clipboard + wallpaper pickers deploy; fuzzel fully replaced"
}

# No display manager: install.sh does not install or embed greetd/regreet,
# enables getty@tty1, removes old greetd configs, and deploys
# /etc/pam.d/login with the pam_gnome_keyring hooks.
test_tty_login_no_greetd() {
    if grep -qE '^[[:space:]]+(greetd|greetd-regreet|greetd-tuigreet|accountsservice)[[:space:]]*$' "$INSTALLER"; then
        fail "install.sh still installs greetd packages"
    fi
    if grep -qE 'deploy_system_file.*(GREETD|REGREET)|@@CONFIG:greetd/' "$INSTALLER"; then
        fail "install.sh still deploys greetd configs"
    fi
    [[ ! -e "$REPO_DIR/configs/greetd" ]] ||
        fail "configs/greetd still exists"
    grep -q 'remove_legacy_greetd_configs' "$INSTALLER" ||
        fail "install.sh no longer removes legacy greetd configs"
    grep -q 'systemctl disable greetd.service' "$INSTALLER" ||
        fail "install.sh no longer disables greetd.service"
    grep -q 'systemctl enable getty@tty1.service' "$INSTALLER" ||
        fail "install.sh no longer enables getty@tty1"
    grep -q 'pam_gnome_keyring.so auto_start' "$INSTALLER" ||
        fail "install.sh does not embed the pam_gnome_keyring session line"
    grep -qE '^auth[[:space:]]+optional[[:space:]]+pam_gnome_keyring\.so$' "$REPO_DIR/configs/pam.d/login" ||
        fail "configs/pam.d/login is missing the pam_gnome_keyring auth line"
    grep -qE '^session[[:space:]]+optional[[:space:]]+pam_gnome_keyring\.so auto_start$' "$REPO_DIR/configs/pam.d/login" ||
        fail "configs/pam.d/login is missing the pam_gnome_keyring session line"

    pass "TTY login configured; greetd configs removed; keyring PAM wired"
}

# xdg-open / GIO defaults for niri (not a recognized DE): perl-file-mimeinfo
# supplies the generic MIME lookup, and /etc/xdg/mimeapps.list sets Firefox
# as the web/PDF handler, Nautilus for directories and imv for images.
test_xdg_open_defaults() {
    grep -qE '^[[:space:]]+perl-file-mimeinfo[[:space:]]*$' "$INSTALLER" ||
        fail "install.sh does not install perl-file-mimeinfo"
    grep -q 'MIMEAPPS_CONFIG="/etc/xdg/mimeapps.list"' "$INSTALLER" ||
        fail "install.sh does not target /etc/xdg/mimeapps.list"
    grep -q 'write_xdg_mimeapps' "$INSTALLER" ||
        fail "install.sh no longer deploys the xdg mimeapps defaults"
    if grep -q '@@CONFIG:xdg/mimeapps.list@@' "$INSTALLER"; then
        fail "install.sh did not embed configs/xdg/mimeapps.list"
    fi
    [[ -f "$REPO_DIR/configs/xdg/mimeapps.list" ]] ||
        fail "configs/xdg/mimeapps.list is missing"
    grep -qE '^x-scheme-handler/http=firefox\.desktop$' "$REPO_DIR/configs/xdg/mimeapps.list" ||
        fail "configs/xdg/mimeapps.list does not make Firefox the http handler"
    grep -qE '^x-scheme-handler/https=firefox\.desktop$' "$REPO_DIR/configs/xdg/mimeapps.list" ||
        fail "configs/xdg/mimeapps.list does not make Firefox the https handler"
    grep -qE '^inode/directory=org\.gnome\.Nautilus\.desktop$' "$REPO_DIR/configs/xdg/mimeapps.list" ||
        fail "configs/xdg/mimeapps.list does not make Nautilus the directory handler"
    grep -qE '^image/png=imv\.desktop$' "$REPO_DIR/configs/xdg/mimeapps.list" ||
        fail "configs/xdg/mimeapps.list does not make imv the PNG handler"

    pass "xdg-open MIME backend and default applications deployed"
}

# nwg-displays integration: package, Mod+Shift+D bind, include "monitor.kdl"
# and image clipboard watcher are present; write_monitor_config creates an
# empty user-owned file and preserves an existing one; user-file deploy
# helpers must not use sudo.
test_nwg_displays_monitor_config() {
    local home="$TMP_ROOT/nwg-home"
    local niri_config="$home/.config/niri/config.kdl"
    local monitor="$home/.config/niri/monitor.kdl"
    mkdir -p "$home"

    grep -qE '^[[:space:]]+nwg-displays[[:space:]]*$' "$INSTALLER" ||
        fail "install.sh does not install nwg-displays"
    if awk '/^deploy_user_file\(\)/,/^}/' "$INSTALLER" | grep -q 'sudo install'; then
        fail "deploy_user_file uses sudo install (would create root-owned user files)"
    fi
    if awk '/^deploy_user_block\(\)/,/^}/' "$INSTALLER" | grep -q 'sudo install'; then
        fail "deploy_user_block uses sudo install (would create root-owned user files)"
    fi
    if awk '/^write_monitor_config\(\)/,/^}/' "$INSTALLER" | grep -q 'sudo install'; then
        fail "write_monitor_config uses sudo install (would create a root-owned monitor.kdl)"
    fi

    HOME="$home" bash -c '
        source "$1"
        write_niri_config
        write_monitor_config
    ' _ "$INSTALLER" >/dev/null
    grep -q 'include "monitor.kdl"' "$niri_config" ||
        fail "niri config does not include monitor.kdl"
    grep -q 'spawn "nwg-displays"' "$niri_config" ||
        fail "niri config does not bind nwg-displays"
    grep -q 'wl-paste --watch --type image | cliphist store' "$niri_config" ||
        fail "niri config does not watch image clipboard entries"
    [[ -f "$monitor" ]] ||
        fail "write_monitor_config did not create monitor.kdl"
    [[ ! -s "$monitor" ]] ||
        fail "write_monitor_config did not create an empty monitor.kdl"
    if [[ "$(id -u)" -ne 0 && "$(stat -c %U "$monitor")" != "$(id -un)" ]]; then
        fail "write_monitor_config created monitor.kdl owned by $(stat -c %U "$monitor")"
    fi

    printf 'output "DP-1" {}\n' > "$monitor"
    HOME="$home" bash -c 'source "$1"; write_monitor_config' _ "$INSTALLER" >/dev/null
    grep -q 'DP-1' "$monitor" ||
        fail "write_monitor_config overwrote an existing monitor.kdl"

    if command -v niri >/dev/null 2>&1; then
        niri validate -c "$REPO_DIR/configs/niri/config.kdl" >/dev/null 2>&1 ||
            fail "canonical niri config (with monitor.kdl include) does not validate"
    fi

    pass "nwg-displays monitor integration deploys; user files stay user-owned"
}

# Media controls are intentionally not a Monarch feature: playerctl is not
# installed (it was removed as unused) and no MPRIS/media-key integration.
test_no_unused_media_controls() {
    if grep -qE '^[[:space:]]+playerctl[[:space:]]*$' "$INSTALLER"; then
        fail "install.sh still installs playerctl"
    fi
    if grep -qE 'playerctl|Quickshell.Services.Mpris' "$REPO_DIR/configs/quickshell/shell.qml" \
        "$REPO_DIR/configs/niri/config.kdl"; then
        fail "configs still reference media controls/playerctl"
    fi

    pass "unused playerctl/media controls removed"
}

test_shared_tooltip
test_udiskie_smart_tray
test_autostart_bash_profile
test_extras_survive_no_flag_run
test_plain_install_has_no_extras_bindings
test_lock_is_manual_only
test_lock_module_deploys
test_idle_sleep_module_deploys
test_swaylock_fully_removed
test_notifications_module_deploys
test_wallpaper_picker
test_xdg_user_dirs_and_default_wallpaper
test_wallpaper_service_runtime
test_polkit_module_deploys
test_polkit_model
test_volume_ipc_replaces_script
test_network_module_deploys
test_bluetooth_module_deploys
test_brightness_module_deploys
test_audio_module_deploys
test_power_profile_indicator
test_calendar_popup_deploys
test_calendar_model
test_glyph_constants
test_launcher_module_deploys
test_launcher_router
test_clipboard_wallpaper_fuzzel_removed
test_tty_login_no_greetd
test_xdg_open_defaults
test_no_unused_media_controls
test_nwg_displays_monitor_config
