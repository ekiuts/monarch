#!/usr/bin/env bash
# @@GENERATED_NOTICE@@
# Monarch - deploy Wayland -> Niri -> Quickshell on a fresh Arch Linux base.
#
# What it does (in order):
#   1. Checks that it is running on Arch Linux as a regular user.
#   2. Installs the package set with pacman (Niri, Quickshell, portals, audio,
#      the polkit daemon, a terminal, fonts; the polkit agent, launcher and
#      other desktop widgets live in the Quickshell config).
#   3. Writes default user configs for Niri and Quickshell and a systemd user
#      service for Quickshell. Existing files are backed up to
#      "<file>.monarch.bak" and never silently overwritten.
#      The session environment is owned by Niri's environment {} block in
#      configs/niri/config.kdl and imported into systemd/D-Bus at startup.
#      The desktop colour scheme is set to dark as well (GSettings for the
#      XDG portal, settings.ini for GTK3, qt6ct for Qt 6) so apps that
#      follow the system theme agree with the dark glass bar.
#   4. Enables NetworkManager, the audio user units and the system services;
#      Quickshell is started by Niri at session startup.
#   5. Configures TTY login: enables getty@tty1, wires pam_gnome_keyring
#      into /etc/pam.d/login so the login keyring unlocks with the login
#      password, and removes any old greetd configuration. Log in on the
#      text console and run niri-session to start the desktop. With
#      --autostart, a managed block in ~/.bash_profile starts niri-session
#      automatically on tty1 after login.
#   6. When AUR packages are selected, builds paru and installs them.
#   7. Optionally (--gaming) enables [multilib] and installs Steam, Lutris,
#      Vice, kernel headers, and matching 32-bit Vulkan drivers.
#
# Usage:
#   ./install.sh [--dry-run] [--extras] [--gaming] [--autostart] [--skip-upgrade] [--help]
#
# The script is idempotent: running it again only changes what differs.
#
# Tested against: Niri 26.04, Quickshell 0.3.2 (both in the official
# "extra" repository at the time of writing).

set -Eeuo pipefail
IFS=$'\n\t'

readonly SCRIPT_NAME="Monarch"
readonly SCRIPT_VERSION="1.0.0"

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------
DRY_RUN=0
SKIP_UPGRADE=0
INSTALL_GAMING=0
INSTALL_EXTRAS=0
INSTALL_AUTOSTART=0

# ---------------------------------------------------------------------------
# Target files
# ---------------------------------------------------------------------------
readonly NIRI_CONFIG="$HOME/.config/niri/config.kdl"
readonly NIRI_MONITOR_CONFIG="$HOME/.config/niri/monitor.kdl"
readonly QUICKSHELL_CONFIG="$HOME/.config/quickshell/shell.qml"
readonly QUICKSHELL_THEME="$HOME/.config/quickshell/Theme.qml"
readonly QUICKSHELL_GLYPHS="$HOME/.config/quickshell/Glyphs.qml"
readonly QUICKSHELL_LOCK_DIR="$HOME/.config/quickshell/lock"
readonly QUICKSHELL_SYSTEM_DIR="$HOME/.config/quickshell/system"
readonly QUICKSHELL_NOTIFICATIONS_DIR="$HOME/.config/quickshell/notifications"
readonly QUICKSHELL_POLKIT_DIR="$HOME/.config/quickshell/polkit"
readonly QUICKSHELL_NETWORK_DIR="$HOME/.config/quickshell/network"
readonly QUICKSHELL_BLUETOOTH_DIR="$HOME/.config/quickshell/bluetooth"
readonly QUICKSHELL_BRIGHTNESS_DIR="$HOME/.config/quickshell/brightness"
readonly QUICKSHELL_AUDIO_DIR="$HOME/.config/quickshell/audio"
readonly QUICKSHELL_LAUNCHER_DIR="$HOME/.config/quickshell/launcher"
readonly QUICKSHELL_CLIPBOARD_DIR="$HOME/.config/quickshell/clipboard"
readonly QUICKSHELL_WALLPAPER_DIR="$HOME/.config/quickshell/wallpaper"
readonly QUICKSHELL_CALENDAR_DIR="$HOME/.config/quickshell/calendar"
readonly QSLOCK_PAM="/etc/pam.d/qslock"
readonly LOGIN_PAM="/etc/pam.d/login"
readonly MIMEAPPS_CONFIG="/etc/xdg/mimeapps.list"
readonly QUICKSHELL_SERVICE="$HOME/.config/systemd/user/quickshell.service"
readonly GTK3_SETTINGS="$HOME/.config/gtk-3.0/settings.ini"
readonly QT6CT_CONFIG="$HOME/.config/qt6ct/qt6ct.conf"
readonly GITCONFIG="$HOME/.gitconfig"
readonly BASHRC_CONFIG="$HOME/.bashrc"
readonly BASHPROFILE_CONFIG="$HOME/.bash_profile"
readonly DEFAULT_WALLPAPER="$HOME/Pictures/wallpapers/wallpaper.jpg"
readonly ZRAM_CONFIG="/etc/systemd/zram-generator.conf"
readonly LOGIND_CONFIG="/etc/systemd/logind.conf.d/monarch.conf"
readonly BLUETOOTH_CONFIG="/etc/bluetooth/main.conf"
readonly PACMAN_CONF="/etc/pacman.conf"
readonly GETTY_NUMLOCK_DROPIN="/etc/systemd/system/getty@.service.d/numlock.conf"
readonly I2C_MODULES_LOAD="/etc/modules-load.d/monarch-i2c.conf"
readonly I2C_UDEV_RULE="/etc/udev/rules.d/70-monarch-i2c-uaccess.rules"

# Packages installed from the official repositories.
# quickshell is packaged in Arch's "extra" repository (since 0.2.x).
readonly PACMAN_PACKAGES=(
    # Tooling needed on a fresh base install
    base-devel
    git
    sudo
    networkmanager
    ufw
    zram-generator
    jq
    man-pages
    nwg-displays
    openssh
    python
    rsync
    pacman-contrib

    # Power management: battery/AC reporting and power profiles
    upower
    power-profiles-daemon

    # Removable media: D-Bus daemon + udisksctl CLI, plus udiskie automounter
    # and filesystem helpers for common removable media formats
    udisks2
    udiskie
    dosfstools
    exfatprogs
    ntfs-3g

    # XDG desktop helpers (xdg-open for udiskie and user applications).
    # perl-file-mimeinfo provides the generic MIME lookup xdg-open uses
    # under niri (not a recognized desktop environment).
    # xdg-user-dirs creates the standard user directories (~/Pictures,
    # ~/Documents, ...) that screenshots and the wallpaper picker rely on.
    xdg-utils
    perl-file-mimeinfo
    xdg-user-dirs

    # Wayland compositor + X11 compatibility
    niri
    xwayland-satellite

    # XDG desktop portals (screencasting, file pickers, dialogs)
    xdg-desktop-portal
    xdg-desktop-portal-gnome
    xdg-desktop-portal-gtk

    # Polkit daemon (answers privilege requests; the authentication agent
    # itself is in-shell — quickshell/polkit/) + secret storage + keyring GUI
    polkit
    gnome-keyring
    seahorse

    # Bluetooth: the daemon stack — status, discovery, pairing and
    # connect/disconnect are in-shell (quickshell/bluetooth/, native
    # Quickshell.Bluetooth); bluetoothctl remains the CLI fallback.
    bluez
    bluez-utils

    # Audio (PipeWire stack) + GUI mixer
    pipewire
    pipewire-pulse
    pipewire-alsa
    wireplumber
    sof-firmware
    rtkit
    pavucontrol

    # Qt 6 theming for the non-Qt desktop: qt6ct applies a dark Fusion
    # palette (config written below; QT_QPA_PLATFORMTHEME=qt6ct in niri).
    qt6ct

    # Desktop shell
    quickshell
    # PyGObject for the in-shell idle service's D-Bus inhibit bridge
    # (quickshell/system/inhibit-bridge.py owns the org.freedesktop.ScreenSaver
    # names so apps like Firefox playing windowed video can suppress the idle
    # lock). Degrades gracefully when missing: Wayland idle-inhibit still
    # works and the bridge stops retrying.
    python-gobject

    # Small apps used by the default Niri key bindings, plus wl-clipboard
    # (clipboard integration for Yazi and other Wayland CLI tools, and the
    # wl-copy half of the in-shell clipboard picker). The launcher,
    # clipboard and wallpaper pickers are in-shell.
    firefox
    alacritty
    brightnessctl
    wl-clipboard

    # DDC/CI monitor brightness (desktops): ddcutil drives monitor
    # brightness over the display cable from the in-shell BrightnessService;
    # the i2c-dev module + udev uaccess rule below provide /dev/i2c access.
    # brightnessctl above stays for the laptop-backlight path.
    ddcutil

    # Clipboard history
    cliphist

    # Wallpaper
    awww

    # Notifications are handled in-shell (quickshell/notifications/). libnotify
    # stays for notify-send, which WallpaperService (and anything else
    # scripted) uses to send notifications to the shell's daemon. Network
    # status and Wi-Fi control are in-shell too (quickshell/network/);
    # nm-connection-editor stays as the advanced profile editor launched
    # from the network picker's footer. Tray applets: pasystray is
    # intentionally not included (it only provides a legacy XEmbed tray icon,
    # which Quickshell does not host); libappindicator provides the
    # StatusNotifierItem bridge used by udiskie.
    libnotify
    nm-connection-editor
    libappindicator

    # Default editor (EDITOR/VISUAL=micro) and ls alternative
    micro
    eza

    # CLI quality-of-life
    bash-completion
    bat
    btop
    fd
    fzf
    git-delta
    imv
    htop
    man-db
    ripgrep
    unzip
    wget
    zip

    # Graphics diagnostics (glxinfo); the Vulkan driver is picked per GPU in
    # detect_vulkan_package() below.
    mesa-utils

    # Fonts and icon theme (Quickshell, GTK, and tray/menu icons)
    ttf-dejavu
    ttf-jetbrains-mono-nerd
    adwaita-icon-theme
    noto-fonts-emoji
)

# AUR packages installed by default. None: Firefox is in the official repo.
readonly AUR_PACKAGES=()

# Personal extras (installed when --extras is passed). Their Niri bindings are
# inserted into the deployed config only when --extras is selected.
readonly EXTRAS_PACMAN_PACKAGES=(
    zed
    obsidian
    yazi
)

