// BrightnessPopup.qml
// Brightness slider popup, in the shared picker idiom.
// One row per controllable display (laptop backlight, or DDC/CI monitors
// via ddcutil). The slider shows a live target while dragging and applies
// the write on release — ddcutil round trips take about a second, so
// writes must stay sparse. Values re-read when the popup opens.

import QtQuick
import QtQuick.Effects
import Quickshell
import qs
import qs.brightness

PanelWindow {
    id: panel

    required property var modelData
    required property bool open
    signal closeRequested()

    screen: modelData

    visible: open || hideHold.running
    Timer { id: hideHold; interval: 180; repeat: false }

    onOpenChanged: {
        if (open) {
            hideHold.stop()
            // Re-read on open: the monitor's OSD can change brightness
            // under us, and reads only happen here and on bootstrap.
            BrightnessService.refresh()
            Qt.callLater(() => focusScope.forceActiveFocus())
        } else {
            hideHold.restart()
        }
    }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: true

    anchors { top: true; bottom: true; left: true; right: true }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)

        MouseArea {
            anchors.fill: parent
            onClicked: panel.closeRequested()
        }

        FocusScope {
            id: focusScope
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: panel.closeRequested()

            Item {
                id: card
                anchors.centerIn: parent
                width: 420
                height: Math.min(parent.height - 80, column.implicitHeight + 32)

                Rectangle {
                    id: cardBg
                    anchors.fill: parent
                    color: Theme.bg
                    radius: Theme.radius
                    border.width: 1
                    border.color: Theme.border

                    layer.enabled: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.rgba(0, 0, 0, 0.45)
                        shadowBlur: 0.6
                        shadowVerticalOffset: 4
                    }
                }

                Column {
                    id: column
                    anchors {
                        left: parent.left; right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 16; rightMargin: 16
                    }
                    spacing: 12

                    // ---- Header ----
                    // Item, not Row: right-side anchoring is illegal inside
                    // a Row (children of Row position on the x axis only).
                    Item {
                        width: parent.width
                        height: brightTitle.implicitHeight

                        Text {
                            id: brightTitle
                            text: "Brightness"
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.baseline: brightTitle.baseline
                            text: BrightnessService.controlAvailable
                                ? BrightnessService.level + "%" : "no control"
                            color: Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    // ---- Slider rows ----
                    Repeater {
                        model: BrightnessService.displays

                        delegate: Column {
                            id: sliderRow
                            required property var modelData
                            required property int index
                            width: parent.width
                            spacing: 6

                            // The drag target: local while the pointer is
                            // down, synced to the display otherwise. The
                            // write happens on release.
                            property int target: Math.round(
                                modelData.value * 100 / Math.max(1, modelData.max))

                            // Label row — Item, not Row (see header note).
                            Item {
                                width: parent.width
                                height: rowLabel.implicitHeight

                                Text {
                                    id: rowLabel
                                    anchors.left: parent.left
                                    text: sliderRow.modelData.name
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                    elide: Text.ElideRight
                                    width: parent.width - 48
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.baseline: rowLabel.baseline
                                    text: sliderRow.target + "%"
                                    color: Theme.textDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }

                            // Track: click or drag to set; fill follows the
                            // target while the pointer is down.
                            Item {
                                id: track
                                width: parent.width
                                height: 22

                                Rectangle {
                                    id: trackBg
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 8
                                    radius: 4
                                    color: Qt.rgba(1, 1, 1, 0.14)

                                    Rectangle {
                                        width: trackBg.width * sliderRow.target / 100
                                        height: parent.height
                                        radius: 4
                                        color: Theme.accent
                                        Behavior on width {
                                            NumberAnimation {
                                                duration: Theme.animFast
                                                easing.type: Easing.OutCubic
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: trackMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor

                                    function setFromX(x) {
                                        const pct = Math.max(0, Math.min(100,
                                            Math.round(x / track.width * 100)))
                                        sliderRow.target = pct
                                    }

                                    onPressed: mouse => setFromX(mouse.x)
                                    onPositionChanged: mouse => {
                                        if (pressed) setFromX(mouse.x)
                                    }
                                    onReleased: {
                                        BrightnessService.setDisplayLevel(
                                            sliderRow.index, sliderRow.target)
                                    }
                                }
                            }
                        }
                    }

                    // ---- Empty state ----
                    Text {
                        visible: !BrightnessService.controlAvailable
                        width: parent.width
                        text: "No brightness control found. Laptops expose a backlight; desktops need a DDC/CI-capable monitor (enable it in the monitor's OSD) plus ddcutil and i2c access — see the Monarch troubleshooting docs."
                        color: Theme.textMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
