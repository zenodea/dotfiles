pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.style
import qs.widgets

Item {
    id: root

    property string query: ""
    property var items: Tray.items
    property Component openerComponent: Component { QsMenuOpener {} }
    signal clearSearch()
    signal dismissed()

    // A child handle is borrowed from its parent: keep every visited opener alive until Back.
    property var trail: []
    readonly property var app: trail[0]?.source
    readonly property var current: trail[trail.length - 1]?.opener
    readonly property bool available: {
        if (!current) return false;
        if (!app || !items.includes(app) || !app.hasMenu || !app.menu || app.menu !== trail[0].opener.menu) return false;
        for (let i = 1; i < trail.length; ++i) {
            const entry = trail[i].source;
            if (!entry?.enabled || entry.isSeparator || !entry.hasChildren || !trail[i - 1].opener.children?.values.includes(entry)) return false;
        }
        return true;
    }
    readonly property string hint: "↑↓ Select  ·  " + (rows[row]?.active ? (rows[row].browse ? "Enter to browse  ·  " : "Enter to activate  ·  ") : "") + (canAlternate(rows[row]?.source) ? "Alt+Enter alternate  ·  " : "") + "Type to filter  ·  Esc back"

    function appName(item): string { return item?.title || item?.tooltipTitle || item?.id || "Tray application"; }
    function canActivate(item): bool { return !!item && !item.onlyMenu && typeof item.activate === "function"; }

    function canAlternate(item): bool { return !current && !!item && !item.onlyMenu && !item.hasMenu && typeof item.secondaryActivate === "function"; }
    function alternate(index = row): bool {
        const item = rows[index]?.source;
        if (!canAlternate(item)) return false;
        item.secondaryActivate();
        dismissed();
        return true;
    }

    readonly property var rows: {
        const q = query.trim().toLowerCase();
        if (!current) {
            return items.filter(item => item && [appName(item), item.id, item.tooltipTitle].some(t => t?.toLowerCase().includes(q))).map(item => {
                const browse = !!(item.hasMenu && item.menu);
                return { source: item, label: appName(item), browse, active: browse || canActivate(item), tag: browse ? "Menu  ›" : canActivate(item) ? "Activate" : "Unavailable" };
            });
        }
        if (!available) return [];
        const result = [];
        if (trail.length === 1 && canActivate(app)) {
            const label = "Activate " + appName(app);
            if (label.toLowerCase().includes(q)) result.push({ source: app, label, active: true, tag: "Application" });
        }
        for (const entry of current.children?.values ?? []) {
            if (!entry || entry.isSeparator) continue;
            const label = entry.text || "Unlabeled item";
            if (!label.toLowerCase().includes(q)) continue;
            result.push({ source: entry, label, browse: entry.hasChildren, active: entry.enabled && (entry.hasChildren || typeof entry.triggered === "function"),
                tag: !entry.enabled ? "Disabled" : entry.hasChildren ? "Submenu  ›" : entry.checkState === Qt.Checked ? "Checked" : "" });
        }
        return result;
    }

    property int row: 0
    onRowsChanged: row = Math.max(0, Math.min(row, rows.length - 1))
    onQueryChanged: row = 0
    function step(by: int): bool {
        if (!rows.length) return false;
        row = Math.max(0, Math.min(rows.length - 1, row + by));
        return true;
    }
    function accept(index = row): bool {
        const action = rows[index];
        if (!action?.active || !action.source) return false;
        const source = action.source;
        if (action.browse) {
            const opener = openerComponent.createObject(root, { menu: current ? source : source.menu });
            if (!opener) return false;
            trail = [...trail, { source, opener }];
            clearSearch();
            row = 0;
        } else {
            if (!current || source === app) source.activate();
            else source.triggered();
            dismissed();
        }
        return true;
    }
    function back(): bool {
        if (!current) return false;
        const last = trail[trail.length - 1];
        trail = trail.slice(0, -1);
        last.opener.destroy();
        clearSearch();
        row = Math.max(0, rows.findIndex(r => r.source === last.source));
        return true;
    }

    component Caption: Label {
        textFormat: Text.PlainText
        maximumLineCount: 1
        elide: Text.ElideRight
    }

    Caption {
        id: crumb
        x: 14
        width: root.width - 2 * x
        height: root.current ? 28 : 0
        verticalAlignment: Text.AlignVCenter
        visible: height > 0
        text: "‹  " + root.trail.map((level, i) => i === 0 ? root.appName(level.source) : (level.source?.text || "Submenu")).join("  /  ")
        color: Theme.accent
        MouseArea { anchors.fill: parent; onClicked: root.back() }
    }
    ListView {
        id: list
        anchors { top: crumb.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
        clip: true
        model: root.rows.length
        currentIndex: count ? root.row : -1
        highlightMoveDuration: 0
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        Momentum {}

        delegate: Rectangle {
            id: tile
            required property int index
            readonly property var action: root.rows[index]
            width: list.width
            height: 36
            color: ListView.isCurrentItem ? Theme.alpha(Theme.accent, 0.15) : area.containsMouse ? Theme.alpha(Theme.fg, 0.06) : "transparent"

            Image {
                id: icon
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                source: tile.action?.source?.icon || ""
                width: source.toString() ? 18 : 0
                height: width
                sourceSize.width: 36
                sourceSize.height: 36
                fillMode: Image.PreserveAspectFit
            }
            Caption {
                anchors { left: icon.right; leftMargin: icon.width ? 8 : 0; right: tag.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: tile.action?.label || ""
                color: tile.action?.active ? Theme.fgBright : Theme.muted
            }
            Caption {
                id: tag
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: tile.action?.tag || ""
                color: Theme.muted
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                enabled: tile.action?.active || root.canAlternate(tile.action?.source)
                acceptedButtons: root.canAlternate(tile.action?.source) ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
                onClicked: event => event.button === Qt.RightButton ? root.alternate(tile.index) : root.accept(tile.index)
            }
        }
    }
    Caption {
        anchors.centerIn: parent
        visible: !root.rows.length
        text: root.current && !root.available ? "Menu no longer available" : root.query.trim() ? "No matches"
            : root.current ? "No menu actions available" : "No tray applications available"
        color: Theme.muted
    }
}