readonly EXTRAS_AUR_PACKAGES=(
    brave-bin
    ziggity
)

# Optional gaming packages (installed when --gaming is passed).
# steam requires the multilib repository, which enable_multilib() adds.
readonly GAMING_PACKAGES=(
    steam
    lutris
    vice
    linux-headers
)

# Gaming AUR packages (installed together with --gaming).
readonly GAMING_AUR_PACKAGES=(
    xpadneo-dkms
)

# Populated in main() from AUR_PACKAGES plus the --extras and --gaming AUR
# packages.
SELECTED_AUR_PACKAGES=()
MULTILIB_PENDING=0
MULTILIB_CHANGED=0

# Set by deploy_user_file / deploy_system_file:
#   LAST_BACKUP   path of the backup created for the last deployed file, if any
#   DEPLOY_RESULT one of: unchanged, created, replaced, would-write (dry run)
LAST_BACKUP=""
DEPLOY_RESULT=""
# Snapshot of the Niri config deployment, so that a validation failure only
# rolls back what this run actually changed.
NIRI_BACKUP=""
NIRI_RESULT=""

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------
if [[ -t 1 ]]; then
    C_RESET=$'\033[0m'
    C_BOLD=$'\033[1m'
    C_DIM=$'\033[2m'
    C_RED=$'\033[31m'
    C_GREEN=$'\033[32m'
    C_YELLOW=$'\033[33m'
    C_BLUE=$'\033[34m'
else
    C_RESET=""
    C_BOLD=""
    C_DIM=""
    C_RED=""
    C_GREEN=""
    C_YELLOW=""
    C_BLUE=""
fi

info()  { printf '%s==>%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
step()  { printf '\n%s==> %s%s\n' "$C_BOLD$C_BLUE" "$*" "$C_RESET"; }
ok()    { printf '%s  ok%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn()  { printf '%swarning:%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
error() { printf '%serror:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
die()   { error "$*"; exit 1; }

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
have() { command -v "$1" >/dev/null 2>&1; }

# Join arguments with spaces. Needed because the global IFS is newline/tab,
# which makes "${array[*]}" unusable for human-readable output.
join_words() {
    local IFS=' '
    printf '%s' "$*"
}

# Print a completion message only for real runs; dry runs must not claim
# that service changes were made.
done_msg() {
    if ((DRY_RUN)); then
        info "dry run: $*"
    else
        ok "$*"
    fi
}

on_error() {
    local status=$?
    error "${SCRIPT_NAME} failed (exit ${status}) at line ${BASH_LINENO[0]:-?}: ${BASH_COMMAND}"
    exit "$status"
}
trap on_error ERR

TMP_DIR="$(mktemp -d)"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

# Run a command, or print it when --dry-run is active.
run() {
    if ((DRY_RUN)); then
        local arg out=""
        for arg in "$@"; do
            out+="${out:+ }$(printf '%q' "$arg")"
        done
        printf '%s[dry-run]%s %s\n' "$C_DIM" "$C_RESET" "$out"
    else
        "$@"
    fi
}

# Are we allowed to touch systemd right now? (false in chroots/containers)
systemd_running() { [[ -d /run/systemd/system ]]; }

# Is a systemd *user* manager reachable? (false in chroots, bare consoles,
# containers, and non-systemd sessions)
user_systemd_running() { systemctl --user show-environment >/dev/null 2>&1; }

# Byte-exact text comparison using only bash builtins (cmp is not part of the
# minimal "base" package set). The trailing "x" keeps trailing newlines
# significant, which "$(cat file)" alone would strip.
files_equal() {
    local a b
    a="$(cat "$1"; printf x)"
    b="$(cat "$2"; printf x)"
    [[ "$a" == "$b" ]]
}

usage() {
    local prog
    prog="$(basename "$0")"
    cat <<EOF
${SCRIPT_NAME} ${SCRIPT_VERSION} - deploy Wayland + niri + Quickshell on a fresh Arch Linux base

Usage:
  ${prog} [options]

Options:
  -n, --dry-run       Show what would be done; make no changes
      --extras         Also install the personal extras ($(join_words "${EXTRAS_PACMAN_PACKAGES[@]}"),
                        plus $(join_words "${EXTRAS_AUR_PACKAGES[@]}") from the AUR) and add their
                        Niri key bindings (Mod+Y, Mod+Z, Mod+G, Mod+N, Mod+B)
      --gaming         Also install Steam, Lutris, Vice, and kernel headers; enables
                        the multilib repository and matching 32-bit Vulkan drivers
                        (also installs $(join_words "${GAMING_AUR_PACKAGES[@]}") from the AUR)
      --autostart      Add a managed ~/.bash_profile block that starts niri-session
                        automatically after a tty1 login (opt-in)
      --skip-upgrade   Skip the package database refresh and full system upgrade
                        (pacman -Sy archlinux-keyring + pacman -Su). If --gaming
                        newly enables [multilib], only the package database is refreshed.
  -h, --help           Show this help

What gets installed:
  Packages : $(join_words "${PACMAN_PACKAGES[@]}")
             plus vulkan-radeon or vulkan-intel when a matching GPU is detected,
             and intel-ucode or amd-ucode matching the CPU vendor
  Files    : $NIRI_CONFIG
             $QUICKSHELL_CONFIG
             $QUICKSHELL_THEME
             $QUICKSHELL_GLYPHS
             $QUICKSHELL_LOCK_DIR/ (in-shell lock screen: Lock.qml, LockService.qml, LockSurface.qml)
             $QUICKSHELL_SYSTEM_DIR/ (in-shell idle + suspend locking: IdleService.qml, SleepService.qml, inhibit-bridge.py)
             $QUICKSHELL_NOTIFICATIONS_DIR/ (in-shell notification daemon: NotificationService.qml, NotificationCard.qml, NotificationCenter.qml)
             $QUICKSHELL_POLKIT_DIR/ (in-shell polkit agent: PolkitService.qml, PolkitDialog.qml, polkitModel.js)
             $QUICKSHELL_NETWORK_DIR/ (in-shell network state + picker: NetworkService.qml, NetworkPopup.qml)
             $QUICKSHELL_BLUETOOTH_DIR/ (in-shell bluetooth picker: BluetoothPopup.qml)
             $QUICKSHELL_BRIGHTNESS_DIR/ (in-shell brightness: BrightnessService.qml, BrightnessPopup.qml)
             $QUICKSHELL_AUDIO_DIR/ (in-shell audio output picker: AudioService.qml, AudioPopup.qml)
             $QUICKSHELL_LAUNCHER_DIR/ (in-shell app launcher: LauncherService.qml, Launcher.qml)
             $QUICKSHELL_CLIPBOARD_DIR/ (in-shell clipboard history: ClipboardService.qml, ClipboardPopup.qml)
             $QUICKSHELL_WALLPAPER_DIR/ (in-shell wallpaper service + picker: WallpaperService.qml, WallpaperPopup.qml)
             $DEFAULT_WALLPAPER (bundled default wallpaper; written only when missing)
             $QUICKSHELL_CALENDAR_DIR/ (in-shell month calendar popup: CalendarPopup.qml, calendarModel.js)
             $QSLOCK_PAM (PAM conversation for the in-shell lock screen)
             $LOGIN_PAM (TTY login; unlocks the login keyring via pam_gnome_keyring)
             $MIMEAPPS_CONFIG (default apps for xdg-open: browser, files, images)
             $QUICKSHELL_SERVICE
             $QT6CT_CONFIG (Qt 6 dark theme for QT_QPA_PLATFORMTHEME=qt6ct)
             $BASHRC_CONFIG
             $GITCONFIG (managed delta pager block)
             $BASHPROFILE_CONFIG (only with --autostart: managed niri-session block)
             $GTK3_SETTINGS
             $ZRAM_CONFIG
             $LOGIND_CONFIG
             $BLUETOOTH_CONFIG
             $I2C_MODULES_LOAD (i2c-dev module for ddcutil)
             $I2C_UDEV_RULE (seat-user access to /dev/i2c-*)
             $GETTY_NUMLOCK_DROPIN
  Settings : org.gnome.desktop.interface color-scheme=prefer-dark (dark UI for
             apps that follow the system theme), Qt 6 dark theme via qt6ct
  Login    : TTY login on tty1 (getty); run niri-session after logging in
             (with --autostart, niri-session starts automatically on tty1)
  AUR       : paru (AUR helper) + selected AUR packages (none by default)
  With --extras: $(join_words "${EXTRAS_PACMAN_PACKAGES[@]}"), plus $(join_words "${EXTRAS_AUR_PACKAGES[@]}") from the AUR,
                   and Mod+Y / Mod+Z / Mod+G / Mod+N / Mod+B bindings
  With --gaming: $(join_words "${GAMING_PACKAGES[@]}"), [multilib] enabled in $PACMAN_CONF,
                   plus lib32-vulkan-radeon or lib32-vulkan-intel when detected

Run as your regular user (sudo is used for system changes). The script is
idempotent and backs up existing files to '<file>.monarch.bak' (or
'<file>.monarch.bak.<timestamp>' if that backup already exists) before replacing them.
EOF
}

parse_args() {
    while (($#)); do
        case "$1" in
            -h | --help)
                usage
                exit 0
                ;;
            -n | --dry-run)
                DRY_RUN=1
                ;;
            --extras)
                INSTALL_EXTRAS=1
                ;;
            --gaming)
                INSTALL_GAMING=1
                ;;
            --autostart)
                INSTALL_AUTOSTART=1
                ;;
            --skip-upgrade)
                SKIP_UPGRADE=1
                ;;
            --)
                shift
                break
                ;;
            *)
                die "unknown option: $1 (try --help)"
                ;;
        esac
        shift
    done
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------
preflight() {
    step "Preflight checks"

    if [[ "${EUID}" -eq 0 ]]; then
        die "run ${SCRIPT_NAME} as your regular user, not as root (sudo is used only for system changes)."
    fi

    [[ -r /etc/os-release ]] || die "cannot read /etc/os-release; this installer targets Arch Linux."

    # shellcheck disable=SC1091
    . /etc/os-release
    if [[ "${ID:-}" != "arch" ]]; then
        die "unsupported distribution '${ID:-unknown}'; ${SCRIPT_NAME} targets Arch Linux (ID=arch)."
    fi
    info "Arch Linux detected"

    local cmd
    for cmd in pacman systemctl install mktemp; do
        have "$cmd" || die "required command not found: $cmd"
    done

    if ((BASH_VERSINFO[0] < 4)); then
        die "bash 4 or newer is required"
    fi

    info "running as ${USER:-$(id -un)} (home: ${HOME})"
}

