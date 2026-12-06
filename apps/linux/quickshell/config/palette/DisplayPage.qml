pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.style
import qs.widgets

Item {
    id: root

    property string query: ""
    property var backlight: Brightness
    property var night: Night
    property var screens: Quickshell.screens
    property var compositor: Hyprland
    readonly property var monitors: compositor.monitors.values
    readonly property string device: backlight.device
    readonly property bool writable: backlight.available && backlight.writable
    readonly property bool nightReady: night.available && night.temperature > 0
    property int draft: -1
    readonly property int targetPercent: draft < 0 ? backlight.percent : draft
    property int row: 0
    readonly property var selected: rows[row]
    readonly property string hint: selected?.kind === "brightness" && writable ? "↑↓ Browse   ←→ Adjust by 5%   Enter to apply"
        : selected?.kind === "night" && nightReady ? "↑↓ Browse   Enter to toggle Night Light" : "↑↓ Browse   Type to filter controls or monitors"

    readonly property var rows: {
        const result = [];
        const term = query.trim().toLowerCase();
        function add(kind, title, detail, keywords) {
            if (`${title} ${detail} ${keywords}`.toLowerCase().includes(term))
                result.push({kind, title, detail});
        }
        add("brightness", "Brightness", backlight.available ? `${backlight.percent}% · ${device}${writable ? "" : " · Read only"}` : "No backlight detected", "backlight");
        add("night", "Night Light", nightReady ? `${night.on ? "On" : "Off"} · ${night.temperature} K` : "Unavailable · hyprsunset", "temperature warmth");

        function output(monitor, screen) {
            const name = monitor?.name || screen?.name || "Display";
            const desc = monitor?.description || screen?.model;
            const mode = monitor?.lastIpcObject;
            const detail = [];
            if (mode?.width > 0 && mode.height > 0) detail.push(`${mode.width} × ${mode.height} px`);
            else if (screen?.width > 0 && screen.height > 0) detail.push(`${screen.width} × ${screen.height} logical`);
            if (mode?.refreshRate > 0) detail.push(`${Math.round(mode.refreshRate * 100) / 100} Hz`);
            const scale = monitor?.scale || screen?.devicePixelRatio;
            if (scale > 0) detail.push(`${Math.round(scale * 100) / 100}× scale`);
            add("monitor", desc && desc !== name ? `${name} · ${desc}` : name, detail.join(" · ") || "Mode unavailable", "display monitor output");
        }
        for (const m of monitors) if (m) output(m, screens.find(s => s?.name === m.name));
        for (const s of screens) if (s && !monitors.some(m => m?.name === s.name)) output(null, s);
        if (!monitors.length && !screens.length) add("monitor", "No connected displays", "Monitor information unavailable", "output");
        return result;
    }

    onRowChanged: draft = -1
    onQueryChanged: { row = 0; draft = -1; }
    onDeviceChanged: draft = -1
    onWritableChanged: draft = -1
    onRowsChanged: row = Math.min(row, Math.max(0, rows.length - 1))

    function step(by: int): void {
        row = Math.max(0, Math.min(rows.length - 1, row + by));
    }
    function horizontal(by: int): bool {
        if (selected?.kind !== "brightness" || !writable) return false;
        draft = Math.max(1, Math.min(100, targetPercent + by * 5));
        return true;
    }
    function accept(): bool {
        if (selected?.kind === "brightness" && writable && draft >= 0 && draft !== backlight.percent) {
            backlight.set(draft);
            draft = -1;
            return true;
        }
        if (selected?.kind === "night" && nightReady) {
            night.toggle();
            return true;
        }
        return false;
    }

    Timer {
        running: root.visible
        triggeredOnStart: true
        repeat: true
        interval: 2000
        onTriggered: {
            root.night.refresh();
            // Refresh rate is only supplied in Hyprland's last monitor snapshot.
            if (root.monitors.length) root.compositor.refreshMonitors();
        }
    }

    component Action: Rectangle {
        id: action
        required property string caption
        required property string description
        signal clicked()
        width: Math.max(34, face.implicitWidth + 20); height: 32
        radius: Metrics.radius
        color: Theme.alpha(Theme.accent, enabled ? (hover.hovered ? 0.24 : 0.12) : 0.04)
        Accessible.role: Accessible.Button
        Accessible.name: description
        Accessible.onPressAction: if (enabled) clicked()
        Label { id: face; anchors.centerIn: parent; text: action.caption; color: action.enabled ? Theme.accent : Theme.muted }
        HoverHandler { id: hover }
        TapHandler { onTapped: action.clicked() }
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        clip: true
        spacing: 5
        model: root.rows.length
        currentIndex: count ? root.row : -1
        highlightMoveDuration: 0
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds
        Momentum {}

        delegate: Rectangle {
            id: entry
            required property int index
            readonly property var dataRow: root.rows[index]
            readonly property bool current: root.row === index
            width: list.width; height: 58
            radius: Metrics.radius
            color: Theme.alpha(Theme.fg, current ? 0.085 : 0.035)
            Rectangle { width: 3; height: parent.height - 12; anchors.verticalCenter: parent.verticalCenter; visible: entry.current; color: Theme.accent }
            Icon {
                id: icon
                x: 14; anchors.verticalCenter: parent.verticalCenter
                text: entry.dataRow?.kind === "brightness" ? "󰃠" : entry.dataRow?.kind === "night" ? "󰖔" : "󰍹"
                color: entry.current ? Theme.accent : Theme.muted
                font.pixelSize: 21
            }
            Column {
                x: icon.x + icon.width + 12
                width: (controls.visible ? controls.x : parent.width) - x - 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Label { width: parent.width; text: entry.dataRow?.title ?? ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.fgBright; font.pixelSize: 14; font.bold: true }
                Label { width: parent.width; text: entry.dataRow?.detail ?? ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.muted }
            }
            MouseArea { anchors.fill: parent; onClicked: root.row = entry.index }
            Row {
                id: controls
                visible: entry.dataRow?.kind !== "monitor"
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                Action {
                    visible: entry.dataRow?.kind === "brightness"; enabled: root.writable && root.targetPercent > 1
                    caption: "−"; description: "Decrease proposed brightness"
                    onClicked: { root.row = entry.index; root.horizontal(-1); }
                }
                Label {
                    visible: entry.dataRow?.kind === "brightness"
                    width: 44; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignHCenter
                    text: root.backlight.available ? `${root.targetPercent}%` : "—"; color: root.draft >= 0 ? Theme.accent : Theme.fg
                }
                Action {
                    visible: entry.dataRow?.kind === "brightness"; enabled: root.writable && root.targetPercent < 100
                    caption: "+"; description: "Increase proposed brightness"
                    onClicked: { root.row = entry.index; root.horizontal(1); }
                }
                Action {
                    visible: entry.dataRow?.kind === "brightness"; enabled: root.writable && root.draft >= 0 && root.draft !== root.backlight.percent
                    caption: "Apply"; description: "Apply proposed brightness"
                    onClicked: { root.row = entry.index; root.accept(); }
                }
                Action {
                    visible: entry.dataRow?.kind === "night"; enabled: root.nightReady
                    caption: root.nightReady ? (root.night.on ? "Turn off" : "Turn on") : "Unavailable"; description: "Toggle Night Light"
                    onClicked: { root.row = entry.index; root.accept(); }
                }
            }
        }
    }
    Label { anchors.centerIn: parent; visible: !root.rows.length; text: "No matching control or monitor"; color: Theme.muted }
}
