pragma ComponentBehavior: Bound

import QtQuick
import qs.controls
import qs.style
import qs.widgets

Item {
    id: root

    property string page: ""
    property string query: ""
    signal requestSearchFocus
    signal clearSearch

    readonly property bool soundPage: page === "input" || page === "output"
    readonly property string hint: soundPage ? "↑↓ Select  ·  ←→ Volume  ·  Enter mute / select device" : "Type to filter  ·  ↑↓ Select  ·  Enter activate"
    readonly property var rows: {
        const found = [];
        collect(loader.item, found);
        return found;
    }
    property Item chosen: null
    readonly property Item current: rows.includes(chosen) ? chosen : rows[0] ?? null

    function matches(label: string): bool {
        return label.toLowerCase().includes(query.trim().toLowerCase());
    }

    // These are the same navigable controls as the drawer, but its Nav owns another window.
    function collect(item: Item, found: var): void {
        if (!item || !item.visible || !item.enabled)
            return;
        if (item.navigable === true) {
            found.push(item);
            return;
        }
        for (const child of item.children)
            collect(child, found);
    }

    function reveal(item: Item): void {
        if (!item || !item.visible)
            return;
        const y = item.mapToItem(flick.contentItem, 0, 0).y;
        if (y < flick.contentY + 5)
            flick.contentY = Math.max(0, y - 5);
        else if (y + item.height > flick.contentY + flick.height - 5)
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, y + item.height - flick.height + 5));
    }

    function step(by: int): void {
        chosen = rows[Math.max(0, Math.min(rows.length - 1, rows.indexOf(current) + by))] ?? null;
        reveal(chosen);
    }

    function accept(): void {
        current?.activate();
    }

    function back(): bool {
        return loader.item?.back?.() ?? false;
    }

    function horizontal(by: int): bool {
        if (typeof current?.adjust !== "function")
            return false;
        current.adjust(by);
        return true;
    }

    function reset(): void {
        chosen = null;
        flick.contentY = 0;
    }

    onPageChanged: reset()
    onQueryChanged: reset()

    Flickable {
        id: flick

        anchors.fill: parent
        clip: true
        contentHeight: loader.height + 10
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Momentum {}

        Loader {
            id: loader

            x: 16
            y: 5
            width: flick.width - 2 * x
            active: root.visible
            sourceComponent: root.soundPage ? audio : ({ wifi, bluetooth, vpn })[root.page] ?? null
        }

        TapHandler {
            id: tap

            onPressedChanged: {
                if (!pressed)
                    return;
                for (const row of root.rows) {
                    if (row.contains(row.mapFromItem(parent, point.position))) {
                        root.chosen = row;
                        break;
                    }
                }
            }
        }
    }

    Rectangle {
        parent: root.current ?? root
        anchors.fill: parent
        visible: !!root.current
        color: "transparent"
        border.width: Metrics.borderWidth
        border.color: Theme.accent
    }

    Label {
        anchors.centerIn: parent
        visible: !loader.item?.visible || !loader.item.implicitHeight
        color: Theme.muted
        text: root.query.trim() ? "No matching controls" : ({wifi: "No Wi-Fi adapter available", bluetooth: "No Bluetooth adapter available", vpn: "Mullvad VPN is not available", input: "No input devices available", output: "No output devices available"})[root.page] ?? ""
    }

    Component {
        id: wifi
        WifiPicker {
            scanning: true
            embedded: true
            matches: root.matches
            onRequestSearchFocus: root.requestSearchFocus()
            onEditorOpened: field => Qt.callLater(root.reveal, field)
        }
    }

    Component {
        id: bluetooth
        BluetoothPicker {
            embedded: true
            matches: root.matches
            onBrowsingChanged: {
                root.reset();
                root.clearSearch();
            }
            onRequestSearchFocus: root.requestSearchFocus()
            onEditorOpened: field => Qt.callLater(root.reveal, field)
        }
    }

    Component {
        id: vpn
        VpnPicker { matches: root.matches }
    }

    Component {
        id: audio
        AudioPicker { matches: root.matches; embedded: true; direction: root.page }
    }
}