# sudo is not part of the "base" package group on a fresh Arch install, so
# install it as root if it is missing.
ensure_sudo() {
    if have sudo; then
        return 0
    fi

    info "sudo is not installed; installing it as root (you may be asked for the root password)"
    if ((DRY_RUN)); then
        printf '%s[dry-run]%s su -c "pacman -Sy --noconfirm --needed sudo"\n' "$C_DIM" "$C_RESET"
        return 0
    fi

    su -c 'pacman -Sy --noconfirm --needed sudo' ||
        die "could not install sudo; install it manually and re-run ${SCRIPT_NAME}."
}

warm_sudo() {
    info "requesting sudo credentials"
    if ! sudo -v; then
        error "sudo authentication failed for ${USER:-$(id -un)}."
        cat >&2 <<EOF
Make sure your user is in the 'wheel' group and that sudoers allows it, e.g.:
  su -c 'pacman -S --needed --noconfirm sudo'
  su -c 'usermod -aG wheel ${USER:-$(id -un)}'
  su -c 'echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/10-wheel'
then log out and back in and re-run ${SCRIPT_NAME}.
EOF
        exit 1
    fi
}

# Verify every package name exists in the pacman repositories before installing.
check_packages() {
    local pkg
    local missing=()
    for pkg in "$@"; do
        if ! pacman -Si "$pkg" >/dev/null 2>&1; then
            missing+=("$pkg")
        fi
    done
    if ((${#missing[@]})); then
        if ((DRY_RUN)); then
            warn "package(s) not found in the current pacman database (dry run did not refresh it): $(join_words "${missing[@]}")"
        else
            die "package(s) not found in the configured pacman repositories: $(join_words "${missing[@]}")"
        fi
    fi
}

# Does /etc/pacman.conf have an active [multilib] section with an Include line?
multilib_enabled() {
    awk '
        /^[[:space:]]*\[multilib\][[:space:]]*$/ { in_ml = 1; next }
        /^[[:space:]]*\[/ { in_ml = 0 }
        in_ml && /^[[:space:]]*Include[[:space:]]*=/ { found = 1 }
        END { exit(found ? 0 : 1) }
    ' "$PACMAN_CONF"
}

# Enable Arch's [multilib] repository in /etc/pacman.conf (required by steam).
# Sets MULTILIB_CHANGED=1 after a real change and MULTILIB_PENDING=1 when a
# dry run would make the change.
enable_multilib() {
    MULTILIB_PENDING=0
    MULTILIB_CHANGED=0

    if [[ ! -r "$PACMAN_CONF" ]]; then
        die "cannot read $PACMAN_CONF"
    fi

    if multilib_enabled; then
        info "[multilib] is already enabled in $PACMAN_CONF"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s enable [multilib] in %s (backup first)\n' "$C_DIM" "$C_RESET" "$PACMAN_CONF"
        MULTILIB_PENDING=1
        return 0
    fi

    local backup tmp
    backup="${PACMAN_CONF}.monarch.bak"
    if sudo test -e "$backup"; then
        backup="${backup}.$(date +%Y%m%d-%H%M%S)"
    fi
    sudo cp -p "$PACMAN_CONF" "$backup"
    warn "backed up existing $PACMAN_CONF -> $backup"

    tmp="$TMP_DIR/pacman.conf"
    awk '
        function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
        BEGIN { done = 0; skip_include = 0 }
        {
            t = trim($0)
            if (!done && t ~ /^#?[[:space:]]*\[multilib\]$/) {
                print "[multilib]"
                print "Include = /etc/pacman.d/mirrorlist"
                done = 1
                if (t ~ /^#/) skip_include = 1
                next
            }
            if (skip_include) {
                if (t ~ /^#[[:space:]]*Include[[:space:]]*=[[:space:]]*\/etc\/pacman\.d\/mirrorlist$/) {
                    skip_include = 0
                    next
                }
                skip_include = 0
            }
            print
        }
        END {
            if (!done) {
                print ""
                print "[multilib]"
                print "Include = /etc/pacman.d/mirrorlist"
            }
        }
    ' "$PACMAN_CONF" >"$tmp"

    sudo install -Dm644 "$tmp" "$PACMAN_CONF"
    rm -f "$tmp"

    if ! multilib_enabled; then
        die "failed to enable [multilib] in $PACMAN_CONF"
    fi

    MULTILIB_CHANGED=1
    ok "[multilib] enabled in $PACMAN_CONF"
}

# ---------------------------------------------------------------------------
# AUR helper (paru)
# ---------------------------------------------------------------------------
install_paru() {
    if ((${#SELECTED_AUR_PACKAGES[@]} == 0)); then
        info "no AUR packages selected; skipping AUR helper (paru)"
        return 0
    fi

    step "Installing AUR helper (paru)"

    warn "AUR packages are user-submitted: building paru and installing AUR packages runs their PKGBUILDs as ${USER:-$(id -un)}."
    if ((!DRY_RUN)) && [[ -t 0 ]]; then
        local answer=""
        read -r -p "Continue with AUR support? [y/N] " answer || die "AUR installation aborted by the user"
        case "$answer" in
            [yY] | [yY][eE][sS]) ;;
            *) die "AUR installation aborted by the user" ;;
        esac
    fi

    if have paru; then
        ok "paru is already installed"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s git clone --depth 1 https://aur.archlinux.org/paru.git && makepkg -si --noconfirm\n' "$C_DIM" "$C_RESET"
        return 0
    fi

    local paru_build_dir
    paru_build_dir="$TMP_DIR/paru-build"
    mkdir -p "$paru_build_dir"
    info "building paru in $paru_build_dir"
    git clone --depth 1 https://aur.archlinux.org/paru.git "$paru_build_dir/paru"
    (cd "$paru_build_dir/paru" && makepkg -si --noconfirm)
    rm -rf "$paru_build_dir"

    have paru || die "paru installation failed"
    ok "paru installed"
}

install_aur_packages() {
    if ((${#SELECTED_AUR_PACKAGES[@]} == 0)); then
        info "no AUR packages configured; skipping"
        return 0
    fi

    step "Installing AUR packages"

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s paru -S --needed --noconfirm %s\n' "$C_DIM" "$C_RESET" "$(join_words "${SELECTED_AUR_PACKAGES[@]}")"
        return 0
    fi

    have paru || die "paru is not installed; cannot install AUR packages"
    run paru -S --needed --noconfirm "${SELECTED_AUR_PACKAGES[@]}"
    ok "AUR packages installed"
}

# ---------------------------------------------------------------------------
# Package installation
# ---------------------------------------------------------------------------
# Pick the Vulkan driver that matches the GPU. Reads PCI vendor IDs from
# sysfs (0x1002 = AMD, 0x8086 = Intel); NVIDIA is intentionally not
# auto-installed because it requires choosing between nvidia-open and
# nvidia-open-dkms and extra kernel parameters.
detect_vulkan_package() {
    local vendor_file vendor
    for vendor_file in /sys/class/drm/card*/device/vendor; do
        [[ -r "$vendor_file" ]] || continue
        vendor="$(cat "$vendor_file")"
        case "$vendor" in
            0x1002)
                printf 'vulkan-radeon\n'
                return 0
                ;;
            0x8086)
                printf 'vulkan-intel\n'
                return 0
                ;;
        esac
    done
    # Print nothing when no matching GPU is found. Always return 0 so that the
    # call never triggers the ERR trap inside the command substitution.
    return 0
}

# Pick the CPU microcode package matching the running CPU vendor.
detect_microcode_package() {
    local vendor=""
    vendor="$(awk -F':[[:space:]]*' '/^vendor_id[[:space:]]*:/ { print $2; exit }' /proc/cpuinfo 2>/dev/null || true)"
    vendor="${vendor//[[:space:]]/}"
    case "$vendor" in
        GenuineIntel)
            printf 'intel-ucode\n'
            ;;
        AuthenticAMD)
            printf 'amd-ucode\n'
            ;;
    esac
    return 0
}

install_packages() {
    step "Installing packages"

    if ((INSTALL_GAMING)); then
        enable_multilib
    fi

    local extra_packages=()
    local vulkan_pkg=""
    vulkan_pkg="$(detect_vulkan_package)"
    if [[ -n "$vulkan_pkg" ]]; then
        extra_packages+=("$vulkan_pkg")
        info "detected GPU Vulkan driver: ${vulkan_pkg}"
        if ((INSTALL_GAMING)); then
            case "$vulkan_pkg" in
                vulkan-radeon)
                    extra_packages+=("lib32-vulkan-radeon")
                    info "detected 32-bit GPU Vulkan driver: lib32-vulkan-radeon"
                    ;;
                vulkan-intel)
                    extra_packages+=("lib32-vulkan-intel")
                    info "detected 32-bit GPU Vulkan driver: lib32-vulkan-intel"
                    ;;
            esac
        fi
    else
        info "no AMD/Intel GPU detected; skipping Vulkan driver (NVIDIA users need nvidia-open)"
        if ((INSTALL_GAMING)); then
            info "NVIDIA gaming also needs lib32-nvidia-utils in addition to nvidia-open"
        fi
    fi

    local microcode_pkg=""
    microcode_pkg="$(detect_microcode_package)"
    if [[ -n "$microcode_pkg" ]]; then
        extra_packages+=("$microcode_pkg")
        info "detected CPU microcode package: ${microcode_pkg}"
    else
        info "no Intel/AMD CPU detected; skipping CPU microcode package"
    fi

    local to_install=("${PACMAN_PACKAGES[@]}" "${extra_packages[@]}")
    if ((INSTALL_EXTRAS)); then
        to_install+=("${EXTRAS_PACMAN_PACKAGES[@]}")
    fi
    if ((INSTALL_GAMING)); then
        to_install+=("${GAMING_PACKAGES[@]}")
    fi

    if ((SKIP_UPGRADE)); then
        if ((MULTILIB_CHANGED || (DRY_RUN && MULTILIB_PENDING))); then
            warn "[multilib] was just enabled; refreshing the package database (without upgrading)"
            run sudo pacman -Sy --noconfirm
            info "skipping full system upgrade (--skip-upgrade)"
        else
            info "skipping package database refresh and full system upgrade (--skip-upgrade)"
        fi
    else
        # Refresh the keyring first so the upgrade below does not fail on a
        # stale keyring from the installation medium.
        run sudo pacman -Sy --noconfirm --needed archlinux-keyring
        run sudo pacman -Su --noconfirm
    fi

    local check_list=("${to_install[@]}")
    if ((DRY_RUN)) && ((MULTILIB_PENDING)); then
        local filtered=()
        local pkg
        for pkg in "${check_list[@]}"; do
            case "$pkg" in
                steam | lib32-*) continue ;;
            esac
            filtered+=("$pkg")
        done
        check_list=("${filtered[@]}")
        info "dry run: skipping pacman -Si checks for multilib packages (multilib is not enabled yet)"
    fi

    check_packages "${check_list[@]}"
    if ((DRY_RUN)); then
        ok "package name check complete (dry run did not refresh the pacman database)"
    fi

    run sudo pacman -S --noconfirm --needed "${to_install[@]}"
    if ((DRY_RUN)); then
        ok "dry run: packages not installed"
    else
        ok "packages installed"
    fi
}

# ---------------------------------------------------------------------------
# File deployment
# ---------------------------------------------------------------------------
# deploy_user_file <destination> [mode]
#
# Reads the desired content from stdin. If the destination already has that
# exact content nothing happens. Otherwise the existing file is backed up to
# "<destination>.monarch.bak" (or a timestamped variant) and replaced.
deploy_user_file() {
    local dest="$1"
    local mode="${2:-0644}"
    local tmp backup current_mode
    tmp="$TMP_DIR/deploy.$(date +%s%N)"

    LAST_BACKUP=""
    DEPLOY_RESULT=""
    cat >"$tmp"

    if [[ -f "$dest" ]] && files_equal "$tmp" "$dest"; then
        DEPLOY_RESULT="unchanged"
        current_mode="$(stat -L -c '%a' "$dest")"
        if [[ "$current_mode" != "${mode#0}" ]]; then
            if ((DRY_RUN)); then
                printf '%s[dry-run]%s chmod %s %s\n' "$C_DIM" "$C_RESET" "$mode" "$dest"
            else
                chmod "$mode" "$dest"
                ok "fixed mode: $dest ($mode)"
            fi
        else
            ok "unchanged: $dest"
        fi
        rm -f "$tmp"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s write %s\n' "$C_DIM" "$C_RESET" "$dest"
        DEPLOY_RESULT="would-write"
        rm -f "$tmp"
        return 0
    fi

    run mkdir -p "$(dirname "$dest")"

    if [[ -L "$dest" ]]; then
        warn "$dest is a symlink; it will be replaced by a regular file (its content is backed up)"
    fi

    if [[ -f "$dest" ]]; then
        backup="${dest}.monarch.bak"
        if [[ -e "$backup" ]]; then
            backup="${backup}.$(date +%Y%m%d-%H%M%S)"
        fi
        cp -p "$dest" "$backup"
        LAST_BACKUP="$backup"
        DEPLOY_RESULT="replaced"
        warn "backed up existing $dest -> $backup"
    else
        DEPLOY_RESULT="created"
    fi

    install -m "$mode" "$tmp" "$dest"
    rm -f "$tmp"
    ok "wrote: $dest"
}

# Same as deploy_user_file, but for root-owned files under /etc.
deploy_system_file() {
    local dest="$1"
    local mode="${2:-0644}"
    local tmp backup current_mode
    tmp="$TMP_DIR/system.$(date +%s%N)"

    LAST_BACKUP=""
    DEPLOY_RESULT=""
    cat >"$tmp"

    if [[ -f "$dest" ]] && files_equal "$tmp" "$dest"; then
        DEPLOY_RESULT="unchanged"
        if ((!DRY_RUN)); then
            current_mode="$(sudo stat -L -c '%a' "$dest")"
            if [[ "$current_mode" != "${mode#0}" ]]; then
                sudo chmod "$mode" "$dest"
                ok "fixed mode: $dest ($mode)"
            else
                ok "unchanged: $dest"
            fi
        else
            ok "unchanged: $dest"
        fi
        rm -f "$tmp"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s write %s\n' "$C_DIM" "$C_RESET" "$dest"
        DEPLOY_RESULT="would-write"
        rm -f "$tmp"
        return 0
    fi

    if [[ -L "$dest" ]]; then
        warn "$dest is a symlink; it will be replaced by a regular file (its content is backed up)"
    fi

    if [[ -f "$dest" ]]; then
        backup="${dest}.monarch.bak"
        if sudo test -e "$backup"; then
            backup="${backup}.$(date +%Y%m%d-%H%M%S)"
        fi
        sudo cp -p "$dest" "$backup"
        LAST_BACKUP="$backup"
        DEPLOY_RESULT="replaced"
        warn "backed up existing $dest -> $backup"
    else
        DEPLOY_RESULT="created"
    fi

    sudo install -Dm"$mode" "$tmp" "$dest"
    rm -f "$tmp"
    ok "wrote: $dest"
}

# deploy_user_block <destination> [mode]
#
# Like deploy_user_file, but maintains a marked block inside an existing file
# instead of replacing it. The block is delimited by:
#   # >>> monarch >>>
#   # <<< monarch <<<
# Existing content outside the markers is preserved.
deploy_user_block() {
    local dest="$1"
    local mode="${2:-0644}"
    local block_file merged backup current_mode
    block_file="$TMP_DIR/block.$(date +%s%N)"
    merged="$TMP_DIR/merged.$(date +%s%N)"
    local begin="# >>> monarch >>>"
    local end="# <<< monarch <<<"

    LAST_BACKUP=""
    DEPLOY_RESULT=""
    cat >"$block_file"

    if [[ -f "$dest" ]] && grep -qxF "$begin" "$dest"; then
        awk -v begin="$begin" -v end="$end" -v blockfile="$block_file" '
            $0 == begin {
                print begin
                while ((getline line < blockfile) > 0) print line
                close(blockfile)
                inblock = 1
                next
            }
            inblock && $0 == end { inblock = 0; print end; next }
            !inblock { print }
            END { if (inblock) print end }
        ' "$dest" >"$merged"
    elif [[ -f "$dest" ]]; then
        if [[ -s "$dest" ]]; then
            cat "$dest" >"$merged"
            printf '\n' >>"$merged"
        fi
        printf '%s\n' "$begin" >>"$merged"
        cat "$block_file" >>"$merged"
        if [[ -n "$(tail -c 1 "$block_file")" ]]; then
            printf '\n' >>"$merged"
        fi
        printf '%s\n' "$end" >>"$merged"
    else
        printf '%s\n' "$begin" >"$merged"
        cat "$block_file" >>"$merged"
        if [[ -n "$(tail -c 1 "$block_file")" ]]; then
            printf '\n' >>"$merged"
        fi
        printf '%s\n' "$end" >>"$merged"
    fi

    if [[ -f "$dest" ]] && files_equal "$merged" "$dest"; then
        DEPLOY_RESULT="unchanged"
        current_mode="$(stat -L -c '%a' "$dest")"
        if [[ "$current_mode" != "${mode#0}" ]]; then
            if ((DRY_RUN)); then
                printf '%s[dry-run]%s chmod %s %s\n' "$C_DIM" "$C_RESET" "$mode" "$dest"
            else
                chmod "$mode" "$dest"
                ok "fixed mode: $dest ($mode)"
            fi
        else
            ok "unchanged: $dest"
        fi
        rm -f "$block_file" "$merged"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s update managed block in %s\n' "$C_DIM" "$C_RESET" "$dest"
        DEPLOY_RESULT="would-write"
        rm -f "$block_file" "$merged"
        return 0
    fi

    run mkdir -p "$(dirname "$dest")"

    if [[ -L "$dest" ]]; then
        warn "$dest is a symlink; it will be replaced by a regular file (its content is backed up)"
    fi

    if [[ -f "$dest" ]]; then
        backup="${dest}.monarch.bak"
        if [[ -e "$backup" ]]; then
            backup="${backup}.$(date +%Y%m%d-%H%M%S)"
        fi
        cp -p "$dest" "$backup"
        LAST_BACKUP="$backup"
        DEPLOY_RESULT="replaced"
        warn "backed up existing $dest -> $backup"
    else
        DEPLOY_RESULT="created"
    fi

    install -m "$mode" "$merged" "$dest"
    rm -f "$block_file" "$merged"
    ok "wrote: $dest"
}

# Back up and remove a user-owned legacy config file. Missing files are a
# no-op, so the cleanup stays idempotent on fresh installs and re-runs.
remove_legacy_user_file() {
    local dest="$1"
    local label="$2"
    local backup

    [[ -e "$dest" || -L "$dest" ]] || return 0

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s remove legacy %s (%s, backup first)\n' \
            "$C_DIM" "$C_RESET" "$dest" "$label"
        return 0
    fi

    backup="${dest}.monarch.bak"
    if [[ -e "$backup" || -L "$backup" ]]; then
        backup="${backup}.$(date +%Y%m%d-%H%M%S)"
    fi
    cp -p "$dest" "$backup" 2>/dev/null || cp "$dest" "$backup"
    rm -f "$dest"
    warn "removed legacy $label $dest (backup: $backup)"
}

remove_legacy_swaylock_config() {
    remove_legacy_user_file "$HOME/.config/swaylock/config" "swaylock config"
}

remove_legacy_mako_config() {
    if pgrep -x mako >/dev/null 2>&1; then
        if ((DRY_RUN)); then
            printf '%s[dry-run]%s pkill -x mako\n' "$C_DIM" "$C_RESET"
        else
            pkill -x mako || true
            ok "stopped the running mako daemon"
        fi
    fi
    remove_legacy_user_file "$HOME/.config/mako/config" "mako config"
}

remove_legacy_fuzzel_config() {
    remove_legacy_user_file "$HOME/.config/fuzzel/fuzzel.ini" "fuzzel config"
}

# Older releases installed the environment through an environment.d drop-in.
# Niri's environment {} block now owns it, so back up and remove the old file.
remove_legacy_environment_config() {
    remove_legacy_user_file "$HOME/.config/environment.d/60-Monarch.conf" "environment.d drop-in"
}

remove_legacy_wallpaper_script() {
    local dest="/usr/local/bin/monarch-wallpaper"
    local backup

    [[ -e "$dest" || -L "$dest" ]] || return 0

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s remove legacy wallpaper script %s (backup first)\n' \
            "$C_DIM" "$C_RESET" "$dest"
        return 0
    fi

    backup="${dest}.monarch.bak"
    if sudo test -e "$backup" || sudo test -L "$backup"; then
        backup="${backup}.$(date +%Y%m%d-%H%M%S)"
    fi
    sudo cp -p "$dest" "$backup"
    sudo rm -f "$dest"
    warn "removed legacy wallpaper script $dest (backup: $backup)"
}

remove_legacy_volume_script() {
    local dest="/usr/local/bin/monarch-volume"
    local backup

    [[ -e "$dest" || -L "$dest" ]] || return 0

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s remove legacy volume script %s (backup first)\n' \
            "$C_DIM" "$C_RESET" "$dest"
        return 0
    fi

    backup="${dest}.monarch.bak"
    if sudo test -e "$backup" || sudo test -L "$backup"; then
        backup="${backup}.$(date +%Y%m%d-%H%M%S)"
    fi
    sudo cp -p "$dest" "$backup"
    sudo rm -f "$dest"
    warn "removed legacy volume script $dest (backup: $backup)"
}

# Older releases used greetd/regreet as a display manager. Remove its system
# configuration (with backups) now that getty@tty1 owns the login path.
remove_legacy_greetd_configs() {
    local dest backup
    for dest in \
        /etc/greetd/config.toml \
        /etc/greetd/environments \
        /etc/greetd/regreet.toml \
        /etc/greetd/regreet.css; do
        [[ -e "$dest" || -L "$dest" ]] || continue
        if ((DRY_RUN)); then
            printf '%s[dry-run]%s remove legacy greetd config %s (backup first)\n' \
                "$C_DIM" "$C_RESET" "$dest"
            continue
        fi
        backup="${dest}.monarch.bak"
        if sudo test -e "$backup" || sudo test -L "$backup"; then
            backup="${backup}.$(date +%Y%m%d-%H%M%S)"
        fi
        sudo cp -p "$dest" "$backup"
        sudo rm -f "$dest"
        warn "removed legacy greetd config $dest (backup: $backup)"
    done
}

# Stop a legacy nm-applet left running from an earlier session so it does not
# compete with the in-shell network widget.
stop_legacy_nm_applet() {
    if ! pgrep -x nm-applet >/dev/null 2>&1; then
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s pkill -x nm-applet\n' "$C_DIM" "$C_RESET"
        return 0
    fi

    pkill -x nm-applet || true
    ok "stopped the running nm-applet"
}

write_bashrc_config() {
    deploy_user_block "$BASHRC_CONFIG" 0644 <<'BASH'
@@CONFIG:bash/bashrc-block.bash@@
BASH
}

# Git reads the managed delta block in ~/.gitconfig; existing settings outside
# the markers are preserved.
write_gitconfig() {
    deploy_user_block "$GITCONFIG" 0644 <<'GITCONFIG'
@@CONFIG:git/gitconfig-block.gitconfig@@
GITCONFIG
}

# Qt 6 apps read this through qt6ct (QT_QPA_PLATFORMTHEME=qt6ct in niri).
write_qt6ct_config() {
    deploy_user_file "$QT6CT_CONFIG" 0644 <<'INI'
@@CONFIG:qt6ct/qt6ct.conf@@
INI
}

# Opt-in TTY autostart: a managed block in ~/.bash_profile starts niri-session
# on tty1 after login. Not requested -> leave the file untouched, but keep a
# block deployed by an earlier --autostart run (like the extras bindings).
write_bash_profile_config() {
    if ((INSTALL_AUTOSTART)); then
        deploy_user_block "$BASHPROFILE_CONFIG" 0644 <<'BASH'
@@CONFIG:bash/bash_profile-block.bash@@
BASH
        return 0
    fi

    if [[ -f "$BASHPROFILE_CONFIG" ]] && grep -qxF "# >>> monarch >>>" "$BASHPROFILE_CONFIG"; then
        info "keeping existing $BASHPROFILE_CONFIG autostart block (re-run with --autostart to refresh it)"
    else
        info "skipping $BASHPROFILE_CONFIG (run with --autostart to start niri-session automatically on tty1)"
    fi
}

write_monitor_config() {
    local dest="$NIRI_MONITOR_CONFIG"
    local mode="0644"

    # Never modify an existing file or symlink.
    if [[ -e "$dest" || -L "$dest" ]]; then
        ok "preserved: $dest"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s create %s\n' \
            "$C_DIM" "$C_RESET" "$dest"
        return 0
    fi

    run mkdir -p "$(dirname "$dest")"
    install -m "$mode" /dev/null "$dest"

    ok "created: $dest"
}

write_niri_config() {
    local extras_file niri_tmp want_extras extras_line
    extras_file="$TMP_DIR/niri-extras-binds.kdl"
    niri_tmp="$TMP_DIR/niri-config.kdl"
    want_extras="$INSTALL_EXTRAS"

    cat > "$extras_file" <<'KDL'
@@CONFIG:niri/extras-binds.kdl@@
KDL

    # Keep extras bindings that a previous `--extras` run deployed. Without
    # this, a later no-flag run would regenerate the base config and drop the
    # Mod+Y / Mod+Z / Mod+G / Mod+N / Mod+B bindings even though their packages
    # are still installed.
    if ((want_extras == 0)) && [[ -f "$NIRI_CONFIG" ]]; then
        while IFS= read -r extras_line; do
            [[ "$extras_line" =~ ^[[:space:]]*(//|$) ]] && continue
            if grep -qxF -- "$extras_line" "$NIRI_CONFIG"; then
                want_extras=1
                info "keeping existing Niri extras key bindings in $NIRI_CONFIG"
                break
            fi
        done < "$extras_file"
    fi

    # The config template marks where the optional personal-app bindings go.
    # Insert them when --extras is selected or when they were already deployed;
    # otherwise drop the marker so those keys stay unbound.
    awk -v extras="$extras_file" -v want="$want_extras" '
        /^[[:space:]]*\/\/ @@EXTRAS_BINDS@@[[:space:]]*$/ {
            if (want == 1) {
                while ((getline line < extras) > 0) print line
                close(extras)
            }
            next
        }
        { print }
    ' <<'KDL' > "$niri_tmp"
@@CONFIG:niri/config.kdl@@
KDL

    deploy_user_file "$NIRI_CONFIG" 0644 < "$niri_tmp"
}

write_quickshell_config() {
    deploy_user_file "$QUICKSHELL_CONFIG" 0644 <<'QML'
@@CONFIG:quickshell/shell.qml@@
QML
}

write_quickshell_theme() {
    deploy_user_file "$QUICKSHELL_THEME" 0644 <<'QML'
@@CONFIG:quickshell/Theme.qml@@
QML
}

write_quickshell_glyphs() {
    deploy_user_file "$QUICKSHELL_GLYPHS" 0644 <<'QML'
@@CONFIG:quickshell/Glyphs.qml@@
QML
}

# The module files are deployed before shell.qml (see deploy_configs): a
# running Quickshell hot-reloads shell.qml the moment it changes, and the
# new shell.qml imports qs.lock, so the module must already be on disk.
# Newly added singleton files still require a full `systemctl --user
# restart quickshell.service` to register (Quickshell's qmldir cache
# is not refreshed by hot-reload); the summary reminds the user.
write_quickshell_lock() {
    deploy_user_file "$QUICKSHELL_LOCK_DIR/Lock.qml" 0644 <<'QML'
@@CONFIG:quickshell/lock/Lock.qml@@
QML
    deploy_user_file "$QUICKSHELL_LOCK_DIR/LockService.qml" 0644 <<'QML'
@@CONFIG:quickshell/lock/LockService.qml@@
QML
    deploy_user_file "$QUICKSHELL_LOCK_DIR/LockSurface.qml" 0644 <<'QML'
@@CONFIG:quickshell/lock/LockSurface.qml@@
QML
}

# The shell registers as the session's agent when it starts;
# only one agent per session may hold the seat, so stop_legacy_polkit_gnome
# clears the way. polkitModel.js is pure formatting logic, unit-tested
# from tests/test_config_deployment.sh via the offscreen QML runtime.
write_quickshell_polkit() {
    deploy_user_file "$QUICKSHELL_POLKIT_DIR/PolkitService.qml" 0644 <<'QML'
@@CONFIG:quickshell/polkit/PolkitService.qml@@
QML
    deploy_user_file "$QUICKSHELL_POLKIT_DIR/PolkitDialog.qml" 0644 <<'QML'
@@CONFIG:quickshell/polkit/PolkitDialog.qml@@
QML
    deploy_user_file "$QUICKSHELL_POLKIT_DIR/polkitModel.js" 0644 <<'QML'
@@CONFIG:quickshell/polkit/polkitModel.js@@
QML
}

# Only one polkit agent per session can hold the seat. A polkit-gnome
# started by an earlier login (before the niri config stopped spawning it)
# still holds it, which would leave privilege prompts routed to a process
# this upgrade retires. Stop it so the restarted Quickshell can register.
stop_legacy_polkit_gnome() {
    if ! pgrep -f "polkit-gnome/polkit-gnome-authentication-agent" >/dev/null 2>&1; then
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s pkill -f polkit-gnome/polkit-gnome-authentication-agent\n' "$C_DIM" "$C_RESET"
        return 0
    fi

    pkill -f "polkit-gnome/polkit-gnome-authentication-agent" || true
    ok "stopped the running polkit-gnome so the in-shell agent can register"
}

# NetworkService is native Quickshell.Networking, reactive, no polling
# plus Monarch's additive hasWifiDevice field;
# NetworkPopup.qml is Monarch-native UI following the power-menu pattern
# (wired rows, Wi-Fi toggle, scanned list with an inline password field,
# nm-connection-editor launcher).
write_quickshell_network() {
    deploy_user_file "$QUICKSHELL_NETWORK_DIR/NetworkService.qml" 0644 <<'QML'
@@CONFIG:quickshell/network/NetworkService.qml@@
QML
    deploy_user_file "$QUICKSHELL_NETWORK_DIR/NetworkPopup.qml" 0644 <<'QML'
@@CONFIG:quickshell/network/NetworkPopup.qml@@
QML
}

# In-shell bluetooth picker, the grouping, per-row actions and states are re-expressed
# against the native Quickshell.Bluetooth module, which needs no service
# layer (reactive adapter power, discovery, connect/disconnect/pair/forget,
# device battery).
write_quickshell_bluetooth() {
    deploy_user_file "$QUICKSHELL_BLUETOOTH_DIR/BluetoothPopup.qml" 0644 <<'QML'
@@CONFIG:quickshell/bluetooth/BluetoothPopup.qml@@
QML
}

# In-shell audio output picker: AudioService lists the PipeWire sinks and
# switches the preferred default sink; AudioPopup is the shared picker idiom
# with the active output's volume slider and a pavucontrol footer for per-app
# mixing and output profiles.
write_quickshell_audio() {
    deploy_user_file "$QUICKSHELL_AUDIO_DIR/AudioService.qml" 0644 <<'QML'
@@CONFIG:quickshell/audio/AudioService.qml@@
QML
    deploy_user_file "$QUICKSHELL_AUDIO_DIR/AudioPopup.qml" 0644 <<'QML'
@@CONFIG:quickshell/audio/AudioPopup.qml@@
QML
}

# In-shell brightness is laptop-backlight only: BrightnessService
# handles laptop backlights (sysfs + brightnessctl) and desktop
# monitors via ddcutil DDC/CI # (VCP 0x10), hiding itself when neither is controllable.
# BrightnessPopup.qml is the shared picker idiom — a slider row per
# display, applying on release because ddcutil round trips are slow.
write_quickshell_brightness() {
    deploy_user_file "$QUICKSHELL_BRIGHTNESS_DIR/BrightnessService.qml" 0644 <<'QML'
@@CONFIG:quickshell/brightness/BrightnessService.qml@@
QML
    deploy_user_file "$QUICKSHELL_BRIGHTNESS_DIR/BrightnessPopup.qml" 0644 <<'QML'
@@CONFIG:quickshell/brightness/BrightnessPopup.qml@@
QML
}

# DDC/CI prerequisites: the i2c-dev module (autoload at boot, plus an
# immediate modprobe so a running session can use it) and a udev uaccess
# rule so the ACTIVE seat user can reach /dev/i2c-* without a group or a
# re-login — the same mechanism /dev/rfkill uses.
write_i2c_setup() {
    deploy_system_file "$I2C_MODULES_LOAD" 0644 <<'EOF'
@@CONFIG:systemd/modules-load-i2c-dev.conf@@
EOF
    deploy_system_file "$I2C_UDEV_RULE" 0644 <<'EOF'
@@CONFIG:udev/70-monarch-i2c-uaccess.rules@@
EOF

    if ! systemd_running; then
        warn "systemd is not running (chroot/container?); i2c-dev config written but not loaded"
        return 0
    fi

    # The rule above applies to nodes created from here on; modprobe creates
    # them, and the trigger re-applies it to any that already existed.
    run sudo modprobe i2c-dev
    run sudo udevadm control --reload
    run sudo udevadm trigger --subsystem-match=i2c-dev || true
    done_msg "i2c-dev loaded; the active session user can reach /dev/i2c-* (ddcutil)"
}

# The emoji mode and its 413 KB dataset are dropped (no fuzzel
# equivalent ever existed), Local overrides are hardcoded, and the
# PopupController mutex is replaced by shell.qml's closeModals(). The
# calculator ("=") and web-search ("?") query modes stay. Frecency
# persists at Quickshell.statePath("launcher-frecency.json").
write_quickshell_launcher() {
    deploy_user_file "$QUICKSHELL_LAUNCHER_DIR/LauncherService.qml" 0644 <<'QML'
@@CONFIG:quickshell/launcher/LauncherService.qml@@
QML
    deploy_user_file "$QUICKSHELL_LAUNCHER_DIR/Launcher.qml" 0644 <<'QML'
@@CONFIG:quickshell/launcher/Launcher.qml@@
QML
}

# In-shell clipboard history, cliphist-backed (the wl-paste watcher in
# the niri config stays), with a searchable popup (Enter copies via
# wl-copy, Shift+Del removes entries, image entries decode thumbnails).
write_quickshell_clipboard() {
    deploy_user_file "$QUICKSHELL_CLIPBOARD_DIR/ClipboardService.qml" 0644 <<'QML'
@@CONFIG:quickshell/clipboard/ClipboardService.qml@@
QML
    deploy_user_file "$QUICKSHELL_CLIPBOARD_DIR/ClipboardPopup.qml" 0644 <<'QML'
@@CONFIG:quickshell/clipboard/ClipboardPopup.qml@@
QML
}

# Seed the standard XDG user directories (~/Pictures etc.) and the two
# Monarch subdirectories. xdg-user-dirs-update only runs when the user has
# not configured ~/.config/user-dirs.dirs yet, so existing customisations are
# never overwritten.
configure_user_dirs() {
    if [[ -f "$HOME/.config/user-dirs.dirs" ]]; then
        ok "unchanged: $HOME/.config/user-dirs.dirs"
    elif ((DRY_RUN)); then
        printf '%s[dry-run]%s xdg-user-dirs-update\n' "$C_DIM" "$C_RESET"
    elif have xdg-user-dirs-update; then
        if xdg-user-dirs-update; then
            ok "created XDG user directories"
        else
            warn "xdg-user-dirs-update failed; standard user directories may be missing"
        fi
    else
        warn "xdg-user-dirs-update not found; skipping XDG user directory setup"
    fi

    # Hardcoded by the screenshot path and the wallpaper service, so make sure
    # they exist even if `xdg-user-dirs` put Pictures under another name.
    run mkdir -p "$HOME/Pictures/wallpapers" "$HOME/Pictures/screenshots"
}

# Install the bundled default wallpaper if the user does not already have
# one at that path. Never overwrites an existing image.
write_default_wallpaper() {
    local dest="$DEFAULT_WALLPAPER"
    local tmp

    if [[ -e "$dest" || -L "$dest" ]]; then
        ok "preserved: $dest"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s write %s\n' "$C_DIM" "$C_RESET" "$dest"
        return 0
    fi

    run mkdir -p "$(dirname "$dest")"
    tmp="$TMP_DIR/wallpaper.$(date +%s%N)"
    base64 -d >"$tmp" <<'MONARCH_WALLPAPER_B64'
@@CONFIG_BASE64:wallpaper.jpg@@
MONARCH_WALLPAPER_B64
    install -m 0644 "$tmp" "$dest"
    rm -f "$tmp"
    ok "created: $dest"
}

# In-shell wallpaper service + picker, WallpaperService persists the selected
# path in Quickshell state, applies it through awww and feeds the lock screen;
# WallpaperPopup lists ~/Pictures/wallpapers and hands picks to it.
write_quickshell_wallpaper() {
    deploy_user_file "$QUICKSHELL_WALLPAPER_DIR/WallpaperService.qml" 0644 <<'QML'
@@CONFIG:quickshell/wallpaper/WallpaperService.qml@@
QML
    deploy_user_file "$QUICKSHELL_WALLPAPER_DIR/WallpaperPopup.qml" 0644 <<'QML'
@@CONFIG:quickshell/wallpaper/WallpaperPopup.qml@@
QML
}

# PAM conversation for the in-shell lock screen (Quickshell's PamContext,
# config "qslock"). Same policy as swaylock's /etc/pam.d/swaylock.
write_qslock_pam() {
    deploy_system_file "$QSLOCK_PAM" 0644 <<'PAM'
@@CONFIG:pam.d/qslock@@
PAM
}

# TTY login PAM: same Arch 'login' stack plus the pam_gnome_keyring hooks so
# the login keyring is unlocked from the same password that logs in the TTY
# (and gnome-keyring-daemon auto-starts through the systemd user socket).
write_login_pam() {
    deploy_system_file "$LOGIN_PAM" 0644 <<'PAM'
@@CONFIG:pam.d/login@@
PAM
}

# System-wide default applications for xdg-open / GIO. niri is not a
# recognized desktop environment, so xdg-open takes the generic path and
# needs perl-file-mimeinfo plus these defaults (Firefox for the web/PDF,
# Nautilus for directories, imv for images). A user's ~/.config/mimeapps.list
# still overrides per MIME type.
write_xdg_mimeapps() {
    deploy_system_file "$MIMEAPPS_CONFIG" 0644 <<'INI'
@@CONFIG:xdg/mimeapps.list@@
INI
}

# In-shell month calendar popup (opened from the bar clock).
write_quickshell_calendar() {
    deploy_user_file "$QUICKSHELL_CALENDAR_DIR/CalendarPopup.qml" 0644 <<'QML'
@@CONFIG:quickshell/calendar/CalendarPopup.qml@@
QML
    deploy_user_file "$QUICKSHELL_CALENDAR_DIR/calendarModel.js" 0644 <<'QML'
@@CONFIG:quickshell/calendar/calendarModel.js@@
QML
}

# In-shell idle handling (idle auto-lock + DPMS blank, inhibit-aware) and
# lock-before-suspend (logind delay inhibitor). inhibit-bridge.py is spawned
# by IdleService itself (pdeathsig'd) and needs python + python-gobject
# from the package list above.
write_quickshell_system() {
    deploy_user_file "$QUICKSHELL_SYSTEM_DIR/IdleService.qml" 0644 <<'QML'
@@CONFIG:quickshell/system/IdleService.qml@@
QML
    deploy_user_file "$QUICKSHELL_SYSTEM_DIR/SleepService.qml" 0644 <<'QML'
@@CONFIG:quickshell/system/SleepService.qml@@
QML
    deploy_user_file "$QUICKSHELL_SYSTEM_DIR/inhibit-bridge.py" 0644 <<'PY'
@@CONFIG:quickshell/system/inhibit-bridge.py@@
PY
}

write_quickshell_service() {
    deploy_user_file "$QUICKSHELL_SERVICE" 0644 <<'UNIT'
@@CONFIG:systemd/user/quickshell.service@@
UNIT
}

write_zram_config() {
    deploy_system_file "$ZRAM_CONFIG" 0644 <<'EOF'
@@CONFIG:systemd/zram-generator.conf@@
EOF
}

write_logind_config() {
    deploy_system_file "$LOGIND_CONFIG" 0644 <<'EOF'
@@CONFIG:systemd/logind.conf@@
EOF

    if systemd_running; then
        run sudo systemctl daemon-reload
        if ! run sudo systemctl reload systemd-logind; then
            warn "could not reload systemd-logind; the new lid/power settings apply after the next reboot"
        fi
    fi
}

# BlueZ has no main.conf.d drop-in directory, so merge AutoEnable=true into
# the existing /etc/bluetooth/main.conf instead of replacing the whole file.
write_bluetooth_config() {
    local dest="$BLUETOOTH_CONFIG"
    local tmp backup
    tmp="$TMP_DIR/bluetooth-main.conf"

    LAST_BACKUP=""
    DEPLOY_RESULT=""

    if [[ -r "$dest" ]]; then
        awk '
            function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
            BEGIN { in_policy = 0; done = 0 }
            {
                t = trim($0)
                if (t ~ /^\[.*\]$/) {
                    if (in_policy && !done) {
                        print "AutoEnable=true"
                        done = 1
                    }
                    in_policy = (t == "[Policy]")
                    print
                    next
                }
                if (in_policy && t ~ /^#?[[:space:]]*AutoEnable[[:space:]]*=/) {
                    if (!done) {
                        print "AutoEnable=true"
                        done = 1
                    }
                    next
                }
                print
            }
            END {
                if (!done) {
                    if (!in_policy) {
                        print ""
                        print "[Policy]"
                    }
                    print "AutoEnable=true"
                }
            }
        ' "$dest" >"$tmp"
    elif [[ -f "$dest" ]]; then
        die "cannot read $dest"
    else
        printf '[Policy]\nAutoEnable=true\n' >"$tmp"
    fi

    if [[ -f "$dest" ]] && files_equal "$tmp" "$dest"; then
        DEPLOY_RESULT="unchanged"
        ok "unchanged: $dest"
        rm -f "$tmp"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s set [Policy] AutoEnable=true in %s (backup first)\n' "$C_DIM" "$C_RESET" "$dest"
        DEPLOY_RESULT="would-write"
        rm -f "$tmp"
        return 0
    fi

    if [[ -f "$dest" ]]; then
        backup="${dest}.monarch.bak"
        if sudo test -e "$backup"; then
            backup="${backup}.$(date +%Y%m%d-%H%M%S)"
        fi
        sudo cp -p "$dest" "$backup"
        LAST_BACKUP="$backup"
        DEPLOY_RESULT="replaced"
        warn "backed up existing $dest -> $backup"
    else
        DEPLOY_RESULT="created"
    fi

    sudo install -Dm644 "$tmp" "$dest"
    rm -f "$tmp"
    ok "wrote: $dest"

    # On a fresh install bluetooth.service is not active yet; enable_services
    # will start it with the new config. On a re-run, restart it if running.
    if systemctl is-active --quiet bluetooth.service 2>/dev/null; then
        run sudo systemctl restart bluetooth.service
    fi
}

# The service's NotificationServer owns the org.freedesktop.Notifications
# session-bus name once the shell restarts; stop_legacy_mako clears the way
# for it. Extended with mako-compatible synchronous-replace, progress values
# and a visible-stack cap, so volume-style notify-send senders keep working unchanged.
write_quickshell_notifications() {
    deploy_user_file "$QUICKSHELL_NOTIFICATIONS_DIR/NotificationService.qml" 0644 <<'QML'
@@CONFIG:quickshell/notifications/NotificationService.qml@@
QML
    deploy_user_file "$QUICKSHELL_NOTIFICATIONS_DIR/NotificationCard.qml" 0644 <<'QML'
@@CONFIG:quickshell/notifications/NotificationCard.qml@@
QML
    deploy_user_file "$QUICKSHELL_NOTIFICATIONS_DIR/NotificationCenter.qml" 0644 <<'QML'
@@CONFIG:quickshell/notifications/NotificationCenter.qml@@
QML
}

deploy_configs() {
    step "Writing user configuration"
    write_niri_config
    NIRI_BACKUP="$LAST_BACKUP"
    NIRI_RESULT="$DEPLOY_RESULT"
    write_quickshell_theme
    write_quickshell_glyphs
    write_quickshell_lock
    write_quickshell_system
    remove_legacy_mako_config
    write_quickshell_notifications
    stop_legacy_polkit_gnome
    write_quickshell_polkit
    stop_legacy_nm_applet
    write_quickshell_network
    write_quickshell_bluetooth
    write_quickshell_audio
    write_quickshell_brightness
    remove_legacy_fuzzel_config
    write_quickshell_launcher
    write_quickshell_clipboard
    write_quickshell_wallpaper
    configure_user_dirs
    write_default_wallpaper
    write_quickshell_calendar
    write_quickshell_config
    write_monitor_config
    remove_legacy_swaylock_config
    remove_legacy_wallpaper_script
    remove_legacy_volume_script
    remove_legacy_environment_config
    write_quickshell_service
    write_qt6ct_config
    write_bashrc_config
    write_gitconfig
    write_bash_profile_config
    write_zram_config
    write_logind_config
    write_bluetooth_config
    write_qslock_pam
    write_login_pam
    write_xdg_mimeapps
    write_i2c_setup
}

validate_niri_config() {
    if ! have niri && ! ((DRY_RUN)); then
        warn "niri is not installed yet; skipping config validation"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s niri validate -c %s\n' "$C_DIM" "$C_RESET" "$NIRI_CONFIG"
        return 0
    fi

    if niri validate -c "$NIRI_CONFIG"; then
        ok "niri accepted $NIRI_CONFIG"
        return 0
    fi

    # Roll back only what this run changed. A file that already existed and
    # was left unchanged must never be deleted or overwritten here.
    case "$NIRI_RESULT" in
        created)
            rm -f "$NIRI_CONFIG"
            warn "removed invalid generated niri config"
            ;;
        replaced)
            if [[ -n "$NIRI_BACKUP" && -f "$NIRI_BACKUP" ]]; then
                cp -p "$NIRI_BACKUP" "$NIRI_CONFIG"
                warn "restored previous niri config from $NIRI_BACKUP"
            else
                rm -f "$NIRI_CONFIG"
                warn "removed invalid generated niri config (backup unavailable)"
            fi
            ;;
        *)
            warn "left existing $NIRI_CONFIG untouched (it was not modified by this run)"
            ;;
    esac
    die "niri rejected the generated configuration"
}

# ---------------------------------------------------------------------------
# Desktop colour scheme
# ---------------------------------------------------------------------------
# set_gsettings <schema> <key> <value>
#
# Writes a string GSettings key only when it differs, so re-runs stay
# idempotent. Never fatal: a missing gsettings, an unknown schema or an
# unreachable session bus must not abort the rest of the install.
set_gsettings() {
    local schema="$1" key="$2" want="$3" current

    if ! have gsettings; then
        warn "gsettings not found; leaving $schema $key alone"
        return 0
    fi

    if ! current="$(gsettings get "$schema" "$key" 2>/dev/null)"; then
        warn "cannot read $schema $key; leaving it alone"
        return 0
    fi

    # gsettings prints GVariant literals, e.g. 'prefer-dark'.
    if [[ "$current" == "'$want'" ]]; then
        ok "unchanged: $schema $key = $want"
        return 0
    fi

    if ((DRY_RUN)); then
        printf '%s[dry-run]%s gsettings set %s %s %s\n' "$C_DIM" "$C_RESET" "$schema" "$key" "$want"
        return 0
    fi

    if gsettings set "$schema" "$key" "$want"; then
        ok "set: $schema $key = $want (was $current)"
    else
        warn "could not set $schema $key; apps that follow the system theme keep their current scheme"
    fi
}

# Monarch's shell (bar, popups, lock screen) is dark, so make "match the
# system" resolve to dark for applications too.
configure_desktop_theme() {
    step "Configuring desktop colour scheme"

    # XDG Settings portal: xdg-desktop-portal-gnome exposes this key as
    # org.freedesktop.appearance color-scheme (0 = no preference), which is
    # what Chromium/Brave/Electron read first - they fall back to the GTK
    # theme while it is unset - and what GTK4/libadwaita read directly.
    set_gsettings org.gnome.desktop.interface color-scheme prefer-dark

    # GTK3 has no GSettings bridge and niri runs no XSettings manager, so its
    # dark preference lives in settings.ini instead.
    deploy_user_file "$GTK3_SETTINGS" 0644 <<'INI'
@@CONFIG:gtk-3.0/settings.ini@@
INI

    done_msg "apps set to \"match the system\" now resolve to dark"
}

# ---------------------------------------------------------------------------
# Services
# ---------------------------------------------------------------------------
enable_services() {
    step "Enabling services"

    if ! systemd_running; then
        warn "systemd is not running (chroot/container?); skipping service activation"
        return 0
    fi

    # Networking.
    run sudo systemctl enable --now NetworkManager.service
    done_msg "NetworkManager enabled"

    # Firewall: set defaults and enable explicitly (enabling the unit alone does
    # not turn ufw on). SSH is allowed so a remote setup survives.
    if have ufw || ((DRY_RUN)); then
        run sudo ufw default deny incoming
        run sudo ufw default allow outgoing
        run sudo ufw allow ssh
        run sudo ufw --force enable
        # On Arch, `ufw enable` only sets ENABLED=yes; the unit must be enabled
        # separately or the rules will not be restored at boot.
        run sudo systemctl enable --now ufw.service
        done_msg "ufw enabled (deny incoming, allow outgoing + ssh)"
    else
        warn "ufw is not installed; firewall not configured"
    fi

    # Bluetooth (harmless if the machine has no adapter).
    run sudo systemctl enable --now bluetooth.service
    done_msg "bluetooth enabled"

    # Time sync, unless another NTP daemon is already enabled.
    if systemctl is-enabled --quiet chrony.service 2>/dev/null ||
        systemctl is-enabled --quiet chronyd.service 2>/dev/null; then
        info "chrony is already enabled; leaving systemd-timesyncd alone"
    else
        run sudo systemctl enable --now systemd-timesyncd.service
        done_msg "systemd-timesyncd enabled"
    fi

    # Power management: battery/AC reporting for Quickshell and power profiles.
    run sudo systemctl enable --now upower.service
    run sudo systemctl enable --now power-profiles-daemon.service
    done_msg "upower and power-profiles-daemon enabled"

    # Weekly TRIM for SSDs.
    run sudo systemctl enable --now fstrim.timer
    done_msg "fstrim.timer enabled"

    # Weekly pacman cache cleanup (paccache keeps the three most recent versions).
    run sudo systemctl enable --now paccache.timer
    done_msg "paccache.timer enabled"

    # User units need a reachable systemd user manager. Without one, skip
    # them with a warning instead of failing half-way through.
    if ((DRY_RUN)) || user_systemd_running; then
        # Audio user units (usually preset-enabled already, make it explicit).
        if ! run systemctl --user enable --now pipewire.service pipewire-pulse.service wireplumber.service; then
            warn "could not enable the PipeWire user units; check with: systemctl --user status wireplumber.service"
        fi

        # Quickshell user unit: started by Niri at session startup. Reload the
        # user manager after installing the unit, and remove any old enablement
        # so Niri is the sole owner of its lifecycle.
        if ! run systemctl --user daemon-reload; then
            warn "could not reload the systemd user manager"
        fi
        # is-enabled exits 0 for "static" units too; only disable an actual
        # enablement. The current unit intentionally has no [Install] section
        # because Niri starts it, so calling disable on the static unit just
        # prints the noisy "unit files have no installation config" warning.
        quickshell_state="$(systemctl --user is-enabled quickshell.service 2>/dev/null || true)"
        if [[ "$quickshell_state" == enabled* ]]; then
            if ! run systemctl --user disable quickshell.service; then
                warn "could not disable the old quickshell.service enablement"
            else
                done_msg "quickshell.service removed from graphical-session.target (Niri starts it)"
            fi
        else
            info "quickshell.service is started by Niri (not enabled via systemd)"
        fi
    else
        warn "systemd user manager is not available; skipping PipeWire and quickshell user units"
    fi
}

setup_tty_login() {
    step "Configuring TTY login"

    remove_legacy_greetd_configs

    if ! systemd_running; then
        warn "systemd is not running (chroot/container?); login service not switched"
        return 0
    fi

    # No display manager: getty owns VT1 again. The service is only enabled,
    # not started, so the current graphical session is left alone until the
    # next reboot/logout; after logging in on the TTY, run `niri-session`.
    # greetd may already be gone (fresh install, or packages removed).
    run sudo systemctl disable greetd.service 2>/dev/null || true
    run sudo systemctl enable getty@tty1.service
    done_msg "getty@tty1 enabled; log in on tty1 and run niri-session"
}

configure_numlock() {
    step "Configuring Num Lock defaults"

    # TTY/console logins: turn Num Lock on for every getty.
    # The leading '-' makes the command non-fatal: setleds fails on non-VT
    # consoles (for example serial getty@ttyS0), and that must not prevent
    # the login prompt from starting.
    deploy_system_file "$GETTY_NUMLOCK_DROPIN" 0644 <<'UNIT'
@@CONFIG:systemd/getty-numlock.conf@@
UNIT

    if ! systemd_running; then
        warn "systemd is not running (chroot/container?); Num Lock drop-in written but not activated"
        return 0
    fi

    run sudo systemctl daemon-reload
    done_msg "Num Lock enabled by default for TTY logins (niri session already sets numlock in config.kdl)"
}

configure_gaming() {
    ((INSTALL_GAMING)) || return 0

    step "Configuring gaming support"

    local target_user="${USER:-$(id -un)}"
    if [[ " $(id -nG "$target_user" 2>/dev/null) " == *" input "* ]]; then
        info "$target_user is already in the 'input' group"
    else
        run sudo usermod -aG input "$target_user"
        done_msg "added $target_user to the 'input' group (log out and back in to apply)"
    fi
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
print_summary() {
    step "Done"

    if ((DRY_RUN)); then
        info "dry run finished; nothing was changed"
        return 0
    fi

    cat <<EOF

Monarch installation complete.

EOF
    if ((INSTALL_AUTOSTART)); then
        cat <<EOF
Start the session:
  Reboot. Log in at the tty1 text prompt (the login keyring unlocks with
  the same password); niri-session starts automatically from the managed
  ~/.bash_profile block. Quitting Niri returns to the TTY shell; \`exit\`
  logs out.
EOF
    else
        cat <<EOF
Start the session:
  Reboot. Log in at the tty1 text prompt (the login keyring unlocks with
  the same password), then run \`niri-session\` to start the desktop.
  Quitting Niri returns to the TTY shell; \`exit\` logs out.
EOF
    fi
    cat <<EOF

Useful commands:
  systemctl --user restart quickshell.service   # reload Quickshell (required after this install: new singleton files)
  journalctl --user -u quickshell.service -e   # Quickshell logs
  niri validate -c ~/.config/niri/config.kdl   # check niri config
  qs -p ~/.config/quickshell ipc call lock open   # lock the screen (same as Mod+Shift+L)
  qs -p ~/.config/quickshell ipc call idle status # armed timeouts + inhibit holders
  qs -p ~/.config/quickshell ipc call sleep status # delay inhibitor + watcher state

Files written:
  $NIRI_CONFIG
  $QUICKSHELL_CONFIG
  $QUICKSHELL_THEME
  $QUICKSHELL_GLYPHS
  $QUICKSHELL_LOCK_DIR/ (Lock.qml, LockService.qml, LockSurface.qml)
  $QUICKSHELL_SYSTEM_DIR/ (IdleService.qml, SleepService.qml, inhibit-bridge.py)
  $QUICKSHELL_NOTIFICATIONS_DIR/ (NotificationService.qml, NotificationCard.qml, NotificationCenter.qml)
  $QUICKSHELL_POLKIT_DIR/ (PolkitService.qml, PolkitDialog.qml, polkitModel.js)
  $QUICKSHELL_NETWORK_DIR/ (NetworkService.qml, NetworkPopup.qml)
  $QUICKSHELL_BLUETOOTH_DIR/ (BluetoothPopup.qml)
  $QUICKSHELL_BRIGHTNESS_DIR/ (BrightnessService.qml, BrightnessPopup.qml)
  $QUICKSHELL_AUDIO_DIR/ (AudioService.qml, AudioPopup.qml)
  $QUICKSHELL_LAUNCHER_DIR/ (LauncherService.qml, Launcher.qml)
  $QUICKSHELL_CLIPBOARD_DIR/ (ClipboardService.qml, ClipboardPopup.qml)
  $QUICKSHELL_WALLPAPER_DIR/ (WallpaperService.qml, WallpaperPopup.qml)
  $DEFAULT_WALLPAPER (default wallpaper; only if missing)
  $QUICKSHELL_CALENDAR_DIR/ (CalendarPopup.qml, calendarModel.js)
  $QSLOCK_PAM
  $LOGIN_PAM
  $MIMEAPPS_CONFIG
  $QUICKSHELL_SERVICE
  $QT6CT_CONFIG
  $BASHRC_CONFIG
  $GITCONFIG
  $(if ((INSTALL_AUTOSTART)); then printf '%s (managed niri-session autostart block)' "$BASHPROFILE_CONFIG"; else printf '%s (not modified; --autostart not requested)' "$BASHPROFILE_CONFIG"; fi)
  $GTK3_SETTINGS
  $ZRAM_CONFIG
  $LOGIND_CONFIG
  $BLUETOOTH_CONFIG
  $I2C_MODULES_LOAD
  $I2C_UDEV_RULE
  $GETTY_NUMLOCK_DROPIN
EOF
    if ((${#SELECTED_AUR_PACKAGES[@]} > 0)); then
        printf '  AUR helper: paru\n'
        printf '  AUR packages: %s\n' "$(join_words "${SELECTED_AUR_PACKAGES[@]}")"
    else
        printf '  AUR packages: none (paru not installed)\n'
    fi
    if ((INSTALL_EXTRAS)); then
        printf '  Extra packages: %s\n' "$(join_words "${EXTRAS_PACMAN_PACKAGES[@]}")"
        printf '  Extra AUR packages: %s\n' "$(join_words "${EXTRAS_AUR_PACKAGES[@]}")"
    else
        printf '  Extra packages: skipped (run with --extras for %s, %s)\n' \
            "$(join_words "${EXTRAS_PACMAN_PACKAGES[@]}")" \
            "$(join_words "${EXTRAS_AUR_PACKAGES[@]}")"
    fi
    if ((INSTALL_GAMING)); then
        printf '  Gaming packages: %s\n' "$(join_words "${GAMING_PACKAGES[@]}")"
        printf '  Multilib repository: enabled in %s\n' "$PACMAN_CONF"
        printf '  Gaming AUR packages: %s\n' "$(join_words "${GAMING_AUR_PACKAGES[@]}")"
    fi
    cat <<EOF

Default key bindings: Mod+T terminal, Mod+E file manager (nautilus), Mod+D
launcher, Mod+W Firefox, Mod+Shift+W tabbed column display, Mod+Alt+R restart
Quickshell, Mod+Shift+/ hotkey overview, Mod+Shift+E quit niri. Default
editor: micro (EDITOR/VISUAL).
EOF
    if ((INSTALL_EXTRAS)); then
        cat <<EOF
Extras key bindings: Mod+Y Yazi, Mod+Z Zed, Mod+G Ziggity, Mod+N Obsidian, Mod+B Brave.
EOF
    fi
    cat <<EOF
Default theme: dark (org.gnome.desktop.interface color-scheme=prefer-dark;
GTK3 apps read $GTK3_SETTINGS; Qt 6 apps read $QT6CT_CONFIG).
Replaced files are kept with the suffix ".monarch.bak" (or
".monarch.bak.<timestamp>" if that backup name is already in use).
EOF

    # Upgraders from releases that installed swaylock / mako: the in-shell
    # lock screen and notification daemon replaced them, but this script
    # never removes packages, so point the leftovers out once.
    local obsolete leftovers=""
    for obsolete in swaylock mako polkit-gnome network-manager-applet blueman fuzzel greetd greetd-regreet greetd-tuigreet accountsservice; do
        if have pacman && pacman -Q "$obsolete" >/dev/null 2>&1; then
            leftovers+="${leftovers:+ }$obsolete"
        fi
    done
    if [[ -n "$leftovers" ]]; then
        printf '\nNo longer used by Monarch; remove with: sudo pacman -Rns %s\n' "$leftovers"
    fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    parse_args "$@"

    SELECTED_AUR_PACKAGES=()
    if ((${#AUR_PACKAGES[@]} > 0)); then
        SELECTED_AUR_PACKAGES+=("${AUR_PACKAGES[@]}")
    fi
    if ((INSTALL_EXTRAS)); then
        SELECTED_AUR_PACKAGES+=("${EXTRAS_AUR_PACKAGES[@]}")
    fi
    if ((INSTALL_GAMING)); then
        SELECTED_AUR_PACKAGES+=("${GAMING_AUR_PACKAGES[@]}")
    fi

    preflight
    ensure_sudo
    if ((!DRY_RUN)); then
        warm_sudo
    fi
    install_packages
    if ((${#SELECTED_AUR_PACKAGES[@]} > 0)); then
        install_paru
        install_aur_packages
    else
        info "no AUR packages selected; skipping paru and AUR packages"
    fi
    deploy_configs
    validate_niri_config
    configure_desktop_theme
    enable_services
    configure_numlock
    configure_gaming
    setup_tty_login
    print_summary
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
