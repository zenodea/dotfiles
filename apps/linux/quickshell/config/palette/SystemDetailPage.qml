pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.providers
import qs.services
import qs.style
import qs.widgets

Item {
    id: root

    property string page: ""
    property string query: ""

    // The navigation scope holds only the page ID. Look up the latest sample, not the opening row.
    property var entry: SystemProvider.entries.find(e => e.opens.id === root.page)
    readonly property string needle: query.trim().toLowerCase()
    readonly property var rows: (entry?.readings ?? []).filter(r => !needle || `${r.label} ${r.value}`.toLowerCase().includes(needle))
    // Each visible strip is one vertical stop and remembers its own horizontal selection.
    readonly property var profiles: rows.filter(r => r.action === "profile")
    readonly property var strips: [profiles, rows.filter(r => r.action === "charge")].filter(options => options.length)
    readonly property var readings: rows.filter(r => r.action !== "profile" && r.action !== "charge")
    readonly property int rowCount: strips.length + readings.length
    property int row: 0
    property int profileColumn: 0
    property int chargeColumn: 0
    readonly property int readingIndex: row - strips.length
    readonly property var strip: strips[row]
    readonly property int column: strip ? Math.min(strip.length - 1, strip[0].action === "profile" ? profileColumn : chargeColumn) : -1
    readonly property var selected: strip ? strip[column] : readings[readingIndex]
    readonly property string hint: {
        if (!rows.length) return "Type to filter readings";
        if (strip) {
            const choice = selected.action === "profile" ? "profile" : "charge limit";
            return `←→ / Ctrl+H/L  Choose  ·  ↑↓ / Ctrl+J/K  Row  ·  ${selected.writable === false ? "Read-only" : `Enter to set ${choice}`}`;
        }
        return `↑↓ Select  ·  Enter ${selected?.action === "refresh" ? "to refresh" : "to copy"}  ·  Type to filter`;
    }

    function step(by: int): void {
        if (rowCount)
            row = Math.max(0, Math.min(rowCount - 1, row + by));
    }

    function selectColumn(index: int): void {
        if (strip[0].action === "profile") profileColumn = index;
        else chargeColumn = index;
    }

    function horizontal(by: int): bool {
        if (!strip) return false;
        selectColumn(Math.max(0, Math.min(strip.length - 1, column + by)));
        return true;
    }

    function accept(): void {
        if (!selected)
            return;
        if (selected.action === "profile") {
            if (selected.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
                PowerProfiles.profile = selected.profile;
        } else if (selected.action === "charge") {
            if (selected.writable) Charge.set(selected.limit);
        } else if (selected.action === "refresh") {
            Updates.refresh();
        } else {
            Quickshell.execDetached(["wl-copy", "--", `${selected.label}: ${selected.value}`]);
            Notices.show(selected.label, "Copied", entry.icon);
        }
    }

    function resetPosition(): void {
        row = 0;
        profileColumn = 0;
        chargeColumn = 0;
        list.positionViewAtBeginning();
    }

    onPageChanged: {
        if (page === "updates")
            Updates.refresh();
        resetPosition();
    }
    onQueryChanged: resetPosition()
    onRowCountChanged: if (row >= rowCount) row = Math.max(0, rowCount - 1)
    clip: true

    Item {
        id: summary

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 14
        height: 66

        Icon {
            id: symbol

            anchors.verticalCenter: parent.verticalCenter
            text: root.entry?.icon ?? SystemProvider.glyph
            color: root.entry?.tint ?? Theme.accent
            font.pixelSize: 25
        }

        Column {
            anchors.left: symbol.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Label {
                text: (root.entry?.name ?? "System").toUpperCase()
                color: Theme.muted
                font.pixelSize: 10
                font.letterSpacing: 1
            }

            Label {
                width: parent.width
                text: root.entry?.summary ?? "Reading unavailable"
                textFormat: Text.PlainText
                font.pixelSize: 15
                font.bold: true
                color: Theme.fgBright
                elide: Text.ElideRight
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2
            color: Theme.alpha(Theme.fg, 0.12)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.entry?.meter ?? 0))
                height: parent.height
                color: root.entry?.tint ?? Theme.accent
            }
        }
    }

    Column {
        id: selectors

        anchors.left: summary.left
        anchors.right: summary.right
        anchors.top: summary.bottom
        anchors.topMargin: 12
        spacing: Metrics.gap
        Repeater {
            model: root.strips.length
            PresetSelector {
                id: selector
                required property int index
                width: selectors.width
                options: root.strips[index] ?? []
                title: options[0]?.title ?? "POWER PROFILE"
                cursor: root.row === index ? root.column : -1
                onPicked: choice => {
                    root.row = selector.index;
                    root.selectColumn(choice);
                    root.accept();
                }
            }
        }
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.topMargin: root.strips.length ? selectors.y + selectors.height + 8 : summary.height + 5
        clip: true
        model: root.readings.length
        currentIndex: count ? Math.max(0, root.readingIndex) : -1
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        highlight: Marker { visible: root.readingIndex >= 0 }
        highlightMoveDuration: 60
        highlightMoveVelocity: -1
        highlightResizeDuration: 0

        Momentum {}

        delegate: Item {
            id: reading

            required property int index
            readonly property var dataRow: root.readings[index] ?? ({})

            width: list.width
            height: 38

            Label {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: value.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: reading.dataRow.label ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.readingIndex === reading.index ? Theme.fgBright : Theme.fg
            }

            Label {
                id: value

                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width * 0.65)
                text: reading.dataRow.value ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.muted
            }

            Rectangle {
                x: 14
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                width: (parent.width - 28) * Math.max(0, Math.min(1, reading.dataRow.meter ?? 0))
                height: 2
                color: reading.dataRow.tint ?? Theme.accent
            }

            TapHandler {
                onTapped: {
                    root.row = root.strips.length + reading.index;
                    root.accept();
                }
            }
        }
    }

    Label {
        anchors.centerIn: list
        visible: !root.rows.length
        text: root.needle ? "No matching readings" : "No readings reported"
        color: Theme.muted
    }
}
