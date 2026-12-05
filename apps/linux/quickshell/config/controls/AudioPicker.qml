pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.style
import qs.widgets

Column {
    id: root

    property bool embedded: false
    property var matches: label => true
    readonly property var nodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var outputs: nodes.filter(n => n.isSink && !n.isStream)
    readonly property var inputs: nodes.filter(n => !n.isSink && !n.isStream)
    readonly property var hidden: ["speech-dispatcher-dummy"]
    readonly property var streams: nodes.filter(n => n.isSink && n.isStream && !hidden.includes(n.name))
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property bool micMuted: source?.audio?.muted ?? false

    spacing: 2

    PwObjectTracker {
        objects: root.nodes
    }

    component Level: Column {
        id: level

        required property PwNode node
        required property string label

        width: root.width
        visible: !!node?.audio && root.matches(label)
        topPadding: 6
        spacing: 2

        PopoutLabel {
            width: parent.width
            text: level.label
            textFormat: Text.PlainText
            elide: Text.ElideRight
        }

        SliderRow {
            width: parent.width
            readonly property var audio: level.node?.audio ?? null
            readonly property bool muted: audio?.muted ?? false
            icon: level.node && !level.node.isSink ? (muted ? "󰍭" : "󰍬") : (muted ? "󰝟" : "󰕾")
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

    Level {
        node: Pipewire.defaultAudioSink
        label: "Output volume"
        visible: root.embedded && !!node?.audio && root.matches(label)
    }

    PopoutLabel {
        visible: !root.embedded && root.outputs.length > 1
        text: "Output"
    }

    Repeater {
        model: ScriptModel {
            values: root.embedded || root.outputs.length > 1 ? root.outputs : []
        }

        PickRow {
            required property PwNode modelData

            width: root.width
            visible: root.matches("Output " + label)
            icon: "󰓃"
            label: modelData.description || modelData.name
            detail: root.embedded && active ? "Default output" : ""
            active: modelData === Pipewire.defaultAudioSink
            onClicked: Pipewire.preferredDefaultAudioSink = modelData
        }
    }

    Level {
        node: root.source
        label: "Microphone input volume"
        visible: root.embedded && !!node?.audio && root.matches(label)
    }

    Toggle {
        width: parent.width
        visible: !root.embedded && !!root.source
        icon: root.micMuted ? "󰍭" : "󰍬"
        label: "Microphone"
        checked: !root.micMuted
        onToggled: {
            if (root.source?.audio)
                root.source.audio.muted = !root.source.audio.muted;
        }
    }

    Repeater {
        model: ScriptModel {
            values: root.embedded || root.inputs.length > 1 ? root.inputs : []
        }

        PickRow {
            required property PwNode modelData

            width: root.width
            visible: root.matches("Microphone input " + label)
            icon: "󰍬"
            label: modelData.description || modelData.name
            detail: root.embedded && active ? "Default input" : ""
            active: modelData === Pipewire.defaultAudioSource
            onClicked: Pipewire.preferredDefaultAudioSource = modelData
        }
    }

    Repeater {
        model: ScriptModel {
            values: root.streams
        }

        Level {
            required property PwNode modelData

            node: modelData
            label: modelData.properties["application.name"] || modelData.description || modelData.name
        }
    }
}
