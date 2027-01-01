// NotificationCenter.qml
// In-shell notification center popup in the shared picker idiom. Opened by
// clicking the bar bell. Renders the persisted notification history newest
// first, with a Do-not-disturb toggle and Clear all.
//
// History entries are the compact action-free snapshots stored by
// NotificationService (ts, appName, appIcon, summary, body, urgency), so
// rows can be reviewed/removed but cannot replay notification actions.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs
import qs.notifications

PanelWindow {
    id: panel

    required property var modelData
    required property bool open
    signal closeRequested()

    screen: modelData

    // Newest first, with each row carrying its original history index so
    // the per-row remove button can splice the right entry.
    readonly property var entries: {
        const history = NotificationService.history || [];
        const out = [];
        for (let i = history.length - 1; i >= 0; i--) {
            if (history[i])
                out.push({ entry: history[i], historyIndex: i });
        }
        return out;
    }

    readonly property int maxListHeight: 380

    function clearAll() {
        NotificationService.clearAll();
        NotificationService.clearHistory();
    }

    visible: open || hideHold.running
    Timer {
        id: hideHold
        interval: 180
        repeat: false
    }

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
            Keys.onEscapePressed: panel.closeRequested()

            Item {
                id: card
                anchors.centerIn: parent
                width: 460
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

                // Swallow clicks inside the card so they do not reach the
                // backdrop MouseArea and close the popup.
                MouseArea {
                    anchors.fill: parent
                }

                Column {
                    id: column
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        leftMargin: 16
                        rightMargin: 16
                        topMargin: 16
                    }
                    spacing: 12

                    // ---- Header: title + DND toggle + Clear all ----
                    Item {
                        width: parent.width
                        height: Math.max(titleText.implicitHeight, headerActions.height)

                        Text {
                            id: titleText
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Notifications"
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }

                        Row {
                            id: headerActions
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            // Do-not-disturb toggle. Active state is also
                            // mirrored by the bar bell glyph.
                            Rectangle {
                                id: dndButton
                                width: dndRow.implicitWidth + 16
                                height: 26
                                radius: Theme.radiusSmall
                                color: NotificationService.dndEnabled
                                    ? Qt.rgba(0x8b / 255, 0xd5 / 255, 1.0, 0.18)
                                    : (dndMouse.containsMouse ? Theme.surfaceHi : "transparent")
                                border.width: 1
                                border.color: NotificationService.dndEnabled ? Theme.accent : Theme.border

                                Row {
                                    id: dndRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Text {
                                        text: NotificationService.dndEnabled
                                            ? Glyphs.bellOff
                                            : Glyphs.bell
                                        color: NotificationService.dndEnabled ? Theme.accent : Theme.textDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: 12
                                    }

                                    Text {
                                        text: "Do not disturb"
                                        color: NotificationService.dndEnabled ? Theme.accent : Theme.textDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                    }
                                }

                                MouseArea {
                                    id: dndMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NotificationService.toggleDnd()
                                }
                            }

                            // Clear all: drops live notifications/popups and
                            // empties the persisted history.
                            Rectangle {
                                id: clearButton
                                width: clearLabel.implicitWidth + 16
                                height: 26
                                radius: Theme.radiusSmall
                                opacity: panel.entries.length > 0 ? 1.0 : 0.4
                                color: clearMouse.containsMouse && panel.entries.length > 0
                                    ? Theme.surfaceHi : "transparent"
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    id: clearLabel
                                    anchors.centerIn: parent
                                    text: "Clear all"
                                    color: Theme.textDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                MouseArea {
                                    id: clearMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: panel.entries.length > 0
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.clearAll()
                                }
                            }
                        }
                    }

                    // ---- Scrollable history ----
                    ListView {
                        id: listView
                        width: parent.width
                        height: panel.entries.length === 0
                            ? 72
                            : Math.min(panel.maxListHeight, Math.max(60, contentHeight))
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        spacing: 8
                        model: panel.entries

                        delegate: Rectangle {
                            id: entryCard
                            required property var modelData

                            readonly property var entry: modelData.entry
                            readonly property bool critical: entry.urgency === "critical"
                            readonly property string iconSrc: entry.appIcon
                                ? Quickshell.iconPath(entry.appIcon, true)
                                : ""

                            width: listView.width
                            height: entryColumn.implicitHeight + 20
                            radius: Theme.radiusSmall
                            color: Theme.surface
                            border.width: 1
                            border.color: Theme.border

                            // Critical urgency stripe, same cue as popups.
                            Rectangle {
                                visible: entryCard.critical
                                anchors {
                                    left: parent.left
                                    top: parent.top
                                    bottom: parent.bottom
                                    margins: 1
                                }
                                width: 3
                                radius: 1
                                color: Theme.accent
                            }

                            Column {
                                id: entryColumn
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    leftMargin: entryCard.critical ? 12 : 10
                                    rightMargin: 10
                                    topMargin: 10
                                }
                                spacing: 4

                                // Header: app icon + name + relative time + ×
                                Item {
                                    width: parent.width
                                    height: 16

                                    Item {
                                        id: appIcon
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: entryCard.iconSrc !== "" ? 14 : 0
                                        height: 14
                                        visible: entryCard.iconSrc !== ""

                                        IconImage {
                                            anchors.fill: parent
                                            implicitSize: 14
                                            source: entryCard.iconSrc
                                            asynchronous: true
                                        }
                                    }

                                    Text {
                                        id: timeLabel
                                        anchors.right: removeButton.left
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: NotificationService.relativeTimeFor(entryCard.entry.ts)
                                        color: Theme.textMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                    }

                                    Text {
                                        anchors {
                                            left: appIcon.right
                                            leftMargin: appIcon.width > 0 ? 6 : 0
                                            right: timeLabel.left
                                            rightMargin: 6
                                            verticalCenter: parent.verticalCenter
                                        }
                                        text: entryCard.entry.appName || "Notification"
                                        color: Theme.textDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        id: removeButton
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 16
                                        height: 16
                                        radius: 8
                                        color: removeMouse.containsMouse ? Theme.surfaceHi : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"
                                            color: Theme.text
                                            font.family: Theme.fontMono
                                            font.pixelSize: 12
                                            renderType: Text.NativeRendering
                                        }

                                        MouseArea {
                                            id: removeMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: NotificationService.removeHistoryEntry(
                                                entryCard.modelData.historyIndex)
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    visible: text.length > 0
                                    text: entryCard.entry.summary || ""
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                    font.bold: true
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    visible: text.length > 0
                                    text: entryCard.entry.body || ""
                                    color: Theme.textDim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                    textFormat: Text.RichText
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    onLinkActivated: link => Qt.openUrlExternally(link)
                                }
                            }
                        }
                    }

                    // ---- Empty state ----
                    Text {
                        visible: panel.entries.length === 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No notifications"
                        color: Theme.textMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }
    }
}
