pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.style
import qs.widgets

Item {
    id: root

    property string page: "cpu"
    property string query: ""
    property bool sortByRam: false

    readonly property bool processes: page === "processes"
    readonly property string hint: processes ? "↑↓ Select  ·  ←→ Sort  ·  Type to filter groups" : "↑↓ Scroll  ·  Type to filter cores"
    readonly property string needle: query.trim().toLowerCase()
    readonly property var cpu: Monitor.cpu
    readonly property var cores: processes ? [] : (cpu.cores ?? []).filter(c => c.label.toLowerCase().includes(needle))
    readonly property var ranked: {
        if (!processes)
            return [];
        if (!Monitor.processes?.length)
            return sortByRam ? Monitor.byMem : Monitor.byCpu;
        return Monitor.processes.slice().sort(sortByRam ? (a, b) => b.mem - a.mem || b.cpu - a.cpu : (a, b) => b.cpu - a.cpu || b.mem - a.mem);
    }
    readonly property var rows: ranked.filter(p => p.name.toLowerCase().includes(needle))

    function step(by: int): void {
        if (processes) {
            if (list.count)
                list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + by));
        } else {
            const top = grid.originY;
            grid.contentY = Math.max(top, Math.min(top + grid.contentHeight - grid.height, grid.contentY + by * grid.cellHeight));
        }
    }

    function horizontal(by: int): bool {
        if (!processes || !by) return false;
        sortByRam = !sortByRam;
        return true;
    }

    function resetPosition(): void {
        list.currentIndex = list.count ? 0 : -1;
        list.positionViewAtBeginning();
        grid.positionViewAtBeginning();
    }

    onQueryChanged: resetPosition()
    onSortByRamChanged: resetPosition()
    clip: true

    component Caption: Label {
        color: Theme.muted
        font.letterSpacing: 0.6
        font.pixelSize: 10
    }

    Item {
        id: cpuHeader

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 14
        height: 58
        visible: !root.processes

        Label {
            x: 0
            y: 4
            width: Math.max(0, summary.x - 12)
            text: root.cpu.model || "Processor"
            font.pixelSize: 16
            font.bold: true
            color: Theme.fgBright
            elide: Text.ElideRight
        }

        Label {
            id: summary

            anchors.right: parent.right
            y: 6
            text: Monitor.ready ? `${Math.round(root.cpu.usage * 100)}% CPU` : ""
            color: Theme.accent
            font.bold: true
        }

        Label {
            y: 31
            width: parent.width
            text: [root.cpu.cores?.length ? `${root.cpu.cores.length} logical cores` : "", root.cpu.freq > 0 ? `${root.cpu.freq.toFixed(2)} GHz avg` : "", root.cpu.temp != null ? `${root.cpu.temp}°C package` : "", root.cpu.load?.length ? `Load (1/5/15m) ${root.cpu.load.map(n => n.toFixed(2)).join("  ")}` : ""].filter(Boolean).join("   ·   ")
            color: Theme.muted
            elide: Text.ElideRight
        }
    }

    GridView {
        id: grid

        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 8
        anchors.topMargin: cpuHeader.height
        visible: !root.processes
        clip: true
        cellWidth: width / Math.max(1, Math.floor(width / 108))
        cellHeight: 56
        model: root.cores.length
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false

        Momentum {}

        delegate: Item {
            id: tile

            required property int index
            readonly property var core: root.cores[index] ?? ({})
            readonly property real usage: Math.max(0, Math.min(1, core.usage ?? 0))

            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                width: parent.width - 6
                height: parent.height - 6
                color: Theme.alpha(Theme.fg, 0.06)

                Caption {
                    x: 8
                    y: 7
                    text: tile.core.label ?? ""
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    y: 6
                    text: `${Math.round(tile.usage * 100)}%`
                    color: Theme.fgBright
                    font.bold: true
                }

                Label {
                    x: 8
                    y: 26
                    text: [tile.core.freq > 0 ? `${tile.core.freq.toFixed(1)} GHz` : "", tile.core.temp != null ? `${tile.core.temp}°` : ""].filter(Boolean).join("  ·  ")
                    font.pixelSize: 10
                    color: Theme.muted
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width * tile.usage
                    height: 3
                    color: tile.usage >= 0.9 ? Theme.red : tile.usage >= 0.7 ? Theme.orange : Theme.accent
                }
            }
        }
    }

    Item {
        id: procHeader

        width: parent.width
        height: 32
        visible: root.processes

        Caption {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: Monitor.ready ? `${root.rows.length} GROUPS   ·   ${Monitor.count} PROCESSES` : "PROCESS GROUPS"
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 14
            height: parent.height

            Repeater {
                model: ["CPU", "RAM"]

                Caption {
                    id: col

                    required property string modelData
                    readonly property bool ram: modelData === "RAM"
                    readonly property bool sorted: ram === root.sortByRam

                    width: 80
                    height: procHeader.height
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignRight
                    text: sorted ? `${modelData} ↓` : modelData
                    color: sorted ? Theme.accent : Theme.muted

                    TapHandler {
                        onTapped: root.sortByRam = col.ram
                    }
                }
            }
        }
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.topMargin: procHeader.height
        visible: root.processes
        clip: true
        model: root.rows.length
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        highlight: Marker {}
        highlightMoveDuration: 60
        highlightMoveVelocity: -1
        highlightResizeDuration: 0

        Momentum {}

        delegate: Item {
            id: row

            required property int index
            readonly property var entry: root.rows[index] ?? ({})

            width: list.width
            height: 36

            Caption {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                text: String(root.ranked.indexOf(row.entry) + 1).padStart(2, "0")
            }

            Label {
                x: 48
                width: Math.max(0, cpuCell.x - x - 10)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: (row.entry.name ?? "") + (row.entry.count > 1 ? `  ×${row.entry.count}` : "")
                elide: Text.ElideRight
                color: list.currentIndex === row.index ? Theme.fgBright : Theme.fg
                font.pixelSize: Metrics.fontSize
            }

            Label {
                id: cpuCell

                anchors.right: ramCell.left
                anchors.verticalCenter: parent.verticalCenter
                width: 80
                horizontalAlignment: Text.AlignRight
                text: `${(row.entry.cpu ?? 0).toFixed(1)}%`
                color: root.sortByRam ? Theme.muted : Theme.fgBright
            }

            Label {
                id: ramCell

                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 80
                horizontalAlignment: Text.AlignRight
                text: Monitor.size(row.entry.mem ?? 0)
                color: root.sortByRam ? Theme.fgBright : Theme.muted
            }

            TapHandler {
                onTapped: list.currentIndex = row.index
            }
        }
    }

    Label {
        anchors.centerIn: parent
        visible: (root.processes ? list.count : grid.count) === 0
        text: !Monitor.ready ? "Sampling…" : root.processes ? (root.needle ? "No matching process groups" : "No process groups reported") : (root.needle ? "No matching cores" : "No per-core data reported")
        color: Theme.muted
    }
}
