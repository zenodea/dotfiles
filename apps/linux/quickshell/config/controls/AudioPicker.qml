pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.style
import qs.widgets

Column {
    id: root

    property bool embedded: false
    property string direction: ""
    property var matches: label => true
    readonly property var nodes: Pipewire.nodes.values.filter(n => n?.audio)
    readonly property var outputs: nodes.filter(n => n.isSink && !n.isStream)
    readonly property var inputs: nodes.filter(n => !n.isSink && !n.isStream)
    readonly property var hidden: ["speech-dispatcher-dummy"]
    readonly property var streams: nodes.filter(n => n.isStream && n.isSink === (direction !== "input") && !hidden.includes(n.name))
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property bool micMuted: source?.audio?.muted ?? false

    spacing: 2

    PwObjectTracker {
        objects: root.nodes
    }

    AudioLevel {
        width: root.width
        node: Pipewire.defaultAudioSink
        label: "Output volume"
        visible: root.embedded && root.direction !== "input" && !!node?.audio && root.matches(label)
    }

    PopoutLabel {
        visible: !root.embedded && root.outputs.length > 1
        text: "Output"
    }

    Repeater {
        model: ScriptModel {
            values: root.direction !== "input" && (root.embedded || root.outputs.length > 1) ? root.outputs : []
        }

        PickRow {
            required property PwNode modelData

            width: root.width
            visible: root.matches("Output " + label)
            icon: "󰓃"
            label: modelData?.description || modelData?.name || ""
            detail: root.embedded && active ? "Default output" : ""
            active: modelData === Pipewire.defaultAudioSink
            onClicked: Pipewire.preferredDefaultAudioSink = modelData
        }
    }

    AudioLevel {
        width: root.width
        node: root.source
        label: "Microphone input volume"
        visible: root.embedded && root.direction !== "output" && !!node?.audio && root.matches(label)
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
            values: root.direction !== "output" && (root.embedded || root.inputs.length > 1) ? root.inputs : []
        }

        PickRow {
            required property PwNode modelData

            width: root.width
            visible: root.matches("Microphone input " + label)
            icon: "󰍬"
            label: modelData?.description || modelData?.name || ""
            detail: root.embedded && active ? "Default input" : ""
            active: modelData === Pipewire.defaultAudioSource
            onClicked: Pipewire.preferredDefaultAudioSource = modelData
        }
    }

    Repeater {
        model: ScriptModel {
            values: root.streams
        }

        AudioLevel {
            required property PwNode modelData

            width: root.width
            node: modelData
            label: modelData?.properties?.["application.name"] || modelData?.description || modelData?.name || ""
            visible: !!node?.audio && root.matches(label)
        }
    }
}
