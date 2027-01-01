// BluetoothPopup.qml
// Sections: CONNECTED / PAIRED / AVAILABLE, sorted by name. Rows act via
// always-visible buttons — Connect / Disconnect / Pair / Cancel, plus
// Forget with a click-again confirmation (a paired device is a stored
// bond; losing it means pairing again). Discovery is not automatic; the
// scan button toggles it.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs

PanelWindow {
    id: panel

    required property var modelData
    required property bool open
    signal closeRequested

    screen: modelData

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool adapterEnabled: adapter ? adapter.enabled : false
    readonly property bool scanning: adapter ? adapter.discovering : false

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
            // Discovery is expensive; never leave it running because the
            // popup was closed mid-scan.
            if (panel.adapter && panel.adapter.discovering)
                panel.adapter.discovering = false;
        }
    }

    // Group devices by state. Per-device flags read here DO re-trigger the
    // binding: QML registers dependencies per property read, so d.connected
    // tracks that device's property.
    readonly property var grouped: {
        const all = Bluetooth.devices.values;
        const connected = [];
        const paired = [];
        const discovered = [];
        for (let i = 0; i < all.length; i++) {
            const d = all[i];
            if (!d)
                continue;
            if (d.connected)
                connected.push(d);
            else if (d.paired || d.bonded)
                paired.push(d);
            else
                discovered.push(d);
        }
        const byName = (a, b) => {
            const an = (a.name || a.deviceName || a.address || "").toLowerCase();
            const bn = (b.name || b.deviceName || b.address || "").toLowerCase();
            return an < bn ? -1 : an > bn ? 1 : 0;
        };
        connected.sort(byName);
        paired.sort(byName);
        discovered.sort(byName);
        return {
            connected: connected,
            paired: paired,
            discovered: discovered
        };
    }

    readonly property int deviceCount: grouped.connected.length + grouped.paired.length + grouped.discovered.length

    readonly property bool anyConnected: grouped.connected.length > 0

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
                    // a Row (children of Row position on the x axis only).
                    Item {
                        width: parent.width
                        height: btTitle.implicitHeight

                        Text {
                            id: btTitle
                            text: "Bluetooth"
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.baseline: btTitle.baseline
                            text: !panel.adapter ? "no adapter" : panel.adapterEnabled ? panel.adapter.name : "off"
                            color: Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            elide: Text.ElideRight
                            width: 180
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    // ---- Adapter power toggle ----
                    Rectangle {
                        width: parent.width
                        height: 42
                        radius: Theme.radiusSmall
                        color: btPowerMa.containsMouse ? Theme.surface : "transparent"
                        visible: panel.adapter !== null

                        // Item, not Row — see the header note.
                        Item {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: 10
                                rightMargin: 10
                            }
                            height: 26

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Bluetooth"
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeNormal
                            }
                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 34
                                height: 18
                                radius: 9
                                color: panel.adapterEnabled ? Theme.accent : Theme.surfaceHi

                                Rectangle {
                                    x: panel.adapterEnabled ? parent.width - 16 : 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    radius: 7
                                    color: panel.adapterEnabled ? Theme.bg : Theme.textMuted
                                    Behavior on x {
                                        NumberAnimation {
                                            duration: Theme.animFast
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: btPowerMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!panel.adapter)
                                    return;
                                if (!panel.adapter.enabled) {
                                    // Quickshell refuses to power an
                                    // rfkill-blocked adapter and does not
                                    // expose the block state to QML, so
                                    // clear it unconditionally first —
                                    // idempotent, and /dev/rfkill is
                                    // user-writable in a systemd session
                                    // (uaccess). Power on once it lands.
                                    unblockProc.running = true;
                                } else {
                                    panel.adapter.enabled = false;
                                }
                            }
                        }
                    }

                    // rfkill clearer for the power toggle above. The enable
                    // write is delayed ~500ms after the unblock: writing it
                    // immediately races Quickshell's rfkill view (which
                    // still reports blocked) and logs a spurious "Cannot
                    // enable adapter" error even though the unblock landed.
                    Process {
                        id: unblockProc
                        command: ["rfkill", "unblock", "bluetooth"]
                        onExited: btEnableDelay.restart()
                    }

                    Timer {
                        id: btEnableDelay
                        interval: 500
                        repeat: false
                        onTriggered: if (panel.adapter)
                            panel.adapter.enabled = true
                    }

                    // ---- Scan toggle ----
                    Rectangle {
                        width: parent.width
                        height: 34
                        radius: Theme.radiusSmall
                        color: scanMa.containsMouse ? Theme.surface : "transparent"
                        visible: panel.adapterEnabled

                        Text {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                                leftMargin: 10
                                rightMargin: 10
                            }
                            text: panel.scanning ? "● scanning — click to stop" : "Scan for devices"
                            color: panel.scanning ? Theme.accent : Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        MouseArea {
                            id: scanMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (panel.adapter)
                                panel.adapter.discovering = !panel.adapter.discovering
                        }
                    }

                    // ---- Device sections ----
                    Flickable {
                        width: parent.width
                        height: panel.adapterEnabled ? Math.min(contentHeight, 260) : 0
                        visible: panel.adapterEnabled
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        contentWidth: width

                        Column {
                            id: sections
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: [
                                    {
                                        label: "CONNECTED",
                                        devices: panel.grouped.connected
                                    },
                                    {
                                        label: "PAIRED",
                                        devices: panel.grouped.paired
                                    },
                                    {
                                        label: "AVAILABLE",
                                        devices: panel.grouped.discovered
                                    },
                                ]

                                delegate: Column {
                                    id: section
                                    required property var modelData
                                    width: sections.width
                                    spacing: 4
                                    visible: section.modelData.devices.length > 0

                                    Text {
                                        text: section.modelData.label
                                        color: Theme.textMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                    }

                                    Repeater {
                                        model: section.modelData.devices

                                        delegate: Rectangle {
                                            id: devRow
                                            required property var modelData
                                            width: sections.width
                                            height: 52
                                            radius: Theme.radiusSmall
                                            color: Theme.surface

                                            readonly property var device: modelData
                                            readonly property bool isConnected: device.connected
                                            readonly property bool isPaired: device.paired || device.bonded
                                            readonly property bool isPairing: device.pairing
                                            readonly property bool isConnecting: device.state === BluetoothDeviceState.Connecting
                                            readonly property bool isDisconnecting: device.state === BluetoothDeviceState.Disconnecting
                                            readonly property bool hasBattery: device.batteryAvailable
                                            readonly property int batteryPct: hasBattery ? Math.round(device.battery * 100) : 0

                                            // Forget needs a second click; per-row
                                            // state on a delegate that can be
                                            // destroyed and rebuilt by the model.
                                            property bool confirmForget: false

                                            Row {
                                                anchors {
                                                    left: parent.left
                                                    right: parent.right
                                                    verticalCenter: parent.verticalCenter
                                                    leftMargin: 10
                                                    rightMargin: 10
                                                }
                                                spacing: 10

                                                // Falls back to the first character
                                                // when no icon name exists; a tile is
                                                // always consistent.
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 28
                                                    height: 28
                                                    radius: Theme.radiusSmall
                                                    color: devRow.isConnected ? Theme.accent : Theme.surfaceHi
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: (devRow.device.name || devRow.device.deviceName || devRow.device.address || "?").charAt(0).toUpperCase()
                                                        color: devRow.isConnected ? Theme.bg : Theme.text
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.fontSizeNormal
                                                        font.bold: true
                                                    }
                                                }

                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 28 - 10 - 170 - 20
                                                    spacing: 1

                                                    Text {
                                                        width: parent.width
                                                        text: devRow.device.name || devRow.device.deviceName || devRow.device.address || "(unknown)"
                                                        color: Theme.text
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.fontSizeNormal
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        width: parent.width
                                                        text: {
                                                            if (devRow.isPairing)
                                                                return "pairing…";
                                                            if (devRow.isConnecting)
                                                                return "connecting…";
                                                            if (devRow.isDisconnecting)
                                                                return "disconnecting…";
                                                            const parts = [devRow.isConnected ? "connected" : devRow.isPaired ? "paired" : "not paired"];
                                                            if (devRow.hasBattery)
                                                                parts.push(devRow.batteryPct + "%");
                                                            return parts.join("  ·  ");
                                                        }
                                                        color: devRow.hasBattery && devRow.batteryPct <= 20 && !devRow.isPairing ? Theme.errorBright : Theme.textMuted
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.fontSizeSmall
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                // Action button: connect / disconnect /
                                                // pair / cancel pairing.
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: actionText.implicitWidth + 18
                                                    height: 28
                                                    radius: Theme.radiusSmall
                                                    color: actionMa.containsMouse ? Theme.accent : "transparent"
                                                    border.width: 1
                                                    border.color: actionMa.containsMouse ? Theme.accent : Theme.border

                                                    Text {
                                                        id: actionText
                                                        anchors.centerIn: parent
                                                        text: devRow.isPairing ? "Cancel" : devRow.isConnected ? "Disconnect" : devRow.isPaired ? "Connect" : "Pair"
                                                        color: actionMa.containsMouse ? Theme.bg : Theme.text
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.fontSizeSmall
                                                    }

                                                    MouseArea {
                                                        id: actionMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (!devRow.device)
                                                                return;
                                                            if (devRow.isPairing)
                                                                devRow.device.cancelPair();
                                                            else if (devRow.isConnected)
                                                                devRow.device.disconnect();
                                                            else if (devRow.isPaired)
                                                                devRow.device.connect();
                                                            else
                                                                devRow.device.pair();
                                                        }
                                                    }
                                                }

                                                // Forget (paired only), with a
                                                // click-again confirmation.
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: devRow.isPaired
                                                    width: forgetText.implicitWidth + 18
                                                    height: 28
                                                    radius: Theme.radiusSmall
                                                    color: forgetMa.containsMouse ? Theme.error : "transparent"
                                                    border.width: 1
                                                    border.color: forgetMa.containsMouse ? Theme.error : Theme.border

                                                    Text {
                                                        id: forgetText
                                                        anchors.centerIn: parent
                                                        text: devRow.confirmForget ? "Forget?" : "Forget"
                                                        color: forgetMa.containsMouse ? Theme.bg : Theme.text
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.fontSizeSmall
                                                    }

                                                    MouseArea {
                                                        id: forgetMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (devRow.confirmForget) {
                                                                devRow.confirmForget = false;
                                                                if (devRow.device)
                                                                    devRow.device.forget();
                                                            } else {
                                                                devRow.confirmForget = true;
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---- Empty states ----
                    Text {
                        visible: !panel.adapterEnabled
                        width: parent.width
                        text: panel.adapter ? "Bluetooth is off. Turn it on with the switch above." : "No Bluetooth adapter found."
                        color: Theme.textMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        visible: panel.adapterEnabled && panel.deviceCount === 0
                        width: parent.width
                        text: panel.scanning ? "Scanning…" : "No devices found. Use the scan button above."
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
