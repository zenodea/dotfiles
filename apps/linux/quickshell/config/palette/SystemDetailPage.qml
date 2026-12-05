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
    // The profile strip is one visual row, regardless of how many buttons it has.
    readonly property var profiles: rows.filter(r => r.action === "profile")
    readonly property int extraColumns: Math.max(0, profiles.length - 1)
    readonly property int rowCount: rows.length - extraColumns
    property int row: 0
    property int column: 0
    readonly property int cursor: row === 0 && profiles.length ? Math.min(column, extraColumns) : row + extraColumns
    readonly property var selected: rows[cursor]
    readonly property string hint: {
        if (!rows.length) return "Type to filter readings";
        if (selected?.action === "profile") return "←→ / Ctrl+H/L  Profile  ·  ↑↓ / Ctrl+J/K  Row  ·  Enter to set profile";
        return `↑↓ Select  ·  Enter ${selected?.action === "refresh" ? "to refresh" : "to copy"}  ·  Type to filter`;
    }

    function step(by: int): void {
        if (rowCount)
            row = Math.max(0, Math.min(rowCount - 1, row + by));
    }

    function horizontal(by: int): bool {
        if (selected?.action !== "profile")
            return false;
        column = Math.max(0, Math.min(profiles.length - 1, cursor + by));
        return true;
    }

    function accept(): void {
        if (!selected)
            return;
        if (selected.action === "profile") {
            if (selected.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
                PowerProfiles.profile = selected.profile;
        } else if (selected.action === "refresh") {
            Updates.refresh();
        } else {
            Quickshell.execDetached(["wl-copy", "--", `${selected.label}: ${selected.value}`]);
            Notices.show(selected.label, "Copied", entry.icon);
        }
    }

    function resetPosition(): void {
        row = 0;
        column = 0;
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

    PowerProfileSelector {
        id: selector

        anchors.left: summary.left
        anchors.right: summary.right
        anchors.top: summary.bottom
        anchors.topMargin: 12
        visible: profiles.length > 0
        profiles: root.profiles
        cursor: root.cursor
        onPicked: index => {
            root.row = 0;
            root.column = index;
            root.accept();
        }
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.topMargin: selector.visible ? selector.y + selector.height + 8 : summary.height + 5
        clip: true
        model: root.rows.length - root.profiles.length
        currentIndex: count ? Math.max(0, root.cursor - root.profiles.length) : -1
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        highlight: Marker { visible: root.cursor >= root.profiles.length }
        highlightMoveDuration: 60
        highlightMoveVelocity: -1
        highlightResizeDuration: 0

        Momentum {}

        delegate: Item {
            id: reading

            required property int index
            readonly property int rowIndex: root.profiles.length + index
            readonly property var dataRow: root.rows[rowIndex] ?? ({})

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
                color: root.cursor === reading.rowIndex ? Theme.fgBright : Theme.fg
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
                    root.row = reading.rowIndex - root.extraColumns;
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
