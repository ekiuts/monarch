// WallpaperPopup.qml
// Monarch-native: the single-wallpaper picker. Lists the images in
// ~/Pictures/wallpapers/ (newest first), and click applies the pick through
// WallpaperService — which owns persistence, the awww fade and the toast.
// Same popup idiom as the other pickers.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs
import qs.wallpaper

PanelWindow {
    id: panel

    required property var modelData
    required property bool open
    signal closeRequested

    screen: modelData

    // [{ name, path }] — populated on open.
    property var images: []
    property int selectedIndex: 0

    function moveSelection(delta) {
        const count = panel.images.length;
        if (count === 0)
            return;
        const next = panel.selectedIndex + delta;
        panel.selectedIndex = Math.max(0, Math.min(count - 1, next));
    }

    function applySelected() {
        const count = panel.images.length;
        if (count === 0)
            return;
        const i = Math.max(0, Math.min(count - 1, panel.selectedIndex));
        WallpaperService.setWallpaper(panel.images[i].path);
        panel.closeRequested();
    }

    readonly property string wallpaperDir: Quickshell.env("HOME") + "/Pictures/wallpapers"

    visible: open || hideHold.running
    Timer {
        id: hideHold
        interval: 180
        repeat: false
    }

    onOpenChanged: {
        if (open) {
            hideHold.stop();
            panel.selectedIndex = 0;
            // ls -1 with mtime sort, newest first: freshly added wallpapers
            // sit at the top.
            listProc.command = ["sh", "-c", "find \"$1\" -maxdepth 1 -type f " + "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' " + "-o -iname '*.webp' \\) " + "-printf '%T@\\t%f\\n' 2>/dev/null | sort -rn | cut -f2-", "sh", wallpaperDir];
            listProc.running = false;
            listProc.running = true;
            Qt.callLater(() => focusScope.forceActiveFocus());
        } else {
            hideHold.restart();
        }
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                const lines = (text || "").split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const name = lines[i].trim();
                    if (!name)
                        continue;
                    out.push({
                        name: name,
                        path: panel.wallpaperDir + "/" + name
                    });
                }
                panel.images = out;
                if (panel.selectedIndex >= out.length)
                    panel.selectedIndex = out.length > 0 ? out.length - 1 : 0;
            }
        }
    }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: true

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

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
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    panel.closeRequested();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    panel.moveSelection(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down) {
                    panel.moveSelection(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageUp) {
                    panel.moveSelection(-5);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageDown) {
                    panel.moveSelection(5);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Home) {
                    panel.selectedIndex = 0;
                    event.accepted = true;
                } else if (event.key === Qt.Key_End) {
                    panel.selectedIndex = Math.max(0, panel.images.length - 1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    panel.applySelected();
                    event.accepted = true;
                }
            }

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
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 16
                        rightMargin: 16
                    }
                    spacing: 10

                    // ---- Header ----
                    // Item, not Row: right-side anchoring is illegal inside
                    // a Row.
                    Item {
                        width: parent.width
                        height: wpTitle.implicitHeight

                        Text {
                            id: wpTitle
                            text: "Wallpaper"
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.baseline: wpTitle.baseline
                            text: panel.images.length + " images"
                            color: Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    // ---- Image list ----
                    ListView {
                        id: imageList
                        width: parent.width
                        height: Math.min(contentHeight, 240)
                        clip: true
                        spacing: 4
                        model: panel.images
                        interactive: true
                        boundsBehavior: Flickable.StopAtBounds

                        // Keep the keyboard selection in view as it moves.
                        currentIndex: panel.selectedIndex
                        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                        Binding {
                            target: imageList
                            property: "currentIndex"
                            value: panel.selectedIndex
                        }

                        delegate: Rectangle {
                            id: wpRow
                            required property var modelData
                            required property int index
                            readonly property bool isSelected: index === panel.selectedIndex
                            width: ListView.view.width
                            height: 38
                            radius: Theme.radiusSmall
                            color: isSelected ? Theme.surfaceHi : (wpMa.containsMouse ? Theme.surface : "transparent")
                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.animFast
                                }
                            }

                            // Selected accent stripe on the left edge.
                            Rectangle {
                                visible: wpRow.isSelected
                                anchors {
                                    left: parent.left
                                    top: parent.top
                                    bottom: parent.bottom
                                    leftMargin: 1
                                    topMargin: 3
                                    bottomMargin: 3
                                }
                                width: 2
                                radius: 1
                                color: Theme.accent
                            }

                            // Item, not Row — see the header note.
                            Item {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: 10
                                    rightMargin: 10
                                }
                                height: 24

                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    // nf-md-image
                                    text: Glyphs.image
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                }

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 30
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 30
                                    text: wpRow.modelData.name
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: wpMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    panel.selectedIndex = wpRow.index;
                                    panel.applySelected();
                                }
                            }
                        }
                    }

                    // ---- Empty state ----
                    Text {
                        visible: panel.images.length === 0
                        width: parent.width
                        text: "No images found in ~/Pictures/wallpapers/. " + "Drop wallpapers there and press Mod+P again."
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
