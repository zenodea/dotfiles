pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Pipewire
import qs.style
import qs.widgets

Column {
    id: root

    required property PwNode node
    required property string label

    topPadding: 6
    spacing: 2

    PopoutLabel {
        width: parent.width
        text: root.label
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    SliderRow {
        width: parent.width
        readonly property var audio: root.node?.audio ?? null
        readonly property bool muted: audio?.muted ?? false
        icon: root.node && !root.node.isSink ? (muted ? "󰍭" : "󰍬") : (muted ? "󰝟" : "󰕾")
        iconColour: muted ? Theme.muted : Theme.fg
        valueText: muted ? "Muted" : `${Math.round(value * 100)}%`
        value: muted ? 0 : (audio?.volume ?? 0)
        onIconClicked: { if (audio) audio.muted = !muted; }
        onMoved: v => {
            if (audio) {
                audio.muted = false;
                audio.volume = v;
            }
        }
    }
}
