// AudioPopup.qml
// Monarch-native audio output picker, in the shared picker idiom.
// Lists PipeWire sinks; click a row to make it the preferred/default output.
// Shows a volume slider for the active output and a footer button for
// pavucontrol (per-app mixing, output profiles, moving active streams).

import QtQuick
import QtQuick.Effects
import Quickshell
import qs
import qs.audio

PanelWindow {
    id: panel

    required property var modelData
    required property bool open
    signal closeRequested

    screen: modelData

    visible: open || hideHold.running
    Timer { id: hideHold; interval: 180; repeat: false }

    onOpenChanged: {
        if (open) {
            hideHold.stop();
            Qt.callLater(() => focusScope.forceActiveFocus());
        } else {
            hideHold.restart();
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
                        height: audioTitle.implicitHeight

                        Text {
                            id: audioTitle
                            text: "Audio"
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.baseline: audioTitle.baseline
                            width: Math.min(implicitWidth, parent.width - 100)
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                            text: AudioService.defaultSink
                                ? AudioService.displayName(AudioService.defaultSink) : "no output"
                            color: Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    // ---- Active output volume slider ----
                    Column {
                        visible: !!AudioService.defaultSink && !!AudioService.defaultSink.audio
                        width: parent.width
                        spacing: 6

                        Item {
                            width: parent.width
                            height: volumeLabel.implicitHeight

                            Text {
                                id: volumeLabel
                                anchors.left: parent.left
                                text: "Output volume"
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeNormal
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.baseline: volumeLabel.baseline
                                text: AudioService.isMuted(AudioService.defaultSink)
                                    ? "Muted"
                                    : AudioService.volumePercent(AudioService.defaultSink) + "%"
                                color: AudioService.isMuted(AudioService.defaultSink)
                                    ? Theme.textMuted : Theme.textDim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        Item {
                            id: volumeTrack
                            width: parent.width
                            height: 22

                            Rectangle {
                                id: volumeTrackBg
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 8
                                radius: 4
                                color: Qt.rgba(1, 1, 1, 0.14)

                                Rectangle {
                                    width: volumeTrackBg.width
                                        * AudioService.volumePercent(AudioService.defaultSink) / 100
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
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor

                                function setFromX(x) {
                                    const pct = Math.max(0, Math.min(100,
                                        Math.round(x / volumeTrack.width * 100)));
                                    AudioService.setVolumePercent(
                                        AudioService.defaultSink, pct);
                                }

                                onPressed: mouse => setFromX(mouse.x)
                                onPositionChanged: mouse => {
                                    if (pressed) setFromX(mouse.x);
                                }
                            }
                        }
                    }

                    // ---- Output rows ----
                    Text {
                        visible: !AudioService.hasOutputs
                        width: parent.width
                        text: "No audio outputs found."
                        color: Theme.textMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }

                    Repeater {
                        model: AudioService.outputs

                        delegate: Rectangle {
                            id: outputRow
                            required property var modelData
                            required property int index
                            readonly property bool isDefault: AudioService.isDefault(modelData)
                            width: parent.width
                            height: 44
                            radius: Theme.radiusSmall
                            color: rowMa.containsMouse
                                ? Theme.surface
                                : (isDefault ? Qt.rgba(0.55, 0.84, 1, 0.08) : "transparent")

                            Item {
                                anchors {
                                    fill: parent
                                    leftMargin: 10; rightMargin: 10
                                }

                                Text {
                                    id: outputIcon
                                    anchors {
                                        left: parent.left
                                        verticalCenter: parent.verticalCenter
                                    }
                                    width: 18
                                    text: outputRow.isDefault ? Glyphs.check : Glyphs.volumeHigh
                                    color: outputRow.isDefault ? Theme.accent : Theme.textMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                }

                                Text {
                                    anchors {
                                        left: outputIcon.right
                                        leftMargin: 8
                                        right: metaText.left
                                        rightMargin: 10
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: AudioService.displayName(outputRow.modelData)
                                    color: outputRow.isDefault ? Theme.text : Theme.textDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                    elide: Text.ElideRight
                                }

                                Text {
                                    id: metaText
                                    anchors {
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: AudioService.isMuted(outputRow.modelData)
                                        ? "Muted"
                                        : AudioService.volumePercent(outputRow.modelData) + "%"
                                    color: Theme.textDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }

                            MouseArea {
                                id: rowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    AudioService.setDefaultSink(outputRow.modelData);
                                    panel.closeRequested();
                                }
                            }
                        }
                    }

                    // ---- Footer ----
                    // Item, not Row — see the header note.
                    Item {
                        width: parent.width
                        height: advancedBtn.height

                        Text {
                            anchors.left: parent.left
                            anchors.baseline: advancedBtnText.baseline
                            text: "click an output to switch"
                            color: Theme.textMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Rectangle {
                            id: advancedBtn
                            anchors.right: parent.right
                            width: advancedBtnText.implicitWidth + 20
                            height: 28
                            radius: Theme.radiusSmall
                            color: advancedMa.containsMouse ? Theme.surface : "transparent"
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                id: advancedBtnText
                                anchors.centerIn: parent
                                text: "Advanced (pavucontrol)…"
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            MouseArea {
                                id: advancedMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Quickshell.execDetached(["pavucontrol"]);
                                    panel.closeRequested();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
