pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.style
import qs.widgets

Item {
    id: root

    property string query: ""
    property string choice: ""
    readonly property var player: Media.players.find(p => Media.key(p) === choice) ?? Media.playing ?? Media.player
    readonly property var matches: Media.players.filter(p => [Media.label(p), p.trackTitle, p.trackArtist, p.trackAlbum].some(s => s?.toLowerCase().includes(query.trim().toLowerCase())))
    readonly property var controls: !player || query.trim() ? [] : [
        { id: "previous", label: "Previous", icon: "󰒮", enabled: player.canGoPrevious },
        { id: "toggle", label: player.isPlaying ? "Pause" : "Play", icon: player.isPlaying ? "󰏤" : "󰐊", enabled: player.canTogglePlaying },
        { id: "next", label: "Next", icon: "󰒭", enabled: player.canGoNext }
    ].filter(c => c.enabled)
    readonly property int offset: controls.length ? 1 : 0
    readonly property string hint: "↑↓ Playback / player   ←→ Control   Enter to apply"
    property int row: 0
    property string button: "toggle"
    readonly property int column: Math.max(0, controls.findIndex(c => c.id === button))
    signal clearSearch()

    onQueryChanged: row = 0
    onMatchesChanged: row = Math.max(0, Math.min(row, matches.length + offset - 1))
    onOffsetChanged: row = 0

    function step(by: int): void { row = Math.max(0, Math.min(matches.length + offset - 1, row + by)); }
    function horizontal(by: int): bool {
        if (row || !offset) return false;
        button = controls[Math.max(0, Math.min(controls.length - 1, column + by))].id;
        return true;
    }
    function transport(id: string): void {
        const p = player;
        if (!p || !controls.some(c => c.id === id)) return;
        choice = Media.key(p);
        if (id === "toggle") p.togglePlaying();
        else if (id === "next") p.next();
        else if (id === "previous") p.previous();
    }
    function selectPlayer(p): void {
        if (!p || !Media.players.includes(p)) return;
        choice = Media.key(p);
        Media.select(p);
        clearSearch();
        button = "toggle";
        row = 0;
    }
    function accept(): void {
        if (offset && row === 0) transport(controls[column].id);
        else selectPlayer(matches[row - offset]);
    }

    Column {
        id: header
        x: 14; width: parent.width - 2 * x
        visible: !!root.player
        spacing: 8
        SectionHeader { text: root.player ? Media.label(root.player).toUpperCase() : ""; textFormat: Text.PlainText; width: parent.width; maximumLineCount: 1; elide: Text.ElideRight }
        MediaCard {
            player: root.player
            artSize: 92; textWidth: header.width - artSize - Metrics.popoutPadding
            showButtons: false
        }
        Row {
            visible: root.offset > 0
            width: parent.width
            spacing: 5
            Repeater {
                model: root.controls.length
                Rectangle {
                    id: cell
                    required property int index
                    readonly property var control: root.controls[index]
                    width: (header.width - (root.controls.length - 1) * 5) / Math.max(1, root.controls.length)
                    height: 36
                    color: Theme.alpha(Theme.fg, hover.hovered ? 0.09 : 0.05)
                    border.color: root.row === 0 && root.column === index ? Theme.accent : "transparent"
                    Row {
                        anchors.centerIn: parent; spacing: 6
                        Icon { anchors.verticalCenter: parent.verticalCenter; text: cell.control?.icon ?? ""; color: Theme.accent }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: cell.control?.label ?? "" }
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: control?.label ?? ""
                    Accessible.onPressAction: root.transport(control.id)
                    HoverHandler { id: hover }
                    TapHandler { onTapped: { root.row = 0; root.button = cell.control.id; root.transport(root.button); } }
                }
            }
        }
        SectionHeader { text: "PLAYERS" }
    }
    ListView {
        id: list
        anchors { top: header.bottom; topMargin: 4; bottom: parent.bottom; left: header.left; right: header.right }
        clip: true; spacing: 3
        boundsBehavior: Flickable.StopAtBounds; keyNavigationEnabled: false
        model: root.matches.length
        currentIndex: root.row - root.offset
        highlightMoveDuration: 0
        Momentum {}
        delegate: Rectangle {
            id: source
            required property int index
            readonly property var p: root.matches[index]
            width: list.width; height: 36
            color: Theme.alpha(Theme.fg, 0.04)
            border.color: index === list.currentIndex ? Theme.accent : "transparent"
            Label {
                x: 10; width: Math.max(0, stateLabel.x - x - 10); anchors.verticalCenter: parent.verticalCenter
                text: source.p ? Media.label(source.p) : ""; textFormat: Text.PlainText; elide: Text.ElideRight
                color: source.p === root.player ? Theme.accent : Theme.fg
            }
            Label {
                id: stateLabel
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: source.p?.isPlaying ? "Playing" : source.p === root.player ? "Selected" : ""
                color: Theme.muted
            }
            TapHandler { onTapped: root.selectPlayer(source.p) }
        }
        Label { anchors.centerIn: parent; visible: !!root.player && !root.matches.length; text: "No matching players"; color: Theme.muted }
    }
    Label { anchors.centerIn: parent; visible: !root.player; text: "No media players available"; color: Theme.muted }
}
