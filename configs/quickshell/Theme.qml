pragma Singleton

// Theme.qml
// Monarch glass tokens for the Quickshell modules.

import QtQuick
import Quickshell

Singleton {
    // ---- Backgrounds ----
    // bg matches niri's layout background, so the lock screen's
    // no-wallpaper fallback is the same shade the desktop uses.
    readonly property color bg: "#161b22"
    readonly property color surface: "#1e222b"      // mild elevation / hover
    readonly property color surfaceHi: "#262d38"    // pressed / pinned state

    // ---- Lines ----
    readonly property color border: "#30363d"       // card and panel outlines

    // ---- Text ----
    readonly property color text: "#e8edf5"         // bar textMain
    readonly property color textDim: "#9aa4b2"      // secondary text
    readonly property color textMuted: "#6e7681"    // very subtle (timestamps)
    readonly property color accent: "#8bd5ff"       // bar accent

    // ---- Error (lock-screen auth failures) ----
    readonly property color error: "#ff5050"        // borders, strokes
    readonly property color errorBright: "#ff7070"  // text on dark backgrounds

    // ---- Geometry ----
    readonly property int barHeight: 48             // bar PanelWindow height
    readonly property int radius: 14                // bar pill radius
    readonly property int radiusSmall: 8            // bar widget radius

    // ---- Animations ----
    readonly property int animFast: 100
    readonly property int animMed: 140

    // ---- Fonts ----
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // ---- Font sizes ----
    readonly property int fontSizeSmall: 11
    readonly property int fontSizeNormal: 13
    readonly property int fontSizeLarge: 15
    readonly property int fontSizeXL: 17
}
