pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import qs.services
import qs.style
import qs.widgets

Item {
    id: root

    required property date now
    property string query: ""
    property date selected: now
    readonly property string hint: query.trim() ? (isNaN(typedDate) ? "Use a date like 2028-02-29" : "Enter to go to this date") : "←→ Day   ↑↓ Week   PgUp/PgDn Month   Home Today"
    readonly property date typedDate: {
        const text = query.trim();
        const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text);
        if (!match) return new Date(NaN);
        const date = localDay(+match[1], +match[2] - 1, +match[3]);
        return date.getFullYear() > 0 && Qt.formatDate(date, "yyyy-MM-dd") === text ? date : new Date(NaN);
    }
    signal clearSearch()

    // Local noon avoids crossing a date when daylight-saving time changes.
    function localDay(year, month, day) {
        const d = new Date(2000, 0, 1, 12);
        d.setFullYear(year, month, day);
        return d;
    }
    function horizontal(days: int): bool {
        if (query) return false;
        selected = localDay(selected.getFullYear(), selected.getMonth(), selected.getDate() + days);
        return true;
    }
    function step(weeks: int): void { horizontal(7 * weeks); }
    function moveMonth(by: int): void {
        const y = selected.getFullYear(), m = selected.getMonth() + by;
        selected = localDay(y, m, Math.min(selected.getDate(), localDay(y, m + 1, 0).getDate()));
    }
    function today(): void { selected = Qt.binding(() => root.now); }
    function accept(): void {
        if (!isNaN(typedDate)) { selected = typedDate; clearSearch(); }
    }

    Rectangle {
        id: summary
        x: 14
        width: Math.round((parent.width - 28) / 3)
        height: parent.height
        color: Theme.alpha(Theme.accent, 0.07)

        Column {
            x: 16
            width: parent.width - x * 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            SectionHeader { text: "LOCAL TIME  ·  " + Qt.formatDateTime(root.now, "t") }
            Label { text: Qt.formatTime(root.now, "HH:mm"); color: Theme.fgBright; font.pixelSize: 44; font.bold: true }
            Label { text: Qt.formatDate(root.now, "dddd, d MMMM"); width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 14 }
            Item { width: 1; height: 13 }
            Rectangle { width: parent.width; height: 1; color: Theme.alpha(Theme.fg, 0.14) }
            Item { width: 1; height: 10 }
            SectionHeader { width: parent.width; text: "WEATHER  ·  " + Weather.place.toUpperCase(); textFormat: Text.PlainText; elide: Text.ElideRight }
            Row {
                visible: Weather.known
                spacing: 8
                Icon { anchors.verticalCenter: parent.verticalCenter; text: Weather.icon; color: Theme.accent; font.pixelSize: 22 }
                Label { text: `${Math.round(Weather.temp)}°C`; color: Theme.fgBright; font.pixelSize: 23; font.bold: true }
            }
            Label { text: Weather.known ? Weather.label : "Weather unavailable"; color: Weather.known ? Theme.fg : Theme.muted }
            Label { visible: Weather.known; text: `Low ${Math.round(Weather.low)}°   High ${Math.round(Weather.high)}°`; color: Theme.muted }
        }
    }

    component MonthButton: Rectangle {
        id: button
        required property string caption
        required property string description
        signal clicked()
        width: Math.max(30, face.implicitWidth + 14); height: 28
        color: area.containsMouse ? Theme.alpha(Theme.accent, 0.15) : Theme.alpha(Theme.fg, 0.05)
        Accessible.name: description
        Accessible.role: Accessible.Button
        Accessible.onPressAction: clicked()
        Label { id: face; anchors.centerIn: parent; text: button.caption; font.pixelSize: 14 }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: button.clicked() }
    }

    Item {
        anchors { left: summary.right; leftMargin: 18; right: parent.right; rightMargin: 14; top: parent.top; bottom: parent.bottom }

        Label {
            anchors { left: parent.left; right: controls.left; rightMargin: 6; verticalCenter: controls.verticalCenter }
            text: Qt.formatDate(root.selected, "MMMM yyyy"); elide: Text.ElideRight; color: Theme.fgBright; font.pixelSize: 19; font.bold: true
        }
        Row {
            id: controls
            anchors.right: parent.right
            spacing: 4
            MonthButton { caption: "‹"; description: "Previous month"; onClicked: root.moveMonth(-1) }
            MonthButton { caption: "Today"; description: "Go to today"; onClicked: root.today() }
            MonthButton { caption: "›"; description: "Next month"; onClicked: root.moveMonth(1) }
        }
        Controls.DayOfWeekRow {
            id: week
            anchors { left: parent.left; right: parent.right; top: controls.bottom; topMargin: 8 }
            height: 25; padding: 0; spacing: 2
            delegate: SectionHeader { required property string shortName; text: shortName; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        }
        Controls.MonthGrid {
            id: month
            anchors { left: parent.left; right: parent.right; top: week.bottom; bottom: parent.bottom }
            year: root.selected.getFullYear(); month: root.selected.getMonth(); spacing: 2; padding: 0
            focusPolicy: Qt.NoFocus
            onClicked: date => root.selected = root.localDay(date.getFullYear(), date.getMonth(), date.getDate())
            delegate: Rectangle {
                id: cell
                required property var model
                readonly property bool chosen: model.year === month.year && model.month === month.month && model.day === root.selected.getDate()
                readonly property bool currentDay: model.year === root.now.getFullYear() && model.month === root.now.getMonth() && model.day === root.now.getDate()
                color: currentDay ? Theme.alpha(Theme.accent, 0.18) : "transparent"
                border.color: chosen ? Theme.accent : "transparent"
                Label {
                    anchors.centerIn: parent
                    text: cell.model.day
                    font.pixelSize: 15; font.bold: cell.currentDay
                    color: cell.currentDay ? Theme.accent : cell.model.month === month.month ? Theme.fgBright : Theme.muted
                }
            }
        }
    }
}
