pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs.services
import qs.widgets

Column {
    id: root

    property bool embedded: false
    property bool browsing: false
    property var matches: label => true
    signal requestSearchFocus
    signal editorOpened(Item field)

    function back(): bool {
        if (!browsing) return false;
        browsing = false;
        return true;
    }

    onPoweredChanged: if (!powered) browsing = false
    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter?.enabled ?? false
    readonly property var devices: Bluetooth.devices.values.filter(d => d.paired || d.connected).sort((a, b) => b.connected - a.connected)

    visible: !!adapter
    spacing: 2

    Loader {
        width: root.width
        active: root.browsing && root.powered && root.visible
        visible: active
        sourceComponent: Component {
            BluetoothPairing {
                adapter: root.adapter
                matches: root.matches
                onBackRequested: root.back()
                onRequestSearchFocus: root.requestSearchFocus()
                onEditorOpened: field => root.editorOpened(field)
            }
        }
    }

    Toggle {
        width: parent.width
        visible: !root.browsing && root.matches("Bluetooth radio")
        icon: root.powered ? "󰂯" : "󰂲"
        label: "Bluetooth"
        checked: root.powered
        onToggled: root.adapter.enabled = !root.adapter.enabled
    }

    Repeater {
        model: ScriptModel {
            values: root.powered && !root.browsing ? root.devices : []
        }

        PickRow {
            id: entry

            required property BluetoothDevice modelData

            readonly property bool busy: modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting

            width: root.width
            visible: root.matches(modelData.name)
            enabled: !busy
            icon: modelData.connected ? "󰂱" : "󰂯"
            label: modelData.name
            detail: busy ? (modelData.state === BluetoothDeviceState.Connecting ? "Connecting…" : "Disconnecting…") : !modelData.connected ? "" : modelData.batteryAvailable ? `${Math.round(modelData.battery * 100)}%` : "Connected"
            active: modelData.connected
            onClicked: modelData.connected ? modelData.disconnect() : modelData.connect()

            DividerGlide { visible: entry.busy }
        }
    }

    PickRow {
        width: parent.width
        visible: root.powered && !root.browsing && root.matches(label)
        icon: "󰂰"
        label: "Pair new device…"
        onClicked: {
            if (root.embedded) {
                root.browsing = true;
            } else {
                Quickshell.execDetached(["blueman-manager"]);
                Panels.close();
            }
        }
    }
}
