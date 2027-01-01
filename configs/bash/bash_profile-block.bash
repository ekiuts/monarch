# Monarch: start the niri Wayland session automatically after TTY login.
# Only on the first virtual console; SSH/pts logins and other TTYs stay as
# plain text shells. Quitting niri returns here to a normal login shell.
# niri-session re-execs a login shell to import its environment; the exported
# guard stops that shell from sourcing this block again (which would loop and
# hang the login).
if [[ -z "${MONARCH_NIRI_AUTOSTART:-}" &&
      -z "${WAYLAND_DISPLAY:-}" && -z "${DISPLAY:-}" &&
      "$(tty 2>/dev/null)" == "/dev/tty1" ]] &&
    command -v niri-session >/dev/null 2>&1; then
    export MONARCH_NIRI_AUTOSTART=1
    niri-session
    unset MONARCH_NIRI_AUTOSTART
fi
