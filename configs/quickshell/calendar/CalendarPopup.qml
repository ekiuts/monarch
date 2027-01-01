// CalendarPopup.qml
// Month calendar popup in the shared picker idiom. Opened by clicking the
// bar's date/time widget; shows the current month with today highlighted.
// Clicking a day selects it, arrows change months, T jumps back to today,
// and Escape or the backdrop closes it.

import QtQuick
import QtQuick.Effects
import Quickshell
import qs
import "calendarModel.js" as CalendarModel

PanelWindow {
    id: panel

    required property var modelData
    required property bool open
    signal closeRequested()

    screen: modelData

    // Local state (0-based month, matching JS Date).
    property date todayDate: new Date()
    property date selectedDate: new Date()
    property int viewYear: 2000
    property int viewMonth: 0

    readonly property real uiScale: 1.2

    // Qt reports firstDayOfWeek as 0 = Sunday .. 6 = Saturday here.
    readonly property int firstDayOfWeek: {
        try {
            return ((Qt.locale().firstDayOfWeek % 7) + 7) % 7;
        } catch (e) {
            return 1;
        }
    }

    readonly property var weekdayLabels: {
        var labels = [];
        // 2024-01-07 is a Sunday; walk from the locale's first weekday.
        var base = new Date(2024, 0, 7);
        for (var i = 0; i < 7; i++) {
            var d = new Date(base.getFullYear(), base.getMonth(),
                base.getDate() + ((panel.firstDayOfWeek + i) % 7));
            labels.push(Qt.formatDate(d, "ddd").slice(0, 3));
        }
        return labels;
    }

    readonly property var cells: CalendarModel.monthCells(
        panel.viewYear, panel.viewMonth, panel.firstDayOfWeek, panel.todayDate)

    function changeMonth(delta) {
        var target = CalendarModel.addMonths(panel.viewYear, panel.viewMonth, delta);
        panel.viewYear = target.year;
        panel.viewMonth = target.month;
    }

    function goToday() {
        var now = new Date();
        panel.todayDate = now;
        panel.selectedDate = now;
        panel.viewYear = now.getFullYear();
        panel.viewMonth = now.getMonth();
    }

    function selectCell(cell) {
        if (!cell)
            return;
        panel.selectedDate = new Date(cell.year, cell.month, cell.day);
        if (!cell.inMonth) {
            panel.viewYear = cell.year;
            panel.viewMonth = cell.month;
        }
    }

    function isSelected(cell) {
        var d = panel.selectedDate;
        return cell.year === d.getFullYear()
            && cell.month === d.getMonth()
            && cell.day === d.getDate();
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
            panel.goToday();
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

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    panel.closeRequested();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left) {
                    panel.changeMonth(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right) {
                    panel.changeMonth(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageUp) {
                    panel.changeMonth(-12);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageDown) {
                    panel.changeMonth(12);
                    event.accepted = true;
                } else if (event.key === Qt.Key_T || event.key === Qt.Key_Home) {
                    panel.goToday();
                    event.accepted = true;
                }
            }

            Item {
                id: card
                anchors.centerIn: parent
                width: Math.round(400 * panel.uiScale)
                height: column.implicitHeight + Math.round(36 * panel.uiScale)

                Rectangle {
                    id: cardBg
                    anchors.fill: parent
                    color: Theme.bg
                    radius: Math.round(Theme.radius * panel.uiScale)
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
                        leftMargin: Math.round(16 * panel.uiScale)
                        rightMargin: Math.round(16 * panel.uiScale)
                        topMargin: Math.round(16 * panel.uiScale)
                    }
                    spacing: Math.round(10 * panel.uiScale)

                    // ---- Header: month/year + navigation ----
                    Item {
                        width: parent.width
                        height: Math.max(headerTitle.implicitHeight, navRow.height)

                        Text {
                            id: headerTitle
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.formatDate(new Date(panel.viewYear, panel.viewMonth, 1), "MMMM yyyy")
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Math.round(Theme.fontSizeLarge * panel.uiScale)
                            font.bold: true
                        }

                        Row {
                            id: navRow
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Math.round(4 * panel.uiScale)

                            // Previous month
                            Rectangle {
                                width: Math.round(26 * panel.uiScale)
                                height: Math.round(26 * panel.uiScale)
                                radius: Math.round(Theme.radiusSmall * panel.uiScale)
                                color: prevMouse.containsMouse ? Theme.surfaceHi : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "‹"
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: Math.round(Theme.fontSizeLarge * panel.uiScale)
                                }

                                MouseArea {
                                    id: prevMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.changeMonth(-1)
                                }
                            }

                            // Jump back to the current month.
                            Rectangle {
                                width: todayLabel.implicitWidth + Math.round(16 * panel.uiScale)
                                height: Math.round(26 * panel.uiScale)
                                radius: Math.round(Theme.radiusSmall * panel.uiScale)
                                color: todayMouse.containsMouse ? Theme.surfaceHi : "transparent"

                                Text {
                                    id: todayLabel
                                    anchors.centerIn: parent
                                    text: "Today"
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: Math.round(Theme.fontSizeSmall * panel.uiScale)
                                }

                                MouseArea {
                                    id: todayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.goToday()
                                }
                            }

                            // Next month
                            Rectangle {
                                width: Math.round(26 * panel.uiScale)
                                height: Math.round(26 * panel.uiScale)
                                radius: Math.round(Theme.radiusSmall * panel.uiScale)
                                color: nextMouse.containsMouse ? Theme.surfaceHi : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "›"
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: Math.round(Theme.fontSizeLarge * panel.uiScale)
                                }

                                MouseArea {
                                    id: nextMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.changeMonth(1)
                                }
                            }
                        }
                    }

                    // ---- Weekday header ----
                    Grid {
                        id: weekHeader
                        width: parent.width
                        columns: 7

                        Repeater {
                            model: panel.weekdayLabels
                            delegate: Text {
                                required property string modelData
                                width: weekHeader.width / 7
                                height: Math.round(18 * panel.uiScale)
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: modelData
                                color: Theme.textDim
                                font.family: Theme.fontMono
                                font.pixelSize: Math.round(Theme.fontSizeSmall * panel.uiScale)
                                font.bold: true
                            }
                        }
                    }

                    // ---- Day grid ----
                    Grid {
                        id: dayGrid
                        width: parent.width
                        columns: 7

                        Repeater {
                            model: panel.cells
                            delegate: Rectangle {
                                id: dayCell
                                required property var modelData

                                readonly property bool selected: panel.isSelected(modelData)

                                width: dayGrid.width / 7
                                height: Math.round(34 * panel.uiScale)
                                radius: Math.round(Theme.radiusSmall * panel.uiScale)
                                color: selected
                                    ? Qt.rgba(0x8b / 255, 0xd5 / 255, 1.0, 0.22)
                                    : (dayMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                                border.width: modelData.isToday ? 1 : 0
                                border.color: Theme.accent

                                Text {
                                    anchors.centerIn: parent
                                    text: dayCell.modelData.day
                                    color: dayCell.modelData.isToday
                                        ? Theme.accent
                                        : (dayCell.modelData.inMonth
                                            ? (dayCell.selected ? Theme.text : Theme.textDim)
                                            : Theme.textMuted)
                                    font.family: Theme.fontMono
                                    font.pixelSize: Math.round(Theme.fontSizeNormal * panel.uiScale)
                                    font.bold: dayCell.modelData.isToday || dayCell.selected
                                }

                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.selectCell(dayCell.modelData)
                                }
                            }
                        }
                    }

                    // ---- Footer: selected day + keyboard hint ----
                    Item {
                        width: parent.width
                        height: footerText.implicitHeight

                        Text {
                            id: footerText
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                var label = Qt.formatDate(panel.selectedDate, "dddd, d MMMM yyyy");
                                if (CalendarModel.isSameDay(panel.selectedDate, panel.todayDate))
                                    label += " · Today";
                                return label;
                            }
                            color: Theme.textDim
                            font.family: Theme.fontMono
                            font.pixelSize: Math.round(Theme.fontSizeSmall * panel.uiScale)
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.baseline: footerText.baseline
                            text: "←/→ month · Esc"
                            color: Theme.textMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Math.round(Theme.fontSizeSmall * panel.uiScale)
                        }
                    }
                }
            }
        }
    }
}
