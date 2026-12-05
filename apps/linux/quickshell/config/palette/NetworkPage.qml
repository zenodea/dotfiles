pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.style
import qs.widgets

Item {
    id: root

    property string query: ""
    readonly property string hint: "Type to filter interfaces or TCP processes  ·  ↑↓ or Ctrl J/K to scroll"
    readonly property var rows: {
        const net = Monitor.net;
        const out = [];
        const needle = query.trim().toLowerCase();
        function add(kind, name, data) {
            if (name.toLowerCase().includes(needle))
                out.push({ kind, name, rx: data.rx, tx: data.tx });
        }
        for (const iface of net.ifaces ?? [])
            add("Interface", iface.name, iface);
        for (const proc of net.procs ?? [])
            add("Process", proc.name, proc);
        if (net.other?.rx || net.other?.tx)
            add("Other", "Unattributed traffic", net.other);
        return out;
    }

    function step(by: int): void {
        if (list.count)
            list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + by));
    }

    onQueryChanged: list.currentIndex = 0

    Rectangle {
        id: summary

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 14
        height: 92
        color: Theme.alpha(Theme.fg, 0.05)

        Column {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width * 0.51 - x
            spacing: 4

            SectionHeader { text: "DEFAULT ROUTE" }

            Label {
                width: parent.width
                text: Monitor.speed.iface || (Monitor.ready ? "No default route" : "Sampling…")
                textFormat: Text.PlainText
                color: Theme.fgBright
                font.pixelSize: 19
                elide: Text.ElideRight
            }

            Row {
                spacing: 16

                Label { text: `↓ ${Monitor.speed.down || "—"}`; color: Theme.blue }
                Label { text: `↑ ${Monitor.speed.up || "—"}`; color: Theme.red }
            }
        }

        SectionHeader {
            x: plot.x
            y: 8
            text: "TRAFFIC · LAST 40 S"
        }

        Item {
            id: plot

            x: parent.width * 0.52
            y: 28
            width: parent.width - x - 12
            height: parent.height - y - 10

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: Theme.alpha(Theme.fg, 0.2)
            }

            Repeater {
                id: samples
                model: Monitor.speed.rx.length

                Item {
                    id: bar

                    required property int index
                    readonly property real slot: plot.width / samples.count

                    x: index * slot
                    width: Math.max(1, slot - 2)
                    height: plot.height

                    Rectangle {
                        anchors.bottom: parent.verticalCenter
                        width: parent.width
                        height: Math.ceil((Monitor.speed.rx[bar.index] ?? 0) * bar.height / 2)
                        color: Theme.blue
                    }

                    Rectangle {
                        anchors.top: parent.verticalCenter
                        width: parent.width
                        height: Math.ceil((Monitor.speed.tx[bar.index] ?? 0) * bar.height / 2)
                        color: Theme.red
                    }
                }
            }
        }
    }

    component Cell: Label {
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component TableRow: Row {
        id: row

        property string kind: ""
        property string name: ""
        property string down: ""
        property string up: ""
        property color tint: Theme.fg

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 12
        anchors.verticalCenter: parent.verticalCenter

        Cell { id: kindCell; width: 88; text: row.kind; color: Theme.muted }
        Cell { width: row.width - kindCell.width - rateCell.width * 2; text: row.name; color: row.tint }
        Cell { id: rateCell; width: 110; text: row.down; color: row.tint; horizontalAlignment: Text.AlignRight }
        Cell { width: rateCell.width; text: row.up; color: row.tint; horizontalAlignment: Text.AlignRight }
    }

    Item {
        id: header

        anchors.top: summary.bottom
        x: summary.x
        width: summary.width
        height: 32

        TableRow { tint: Theme.muted; kind: "SOURCE"; name: "NAME"; down: "DOWNLOAD"; up: "UPLOAD" }
    }

    ListView {
        id: list

        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        x: summary.x
        width: summary.width
        model: root.rows.length
        clip: true
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 60
        highlight: Marker {}

        Momentum {}

        delegate: Item {
            id: entry

            required property int index
            readonly property var dataRow: root.rows[index]

            width: list.width
            height: 31

            TableRow {
                kind: entry.dataRow?.kind ?? ""
                name: entry.dataRow?.name ?? ""
                down: Monitor.rate(entry.dataRow?.rx ?? 0)
                up: Monitor.rate(entry.dataRow?.tx ?? 0)
            }

            MouseArea {
                anchors.fill: parent
                onClicked: list.currentIndex = entry.index
            }
        }
    }

    Label {
        anchors.centerIn: list
        visible: !list.count
        text: !Monitor.ready ? "Sampling traffic…" : root.query.trim() ? "No matching interface or process" : "No active interfaces or process traffic"
        color: Theme.muted
    }
}
