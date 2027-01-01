pragma Singleton

// WallpaperService.qml
// Monarch-native: the single source of truth for the desktop wallpaper.
// Persists the selected image in Quickshell's per-shell state directory,
// applies it through awww, and feeds the lock screen its background URL.
//
// The installer no longer creates ~/.config/niri/wallpaper.jpg; if an old
// symlink from an earlier Monarch install exists, it is used once to seed
// the persisted state and then removed.
//
// Public surface:
//   currentPath: string              selected image path (or default candidate)
//   wallpaperUrl: string             file URL for QML Image sources
//   bootstrap()                      called once from shell.qml at startup
//   setWallpaper(path)               persist, apply through awww, notify

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    function _fileUrl(path) {
        if (!path)
            return "";
        const parts = String(path).split("/");
        for (let i = 0; i < parts.length; i++)
            parts[i] = encodeURIComponent(parts[i]);
        return "file://" + parts.join("/");
    }

    function _baseName(path) {
        const s = String(path).replace(/\/+$/, "");
        const i = s.lastIndexOf("/");
        return i >= 0 ? s.slice(i + 1) : s;
    }

    readonly property string legacyLink: Quickshell.env("HOME") + "/.config/niri/wallpaper.jpg"
    readonly property string defaultPath: Quickshell.env("HOME") + "/Pictures/wallpapers/wallpaper.jpg"

    property string currentPath: ""
    readonly property string wallpaperUrl: _fileUrl(currentPath)

    property bool _booted: false
    property bool _resolved: false
    property bool _startupApplied: false

    function bootstrap() {
        if (root._booted)
            return;
        root._booted = true;
        root._applyIfReady();
    }

    function _resolve(path, persist) {
        root.currentPath = path || root.defaultPath;
        root._resolved = true;
        if (persist)
            root._saveState();
        root._removeLegacyLink();
        root._applyIfReady();
    }

    function _applyIfReady() {
        if (!root._booted || !root._resolved || root._startupApplied)
            return;
        if (!root.currentPath)
            return;
        root._startupApplied = true;
        root._apply(root.currentPath);
    }

    function _apply(path) {
        if (!path)
            return;
        applyProc.command = ["sh", "-c", 'for i in $(seq 1 50); do awww query >/dev/null 2>&1 && break; sleep 0.1; done; [ -f "$1" ] && awww img "$1" --transition-type fade --transition-duration 2', "sh", String(path)];
        applyProc.running = false;
        applyProc.running = true;
    }

    function _saveState() {
        try {
            stateFile.setText(JSON.stringify({
                path: root.currentPath
            }));
        } catch (e) {
            console.warn("[WallpaperService] state save error:", e);
        }
    }

    function _removeLegacyLink() {
        Quickshell.execDetached(["sh", "-c", 'if [ -L "$1" ]; then rm -f "$1"; fi', "sh", root.legacyLink]);
    }

    function _tryLegacy() {
        legacyProc.running = false;
        legacyProc.running = true;
    }

    function setWallpaper(path) {
        if (!path)
            return;
        root.currentPath = String(path);
        root._resolved = true;
        root._startupApplied = true;
        root._saveState();
        root._apply(root.currentPath);
        Quickshell.execDetached(["notify-send", "-a", "Wallpaper", "-i", "preferences-desktop-wallpaper", "-t", "2000", "Wallpaper", "Set to " + root._baseName(root.currentPath)]);
    }

    FileView {
        id: stateFile
        path: Quickshell.statePath("wallpaper.json")
        watchChanges: false
        printErrors: false
        onLoaded: {
            let path = "";
            try {
                const data = JSON.parse(stateFile.text() || "{}");
                if (data && typeof data.path === "string")
                    path = data.path;
            } catch (e) {
                console.warn("[WallpaperService] state parse error:", e);
            }
            if (path.length > 0) {
                root._resolve(path);
            } else {
                root._tryLegacy();
            }
        }
        onLoadFailed: function (err) {
            // First run (or unreadable state): try the old symlink, then
            // fall back to the default wallpaper candidate.
            root._tryLegacy();
        }
    }

    Process {
        id: legacyProc
        running: false
        command: ["sh", "-c", 'if [ -e "$1" ]; then readlink -f "$1"; fi', "sh", root.legacyLink]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = (text || "").trim();
                if (p.length > 0)
                    root._resolve(p, true);
                else
                    root._resolve(root.defaultPath, false);
            }
        }
    }

    Process {
        id: applyProc
        running: false
    }
}
