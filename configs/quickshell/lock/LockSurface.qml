// LockSurface.qml
//   - the background reads Monarch's in-shell WallpaperService
//     (qs.wallpaper), which owns the selected wallpaper state, instead of
//     upstream's WallpaperService
//   - palette and typography come from Monarch's glass tokens (Theme.qml)
//
// Per-screen lock UI: blurred wallpaper background + centered clock,
// date and password input. Quickshell instantiates one per ShellScreen
// via the surface Component in Lock.qml.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs
import qs.lock
import qs.wallpaper

WlSessionLockSurface {
    id: surface

    // Solid-black fallback for the brief moment before the Image actually
    // lays out — guards against transparent flicker (per Quickshell docs:
    // transparent WlSessionLockSurface backgrounds are buggy).
    color: "black"

    // Wallpaper URL comes from the in-shell WallpaperService; an unset or
    // missing image leaves the Image in the Error state, and the solid
    // Theme.bg fallback below shows instead — the same #161b22 the desktop
    // background uses, so a wallpaper-less machine looks unchanged.
    readonly property string wallpaperUrl: WallpaperService.wallpaperUrl

    // Live ticking clock for the centered display.
    //
    // We deliberately use a plain Timer + `new Date()` instead of
    // Quickshell's SystemClock here. SystemClock's internal timer is
    // monotonic-clock based and doesn't recover cleanly from system
    // suspend: with `precision: Minutes`, the displayed `date` property
    // gets stuck at the pre-suspend value and only refreshes when the
    // surface is rebuilt (i.e. via lock-unlock-relock). On a lock screen
    // this is exactly the wrong place to have a stale clock.
    //
    // `new Date()` always reads the system clock fresh, so the next 1 s
    // tick after wake repaints with the correct time. The 1 s cadence
    // costs nothing visually because Text bindings only re-render when
    // the formatted string actually changes (i.e. once per minute).
    // See gotcha 64 in quickshell-bar's docs/QUICKSHELL_REFERENCE.md.
    property var now: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: surface.now = new Date()
    }

    // ---- Background: wallpaper + blur + darkening overlay ----

    Image {
        id: wallpaper
        anchors.fill: parent
        source: surface.wallpaperUrl
        // Missing wallpaper → Image.Error → the solid fallback below shows.
        visible: wallpaper.status === Image.Ready
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        // Downscale at decode time so a 4K JPEG doesn't keep its full pixel
        // buffer in memory just to be blurred for a small screen.
        sourceSize.width: surface.width
        sourceSize.height: surface.height

        // MultiEffect requires the source item to be layered (rendered to an
        // offscreen FBO) before the shader can sample it.
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1.0          // 0..1 normalized strength
            blurMax: 64        // max kernel radius in px
            blurMultiplier: 1.0
        }
    }

    // Solid background if no wallpaper resolved (no user image yet).
    Rectangle {
        anchors.fill: parent
        visible: !wallpaper.visible
        color: Theme.bg
    }

    // Darkening overlay — pushes contrast for the centered text without
    // hiding the wallpaper entirely.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: 0.45
    }

    // ---- Centered content ----
    //
    // Centered Column laid out top-to-bottom:
    //   1. Clock cluster (HH : MM split into 3 Texts; colon dimmed for
    //      visual rhythm; whole cluster drop-shadowed for depth).
    //   2. Date.
    //   3. Glassy panel: password input + status text.

    Column {
        anchors.centerIn: parent
        spacing: 16

        // ---- Clock cluster ----
        //
        // Wrapped in an Item with explicit size so MultiEffect can layer it
        // and the drop shadow has a fixed bounding box. The Texts share the
        // shell-wide mono typeface (JetBrainsMono via Theme.fontMono).
        Item {
            id: clockBox
            anchors.horizontalCenter: parent.horizontalCenter
            width: clockRow.width
            height: clockRow.height

            Row {
                id: clockRow
                spacing: 0

                Text {
                    text: Qt.formatDateTime(surface.now, "HH")
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: 144
                }
                Text {
                    text: ":"
                    color: Theme.text
                    opacity: 0.35
                    font.family: Theme.fontMono
                    font.pixelSize: 144
                }
                Text {
                    text: Qt.formatDateTime(surface.now, "mm")
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: 144
                }
            }

            // Drop shadow under the whole HH:MM cluster. Adds depth on busy
            // wallpapers without darkening the text itself.
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#000000"
                shadowVerticalOffset: 4
                shadowHorizontalOffset: 0
                shadowBlur: 1.0
                shadowOpacity: 0.45
            }
        }

        // ---- Date ----
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(surface.now, "dddd · MMMM d")
            color: Theme.text
            opacity: 0.85
            font.family: Theme.fontMono
            font.pixelSize: 18
            font.letterSpacing: 0.5
        }

        // ---- Glassy panel: input + status ----
        //
        // Same glass treatment as the bar pill in shell.qml: dark
        // translucent fill with a light border. The darker input rectangle
        // inside provides contrast for the password bullets. 360 px wide.
        Rectangle {
            id: inputCard
            anchors.horizontalCenter: parent.horizontalCenter
            width: 360
            height: inputCol.height + 32     // 16 px top + bottom padding
            radius: Theme.radius
            color: Qt.rgba(0.10, 0.12, 0.16, 0.38)
            border.color: Qt.rgba(1, 1, 1, 0.18)
            border.width: 1

            Column {
                id: inputCol
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 16
                    rightMargin: 16
                }
                spacing: 10

                // Password input box. Dims while PAM is validating so the
                // user can clearly see input was received and no further
                // typing registers until validation finishes.
                Rectangle {
                    id: pwBox
                    width: parent.width
                    height: 40
                    radius: Theme.radiusSmall
                    color: Qt.rgba(0, 0, 0, 0.45)

                    opacity: LockService.pamChecking ? 0.45 : 1.0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.animFast
                        }
                    }

                    // Border: red while there's an active error message,
                    // light while focused, otherwise a dim border tone.
                    border.width: 1
                    border.color: LockService.pamError.length > 0 ? Theme.error : (passField.activeFocus ? Theme.text : Qt.rgba(1, 1, 1, 0.20))
                    Behavior on border.color {
                        ColorAnimation {
                            duration: Theme.animFast
                        }
                    }

                    TextInput {
                        id: passField
                        anchors {
                            fill: parent
                            leftMargin: 14
                            rightMargin: 14
                        }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeXL
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        selectByMouse: false
                        clip: true
                        readOnly: LockService.pamChecking || LockService.inputBlocked
                        Component.onCompleted: forceActiveFocus()

                        Keys.onPressed: event => {
                            // A password is typed, never held. Dropping
                            // auto-repeat costs nothing and means a key held
                            // down -- to wake a dark screen, say -- adds at
                            // most one character instead of 30 a second. This
                            // also stops the settle window in LockService
                            // from having to be tuned against how long a
                            // panel takes to physically light up.
                            if (event.isAutoRepeat) {
                                event.accepted = true;
                                return;
                            }
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                if (!LockService.pamChecking && passField.text.length > 0) {
                                    LockService.respond(passField.text);
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                if (!LockService.pamChecking)
                                    passField.text = "";
                                event.accepted = true;
                            }
                        }
                    }
                }

                // Status line — error in red if present (persists across the
                // PAM auto-restart until the user attempts a new password),
                // else the current PAM prompt ("Password:") or "Locked".
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: LockService.pamError.length > 0 ? LockService.pamError : (LockService.pamMessage || "Locked")
                    color: LockService.pamError.length > 0 ? Theme.errorBright : Theme.text
                    opacity: LockService.pamError.length > 0 ? 1.0 : 0.7
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeNormal
                }
            }
        }
    }

    // ---- Lifecycle wiring ----
    Connections {
        target: LockService

        // Refocus the input on lock open (covers wake-from-suspend etc.).
        // The compositor will route keys to whichever surface actually
        // holds keyboard focus among the multi-monitor surfaces.
        function onLockedChanged() {
            if (LockService.locked) {
                // Defensive: surfaces are destroyed on unlock, so this should
                // already be empty. Not worth depending on that for something
                // that would silently carry a password between lock sessions.
                passField.text = "";
                Qt.callLater(() => passField.forceActiveFocus());
            }
        }

        // Screens came back. Anything collected while they were dark was
        // typed blind, so drop it rather than making the user notice a field
        // full of bullets and clear it by hand.
        function onInputBlockedChanged() {
            if (!LockService.inputBlocked) {
                passField.text = "";
                Qt.callLater(() => passField.forceActiveFocus());
            }
        }

        // PAM rejected the attempt — clear the failed password from the
        // field so the user can immediately type a fresh one. (On success
        // the surface goes away when locked drops to false, so no clear
        // needed there.)
        function onPamErrorChanged() {
            if (LockService.pamError.length > 0) {
                passField.text = "";
                Qt.callLater(() => passField.forceActiveFocus());
            }
        }
    }
}
