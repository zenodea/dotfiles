pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.style
import qs.widgets

Item {
    id: root

    property string query: ""
    property var workspaces: Hyprland.workspaces.values
    property var desktopEntries: DesktopEntries
    readonly property string hint: selected?.windows.length && !selected.windows[column]?.address
        ? "Window unavailable  ·  ↑↓ Workspace  ·  ←→ Window" : "↑↓ Workspace  ·  ←→ Window  ·  Enter to focus  ·  Type to filter"
    signal focusRequested(string command)

    readonly property var rows: {
        const q = query.trim().toLowerCase();
        const workspaceQuery = q.startsWith("workspace ") ? q.slice("workspace ".length).trim() : q;
        const out = [];
        for (const ws of workspaces) {
            if (!ws) continue;
            const name = ws.name || String(ws.id);
            const whole = name.toLowerCase().includes(workspaceQuery) || String(ws.id).includes(workspaceQuery);
            const windows = [];
            for (const t of ws.toplevels.values) {
                if (!t) continue;
                const ipc = t.lastIpcObject;
                const appId = t.wayland?.appId || "";
                const klass = ipc?.class || "";
                const entry = (appId && desktopEntries.heuristicLookup(appId)) || (klass && desktopEntries.heuristicLookup(klass));
                const app = entry?.name || appId || klass || ipc?.initialClass || "Window";
                const title = t.wayland?.title || t.title || "";
                if (whole || [app, appId, klass, ipc?.initialClass, title].some(s => s && s.toLowerCase().includes(q))) {
                    const hex = /^(?:0x)?([0-9a-f]+)$/i.exec(t.address || "");
                    windows.push({ address: hex && !/^0+$/.test(hex[1]) ? "0x" + hex[1] : "", app, title });
                }
            }
            if (whole || windows.length)
                out.push({ workspace: ws, name, windows });
        }
        return out.sort((a, b) => a.workspace.id - b.workspace.id);
    }

    property int row: 0
    property int column: 0
    readonly property var selected: rows[row]
    onQueryChanged: { row = 0; column = 0; }
    onRowsChanged: {
        row = Math.max(0, Math.min(row, rows.length - 1));
        column = Math.max(0, Math.min(column, (rows[row]?.windows.length || 0) - 1));
    }

    function step(by: int): bool {
        if (!rows.length) return false;
        const next = Math.max(0, Math.min(rows.length - 1, row + by));
        if (next !== row) { row = next; column = 0; }
        return true;
    }

    function horizontal(by: int): bool {
        const count = selected?.windows.length || 0;
        if (count < 2) return false;
        column = Math.max(0, Math.min(count - 1, column + by));
        return true;
    }

    function accept(group = selected, index = column): bool {
        if (!group?.workspace) return false;
        if (group.windows.length) {
            const address = group.windows[index]?.address;
            if (!address) return false;
            focusRequested(`hl.dsp.focus({ window = "address:${address}" })`);
        } else {
            if (!Number.isInteger(group.workspace.id)) return false;
            focusRequested(`hl.dsp.focus({ workspace = ${group.workspace.id} })`);
        }
        return true;
    }

    component Caption: Label {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        clip: true
        spacing: 6
        model: root.rows.length
        currentIndex: count ? root.row : -1
        highlightMoveDuration: 0
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        Momentum {}

        delegate: Rectangle {
            id: band

            required property int index
            readonly property var group: root.rows[index]
            readonly property bool selected: root.row === index

            width: list.width
            height: 62
            color: Theme.alpha(Theme.fg, selected ? 0.09 : 0.035)

            Column {
                id: heading

                x: 10
                width: Math.min(band.width * 0.3, 126)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Caption { width: parent.width; text: band.group?.workspace.focused ? "WORKSPACE · CURRENT" : "WORKSPACE"; color: Theme.muted; font.pixelSize: 10 }
                Caption { width: parent.width; text: band.group?.name || ""; color: band.selected ? Theme.accent : Theme.fgBright; font.bold: true }
            }

            MouseArea {
                width: strip.count ? strip.x : band.width
                height: band.height
                onClicked: root.accept(band.group, band.selected ? root.column : 0)
            }

            ListView {
                id: strip

                x: heading.x + heading.width + 8
                width: Math.max(0, band.width - x - 6)
                height: band.height - 12
                anchors.verticalCenter: parent.verticalCenter
                orientation: ListView.Horizontal
                model: band.group?.windows.length || 0
                currentIndex: count && band.selected ? root.column : -1
                highlightMoveDuration: 0
                keyNavigationEnabled: false
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                spacing: 4
                Momentum { orientation: Qt.Horizontal }

                delegate: Rectangle {
                    id: tile

                    required property int index
                    readonly property var windowInfo: band.group?.windows[index]
                    readonly property bool selected: index === strip.currentIndex
                    width: Math.min(200, strip.width)
                    height: strip.height
                    color: Theme.alpha(tile.selected ? Theme.accent : Theme.fg, tile.selected ? 0.17 : 0.05)
                    border.color: tile.selected ? Theme.accent : "transparent"

                    Column {
                        x: 8
                        width: parent.width - x * 2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Caption { width: parent.width; text: tile.windowInfo?.app ?? ""; color: tile.selected ? Theme.accent : Theme.fgBright; font.bold: true }
                        Caption { width: parent.width; text: tile.windowInfo?.title || "Untitled"; color: Theme.fg }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.accept(band.group, tile.index)
                    }
                }
            }

            Caption {
                x: strip.x
                anchors.verticalCenter: parent.verticalCenter
                visible: strip.count === 0
                text: "Empty workspace"
                color: Theme.muted
            }
        }
    }

    Label {
        anchors.centerIn: parent
        visible: !root.rows.length
        text: root.workspaces.length ? "No matching workspace or window" : "No Hyprland workspaces available"
        color: Theme.muted
    }
}
