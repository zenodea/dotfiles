pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property string address: {
        const found = /^bluez_output\.((?:[0-9A-F]{2}_){5}[0-9A-F]{2})/i.exec(Pipewire.defaultAudioSink?.name ?? "");
        return found ? found[1].replace(/_/g, ":") : "";
    }

    property string model: ""
    property var batteries: []
    property string mode: ""

    readonly property bool active: model !== ""

    function setMode(name: string): void {
        if (proc.running)
            proc.write(`mode ${name}\n`);
    }

    function load(data: string): void {
        let d;
        try {
            d = JSON.parse(data);
        } catch (e) {
            return;
        }
        root.model = d.model ?? "";
        root.batteries = d.batteries ?? [];
        root.mode = d.mode ?? "";
    }

    function clear(): void {
        root.model = "";
        root.batteries = [];
        root.mode = "";
    }

    function follow(): void {
        proc.running = false;
        clear();
        if (address)
            starter.restart();
        else
            starter.stop();
    }

    onAddressChanged: follow()
    Component.onCompleted: follow()

    Process {
        id: proc

        stdinEnabled: true
        command: ["python3", `${Quickshell.shellDir}/scripts/airpods.py`, root.address]

        stdout: SplitParser {
            onRead: data => root.load(data)
        }

        onExited: code => {
            root.clear();
            if (code !== 3 && root.address)
                starter.restart();
        }
    }

    Timer {
        id: starter

        interval: 2000
        onTriggered: proc.running = root.address !== ""
    }
}
