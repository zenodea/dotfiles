pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.style
import qs.widgets

Item {
    id: root
    property string query: ""
    property var items: Notifs.all
    signal dismissed()

    readonly property var rows: {
        const q = query.trim().toLowerCase();
        return items.slice().reverse().filter(n => n && [n.appName, n.summary, n.body].some(s => (s || "").toLowerCase().includes(q)));
    }
    property var chosen: null
    property bool clearSelected: false
    property var pending: null
    readonly property bool canClear: items.length > 0 && !query.trim()
    readonly property int row: clearSelected && canClear ? rows.length : Math.max(0, rows.indexOf(chosen))
    readonly property string hint: pending ? "Enter to confirm clear all  ·  Esc to cancel"
        : "↑↓ Select  ·  Enter open  ·  " + (query ? "Ctrl+Delete" : "Delete") + " dismiss  ·  Type to filter"

    onQueryChanged: { chosen = null; clearSelected = false; pending = null; }
    onItemsChanged: { pending = null; if (!items.length) clearSelected = false; }

    function step(by: int): bool {
        if (!rows.length || pending) return false;
        const next = Math.max(0, Math.min(rows.length - (canClear ? 0 : 1), row + by));
        chosen = rows[next] ?? null;
        clearSelected = next === rows.length;
        return true;
    }
    function openItem(n): bool {
        if (pending || !n || !rows.includes(n)) return false;
        clearSelected = false;
        chosen = n;
        const action = n.actions?.[0];
        if (!action) return false;
        action.invoke();
        dismissed();
        return true;
    }
    function dismissItem(n): bool {
        if (pending || !n || !rows.includes(n)) return false;
        n.dismiss();
        return true;
    }
    function dismissSelected(): bool { return dismissItem(rows[row]); }
    function clear(): bool {
        if (!canClear) return false;
        clearSelected = true;
        if (!pending) { pending = items.slice(); return true; }
        const snapshot = pending;
        pending = null;
        clearSelected = false;
        for (const n of snapshot) if (n && items.includes(n)) n.dismiss();
        return true;
    }
    function accept(): bool { return clearSelected && canClear ? clear() : openItem(rows[row]); }
    function back(): bool {
        if (!pending) return false;
        pending = null;
        return true;
    }

    component Caption: Label {
        textFormat: Text.PlainText
        maximumLineCount: 1
        elide: Text.ElideRight
    }
    Caption {
        id: heading
        x: 16; width: parent.width - x * 2; height: 28
        verticalAlignment: Text.AlignVCenter
        text: root.query.trim() ? `${root.rows.length} matching · ${root.items.length} waiting` : `${root.items.length} waiting`
        color: Theme.muted
    }
    ListView {
        id: list
        anchors { top: heading.bottom; bottom: footer.top; left: parent.left; right: parent.right; margins: 4; leftMargin: 14; rightMargin: 14 }
        clip: true
        model: root.rows.length
        currentIndex: root.row < count ? root.row : -1
        highlightMoveDuration: 0
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        Momentum {}
        delegate: Rectangle {
            id: tile
            required property int index
            readonly property var n: root.rows[index]
            width: list.width; height: 46
            color: ListView.isCurrentItem ? Theme.alpha(Theme.accent, 0.15) : "transparent"
            Column {
                x: 8; anchors.verticalCenter: parent.verticalCenter; width: remove.x - x - 4
                Caption { width: parent.width; text: [tile.n?.appName, tile.n?.summary].filter(Boolean).join(" · ") || "Notification" }
                Caption { width: parent.width; text: tile.n?.body || ""; visible: !!text; color: Theme.muted }
            }
            MouseArea { anchors.fill: parent; anchors.rightMargin: remove.width; onClicked: root.openItem(tile.n) }
            Caption {
                id: remove
                anchors.right: parent.right; width: 74; height: parent.height
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: "Dismiss"; color: Theme.muted
                MouseArea { anchors.fill: parent; onClicked: root.dismissItem(tile.n) }
            }
        }
    }
    Caption {
        anchors.centerIn: parent; visible: !root.rows.length
        text: root.items.length ? "No matching notifications" : "No waiting notifications"
        color: Theme.muted
    }
    Rectangle {
        id: footer
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 }
        height: root.canClear ? 32 : 0; visible: height > 0
        color: root.clearSelected ? Theme.alpha(Theme.accent, 0.15) : "transparent"
        Caption {
            x: 8; anchors.verticalCenter: parent.verticalCenter
            text: root.pending ? `Confirm clear all ${root.pending.length}?` : "Clear all…"
            color: root.pending ? Theme.red : Theme.fg
        }
        MouseArea { anchors.fill: parent; anchors.rightMargin: cancel.visible ? cancel.width : 0; onClicked: root.clear() }
        Caption {
            id: cancel
            anchors.right: parent.right; width: 74; height: parent.height
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            visible: !!root.pending; text: "Cancel"
            MouseArea { anchors.fill: parent; onClicked: root.back() }
        }
    }
}
