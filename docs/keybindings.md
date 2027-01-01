# Default Key Bindings

`Mod` is Super on a TTY.

## Applications and shell

| Binding           | Action                                                      |
| ----------------- | ----------------------------------------------------------- |
| `Mod+T`           | Terminal (`alacritty`)                                      |
| `Mod+E`           | File manager (`nautilus`)                                   |
| `Mod+D`           | Application launcher (in-shell Quickshell launcher via IPC) |
| `Mod+W`           | Launch browser (`firefox`)                                  |
| `Mod+P`           | Wallpaper picker (in-shell, `~/Pictures/wallpapers/`)       |
| `Mod+Shift+D`     | Display configuration (`nwg-displays`)                      |
| `Mod+Shift+L`     | Lock screen (in-shell Quickshell lock via IPC)              |
| `Mod+V`           | Clipboard history (in-shell, cliphist-backed)               |
| `Mod+Alt+R`       | Restart Quickshell                                          |
| `Mod+Shift+/`     | Hotkey overview                                             |
| `Mod+Shift+W`     | Toggle tabbed column display                                |
| `Mod+Shift+P`     | Power off monitors                                          |
| `Mod+Escape`      | Toggle keyboard shortcuts inhibit                           |
| `Print`           | Screenshot to `~/Pictures/screenshots/`                     |
| `Ctrl+Print`      | Screenshot the focused screen                               |
| `Alt+Print`       | Screenshot the focused window                               |
| `Mod+Shift+E`     | Quit niri                                                   |
| `Ctrl+Alt+Delete` | Quit niri                                                   |

### Hardware keys

| Binding                 | Action                                      |
| ----------------------- | ------------------------------------------- |
| `XF86AudioRaiseVolume`  | Volume up (works while locked)              |
| `XF86AudioLowerVolume`  | Volume down (works while locked)            |
| `XF86AudioMute`         | Toggle mute (works while locked)            |
| `XF86AudioMicMute`      | Toggle microphone mute (works while locked) |
| `XF86MonBrightnessUp`   | Brightness up (works while locked)          |
| `XF86MonBrightnessDown` | Brightness down (works while locked)        |

### With `--extras`

| Binding | Action                                                                    |
| ------- | ------------------------------------------------------------------------- |
| `Mod+Y` | Terminal file manager (`yazi` in `alacritty`)                             |
| `Mod+Z` | Editor (`zed`, launched via `zeditor`)                                    |
| `Mod+G` | Git TUI (`ziggity` in `alacritty`, in the latest repo under `~/Projects`) |
| `Mod+N` | Notes (`obsidian`)                                                        |
| `Mod+B` | Browser (`brave`)                                                         |

## Window management

| Binding                                                         | Action                                                    |
| --------------------------------------------------------------- | --------------------------------------------------------- |
| `Mod+O`                                                         | Workspace overview                                        |
| `Mod+Q`                                                         | Close window                                              |
| `Mod+Left/Down/Up/Right` or `Mod+H/J/K/L`                       | Focus column / window                                     |
| `Mod+Ctrl+Left/Down/Up/Right` or `Mod+Ctrl+H/J/K/L`             | Move column / window                                      |
| `Mod+Home` / `Mod+End`                                          | Focus first / last column                                 |
| `Mod+Ctrl+Home` / `Mod+Ctrl+End`                                | Move column to first / last                               |
| `Mod+Shift+Left/Down/Up/Right` or `Mod+Shift+H/J/K`             | Focus monitor left / down / up / right                    |
| `Mod+Shift+Ctrl+Left/Down/Up/Right` or `Mod+Shift+Ctrl+H/J/K/L` | Move column to monitor left / down / up / right           |
| `Mod+Space`                                                     | Toggle floating window                                    |
| `Mod+Shift+V`                                                   | Switch focus between floating and tiling                  |
| `Mod+F` / `Mod+Shift+F`                                         | Maximize column / fullscreen window                       |
| `Mod+M`                                                         | Maximize window to edges                                  |
| `Mod+Ctrl+F`                                                    | Expand column to available width                          |
| `Mod+C` / `Mod+Ctrl+C`                                          | Center column / center visible columns                    |
| `Mod+R` / `Mod+Shift+R`                                         | Cycle column widths forward / back                        |
| `Mod+Ctrl+Shift+R` / `Mod+Ctrl+R`                               | Cycle window height / reset window height                 |
| `Mod+Minus` / `Mod+Equal`                                       | Column width -10% / +10%                                  |
| `Mod+Shift+Minus` / `Mod+Shift+Equal`                           | Window height -10% / +10%                                 |
| `Mod+BracketLeft` / `Mod+BracketRight`                          | Consume or expel window left / right (to adjacent column) |
| `Mod+Comma` / `Mod+Period`                                      | Consume window into column / expel window from column     |

## Workspaces and monitors

| Binding                                                                      | Action                             |
| ---------------------------------------------------------------------------- | ---------------------------------- |
| `Mod+1..9`                                                                   | Focus workspace 1..9               |
| `Mod+Ctrl+1..9`                                                              | Move column to workspace 1..9      |
| `Mod+Page_Down` / `Mod+Page_Up` or `Mod+U` / `Mod+I`                         | Focus workspace down / up          |
| `Mod+Ctrl+Page_Down` / `Mod+Ctrl+Page_Up` or `Mod+Ctrl+U` / `Mod+Ctrl+I`     | Move column to workspace down / up |
| `Mod+Shift+Page_Down` / `Mod+Shift+Page_Up` or `Mod+Shift+U` / `Mod+Shift+I` | Move workspace down / up           |
| `Mod+WheelScrollDown` / `Mod+WheelScrollUp`                                  | Focus workspace down / up          |
| `Mod+Ctrl+WheelScrollDown` / `Mod+Ctrl+WheelScrollUp`                        | Move column to workspace down / up |
| `Mod+WheelScrollLeft` / `Mod+WheelScrollRight`                               | Focus column left / right          |
| `Mod+Ctrl+WheelScrollLeft` / `Mod+Ctrl+WheelScrollRight`                     | Move column left / right           |
| `Mod+Shift+WheelScrollDown` / `Mod+Shift+WheelScrollUp`                      | Focus column right / left          |
| `Mod+Ctrl+Shift+WheelScrollDown` / `Mod+Ctrl+Shift+WheelScrollUp`            | Move column right / left           |

## Notes

The default editor is Micro (`/usr/bin/micro` on Arch), exported as `EDITOR`
and `VISUAL`. `Mod+E` opens Nautilus (which arrives as a dependency of
`xdg-desktop-portal-gnome`). With `--extras`, `Mod+Y` opens Yazi in a
terminal, `Mod+Z` opens Zed (its binary is `zeditor`, not `zed`), `Mod+G`
opens Ziggity, `Mod+N` opens Obsidian, and `Mod+B` opens Brave. Those
bindings are preserved if `install.sh` is later re-run without `--extras`.
Ziggity is a
terminal Git UI that has to run inside a repository, so it starts in the most
recently used repo under `~/Projects` (falling back to `$HOME` when there is
none).
`wl-clipboard` is installed for Wayland clipboard integration in Yazi and
other CLI tools.
