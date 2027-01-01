// NetworkPopup.qml
// Network picker for NetworkService (see NetworkService.qml).
// Monarch-native UI following the power-menu pattern:
// one panel per monitor, open on the screen whose bar widget was clicked,
// backdrop click or Escape closes. Replaces nm-applet's GTK menu.
//
// Sections: wired device rows (click toggles the connection), the Wi-Fi
// radio toggle, the scanned network list (click connects; clicking the
// active network disconnects; right-click forgets a saved profile), an
// inline password field for new secured networks, and an
// "Edit connections..." footer that opens nm-connection-editor.
//
// The password field deliberately lives OUTSIDE the list delegates: the
// wirelessNetworks array is rebuilt on every scan tick, which would
// destroy a delegate mid-typing and wipe a half-entered password.

import QtQuick
import QtQuick.Effects
import Quickshell
import qs
import qs.network

PanelWindow {
    id: panel

    required property var modelData
    required property bool open
    signal closeRequested

    screen: modelData

    // SSID currently awaiting a password (a new secured network, or one
    // whose stored secret was refused — see onPasswordRequired below).
    property string passwordTarget: ""

    visible: open || hideHold.running
    Timer {
        id: hideHold
        interval: 180
        repeat: false
    }

    onOpenChanged: {
        if (open) {
            hideHold.stop();
            // Scanner cycle on open: call it when the
            // view opens, never from a timer (Quickshell
            // rate-limits the triggered scan to one per 10 s).
            NetworkService.rescan();
            Qt.callLater(() => focusScope.forceActiveFocus());
        } else {
            hideHold.restart();
            panel.passwordTarget = "";
            passwordField.text = "";
        }
    }

    // A saved or just-entered password was refused: reopen the field.
    Connections {
        target: NetworkService
        function onPasswordRequired(ssid) {
            panel.passwordTarget = ssid;
            passwordField.text = "";
            Qt.callLater(() => passwordField.forceActiveFocus());
        }
    }

    // Classic i3status-style signal meter from block elements — plain
    // Unicode, present in the shell font.
    function signalBars(pct) {
        if (pct >= 75)
            return "▂▄▆█";
        if (pct >= 50)
            return "▂▄▆";
        if (pct >= 25)
            return "▂▄";
        return "▂";
    }

    function wiredStateText(state) {
        if (state === "unavailable")
            return "no cable";
        if (state === "connected")
            return "connected";
        if (state === "deactivating")
            return "disconnecting";
        return state;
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

    // Full-screen scrim; clicking it dismisses. Keyboard users get a
    // two-level Escape: first clears the password field, then closes.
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
            Keys.onEscapePressed: {
                if (panel.passwordTarget !== "") {
                    panel.passwordTarget = "";
                    Qt.callLater(() => focusScope.forceActiveFocus());
                } else {
                    panel.closeRequested();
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
                    spacing: 12

                    // ---- Header ----
                    // Item, not Row: right-side anchoring is illegal inside
                    // a Row (children of Row position on the x axis only).
                    Item {
                        width: parent.width
                        height: netTitle.implicitHeight

                        Text {
                            id: netTitle
                            text: "Network"
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLarge
                            font.bold: true
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.baseline: netTitle.baseline
                            text: NetworkService.globalState
                            color: Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    // ---- Wired devices ----
                    //
                    // Rows come from the reactive device list; click toggles
                    // the connection (NM picks the saved profile).
                    Repeater {
                        model: NetworkService.ethernetDevices

                        delegate: Rectangle {
                            id: wiredRow
                            required property var modelData
                            width: parent.width
                            height: 42
                            radius: Theme.radiusSmall
                            color: wiredMa.containsMouse ? Theme.surface : "transparent"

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
                                    id: wiredIcon
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    // nf-md-ethernet
                                    text: Glyphs.ethernet
                                    color: wiredRow.modelData.state === "connected" ? Theme.accent : Theme.textMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                }

                                Text {
                                    anchors.left: wiredIcon.right
                                    anchors.leftMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: wiredRow.modelData.connection !== "" ? wiredRow.modelData.connection : "Wired"
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeNormal
                                    elide: Text.ElideRight
                                    width: parent.width - 30 - 110
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: panel.wiredStateText(wiredRow.modelData.state)
                                    color: wiredRow.modelData.state === "connected" ? Theme.textDim : Theme.textMuted
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }

                            MouseArea {
                                id: wiredMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (wiredRow.modelData.state === "connected")
                                        NetworkService.disconnectDevice(wiredRow.modelData.device);
                                    else
                                        NetworkService.connectDevice(wiredRow.modelData.device);
                                }
                            }
                        }
                    }

                    // ---- Wi-Fi ----
                    Column {
                        width: parent.width
                        spacing: 6
                        visible: NetworkService.hasWifiDevice

                        // Radio toggle: pill on the right, state-driven.
                        Rectangle {
                            width: parent.width
                            height: 42
                            radius: Theme.radiusSmall
                            color: wifiToggleMa.containsMouse ? Theme.surface : "transparent"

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
                                    text: "Wi-Fi"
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
                                    color: NetworkService.wifiEnabled ? Theme.accent : Theme.surfaceHi

                                    Rectangle {
                                        x: NetworkService.wifiEnabled ? parent.width - 16 : 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 14
                                        height: 14
                                        radius: 7
                                        color: NetworkService.wifiEnabled ? Theme.bg : Theme.textMuted
                                        Behavior on x {
                                            NumberAnimation {
                                                duration: Theme.animFast
                                            }
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: wifiToggleMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.setWifiEnabled(!NetworkService.wifiEnabled)
                            }
                        }

                        // Scanned networks. Plain array model: rows are
                        // stateless (all state is read from modelData), so
                        // the rebuild-per-scan-tick churn costs nothing.
                        ListView {
                            width: parent.width
                            height: NetworkService.wifiEnabled ? Math.min(contentHeight, 220) : 0
                            visible: NetworkService.wifiEnabled
                            clip: true
                            spacing: 4
                            model: NetworkService.wirelessNetworks

                            delegate: Rectangle {
                                id: netRow
                                required property var modelData
                                width: ListView.view.width
                                height: 44
                                radius: Theme.radiusSmall
                                color: netMa.containsMouse ? Theme.surface : "transparent"

                                // Item, not Row — see the header note.
                                Item {
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                        leftMargin: 10
                                        rightMargin: 10
                                    }
                                    height: 30

                                    Text {
                                        id: netBars
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: panel.signalBars(netRow.modelData.signal)
                                        color: netRow.modelData.inUse ? Theme.accent : Theme.textDim
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeNormal
                                    }

                                    Text {
                                        anchors.left: netBars.right
                                        anchors.leftMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: netRow.modelData.ssid
                                        color: Theme.text
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeNormal
                                        elide: Text.ElideRight
                                        width: parent.width - 40 - 130
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        // Failure message wins, then transient
                                        // states, then the security label.
                                        text: netRow.modelData.failure !== "" ? netRow.modelData.failure : netRow.modelData.connecting ? "connecting…" : netRow.modelData.inUse ? "● connected" : netRow.modelData.saved ? "saved" : netRow.modelData.security
                                        color: netRow.modelData.failure !== "" ? Theme.errorBright : netRow.modelData.inUse ? Theme.accent : Theme.textMuted
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    id: netMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            if (netRow.modelData.saved)
                                                NetworkService.forgetByName(netRow.modelData.ssid);
                                            return;
                                        }
                                        if (netRow.modelData.inUse) {
                                            NetworkService.disconnectByName(netRow.modelData.ssid);
                                        } else if (netRow.modelData.pskCapable && !netRow.modelData.saved) {
                                            // New secured network: ask for the
                                            // password in the field below the
                                            // list (outside the churny model).
                                            panel.passwordTarget = netRow.modelData.ssid;
                                            passwordField.text = "";
                                            Qt.callLater(() => passwordField.forceActiveFocus());
                                        } else {
                                            NetworkService.connectByName(netRow.modelData.ssid);
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: NetworkService.wifiEnabled && NetworkService.wirelessNetworks.length === 0
                            text: "No networks visible — scanning…"
                            color: Theme.textMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    // ---- Password field (new secured networks) ----
                    //
                    // Outside the ListView: the array model rebuilds on every
                    // scan tick, which would destroy a delegate mid-typing.
                    Rectangle {
                        visible: panel.passwordTarget !== ""
                        width: parent.width
                        height: 42
                        radius: Theme.radiusSmall
                        color: Qt.rgba(0, 0, 0, 0.45)
                        border.width: 1
                        border.color: passwordField.activeFocus ? Theme.accent : Theme.border

                        TextInput {
                            id: passwordField
                            anchors {
                                fill: parent
                                leftMargin: 12
                                rightMargin: 12
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeNormal
                            echoMode: TextInput.Password
                            passwordCharacter: "●"
                            selectByMouse: false
                            clip: true

                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    if (passwordField.text.length > 0) {
                                        NetworkService.connectWifi(panel.passwordTarget, passwordField.text, false);
                                        panel.passwordTarget = "";
                                        passwordField.text = "";
                                        Qt.callLater(() => focusScope.forceActiveFocus());
                                    }
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Escape) {
                                    panel.passwordTarget = "";
                                    passwordField.text = "";
                                    Qt.callLater(() => focusScope.forceActiveFocus());
                                    event.accepted = true;
                                }
                            }
                        }

                        Text {
                            anchors {
                                left: parent.left
                                leftMargin: 12
                                verticalCenter: parent.verticalCenter
                            }
                            text: "Password for " + panel.passwordTarget
                            color: Theme.textMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeNormal
                            visible: passwordField.text.length === 0 && panel.passwordTarget !== ""
                        }
                    }

                    // ---- Footer ----
                    // Item, not Row — see the header note.
                    Item {
                        width: parent.width
                        height: editBtn.height

                        Text {
                            anchors.left: parent.left
                            anchors.baseline: editBtnText.baseline
                            text: "click connects · right-click forgets"
                            color: Theme.textMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Rectangle {
                            id: editBtn
                            anchors.right: parent.right
                            width: editBtnText.implicitWidth + 20
                            height: 28
                            radius: Theme.radiusSmall
                            color: editMa.containsMouse ? Theme.surface : "transparent"
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                id: editBtnText
                                anchors.centerIn: parent
                                text: "Edit connections…"
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            MouseArea {
                                id: editMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Quickshell.execDetached(["nm-connection-editor"]);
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
