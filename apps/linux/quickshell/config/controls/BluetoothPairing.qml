pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC
import qs.services
import qs.style
import qs.widgets

Column {
    id: root

    required property var adapter
    property var matches: label => true
    signal backRequested
    signal requestSearchFocus
    signal editorOpened(Item field)

    property string phase: "idle"
    property string note: ""
    property string deviceName: ""
    property var scanOwner: null
    property bool ownsPair: false
    readonly property bool browsing: phase === "scanning" || phase === "idle"
    readonly property bool enteringCode: phase === "pin" || phase === "passkey"
    readonly property var nearby: (adapter?.devices.values ?? []).filter(d => d && !d.paired && !d.blocked && matches(`${d.name} ${d.address}`))

    function scan(): void {
        if (!adapter?.enabled || ownsPair) return;
        phase = "scanning";
        deviceName = "";
        note = "Put the device in pairing mode, then select it below.";
        if (!adapter.discovering) {
            scanOwner = adapter;
            adapter.discovering = true;
        }
        deadline.restart();
    }

    function stopScan(): void {
        deadline.stop();
        if (scanOwner) scanOwner.discovering = false;
        scanOwner = null;
    }

    function pair(device: var): void {
        if (!browsing || BluetoothPairSession.running || !device || device.paired || device.blocked) return;
        stopScan();
        deviceName = device.name || device.address;
        phase = "pairing";
        note = "Waiting for the device…";
        ownsPair = true;
        BluetoothPairSession.start(device.dbusPath);
    }

    function answer(value: string): void {
        if (!ownsPair || !(enteringCode || phase === "confirm")) return;
        BluetoothPairSession.send({ answer: value });
        code.text = "";
        phase = "pairing";
        note = "Waiting for the device…";
        requestSearchFocus();
    }

    function receive(kind: string, text: string): void {
        if (!["confirm", "pin", "passkey", "display", "success", "error"].includes(kind)) return;
        code.text = "";
        note = text;
        phase = kind;
        if (enteringCode) {
            code.forceActiveFocus();
            editorOpened(code);
        } else {
            requestSearchFocus();
        }
    }

    spacing: 6
    Component.onCompleted: scan()
    Component.onDestruction: {
        stopScan();
        if (ownsPair) BluetoothPairSession.send({ cancel: true });
    }

    Timer {
        id: deadline
        interval: 30000
        onTriggered: {
            root.stopScan();
            root.phase = "idle";
            root.note = "Scan finished. Select a device or scan again.";
        }
    }

    Connections {
        target: BluetoothPairSession
        enabled: root.ownsPair
        function onMessage(kind: string, text: string): void { root.receive(kind, text); }
        function onStopped(): void {
            root.ownsPair = false;
            if (root.phase === "success" || root.phase === "error") return;
            root.phase = "error";
            root.note = "Pairing stopped. Put the device in pairing mode and try again.";
            root.requestSearchFocus();
        }
    }

    Row {
        width: parent.width
        spacing: 10

        QQC.BusyIndicator {
            id: spinner
            width: 24
            height: 24
            visible: running
            running: ["scanning", "pairing", "display"].includes(root.phase)
            palette.highlight: Theme.accent
        }

        Label {
            width: parent.width - (spinner.visible ? spinner.width + parent.spacing : 0)
            height: 24
            verticalAlignment: Text.AlignVCenter
            font.bold: true
            font.pixelSize: Metrics.fontSize
            textFormat: Text.PlainText
            text: root.browsing ? (root.phase === "scanning" ? "Searching for nearby devices…" : "Nearby devices") : `${root.phase === "success" ? "Paired" : root.phase === "error" ? "Could not pair" : "Pairing"}: ${root.deviceName}`
            elide: Text.ElideRight
        }
    }

    Label {
        width: parent.width
        text: root.note
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: root.phase === "error" ? Theme.red : Theme.muted
    }

    Repeater {
        model: root.browsing ? root.nearby : []
        PickRow {
            required property var modelData
            width: root.width
            icon: "󰂰"
            enabled: !BluetoothPairSession.running
            label: modelData?.name || modelData?.address || ""
            detail: modelData?.address ?? ""
            onClicked: root.pair(modelData)
        }
    }

    Rectangle {
        width: parent.width
        height: 34
        visible: root.enteringCode
        color: Theme.alpha(Theme.fg, 0.06)
        border.width: Metrics.borderWidth
        border.color: Theme.accent

        TextInput {
            id: code
            anchors.fill: parent
            anchors.margins: Metrics.gap
            verticalAlignment: TextInput.AlignVCenter
            font.family: Theme.fontMono
            color: Theme.fgBright
            echoMode: TextInput.Password
            maximumLength: root.phase === "passkey" ? 6 : 16
            readonly property bool valid: root.phase === "passkey" ? /^\d{1,6}$/.test(text) : text.length > 0
            onAccepted: if (valid) root.answer(text)
            Keys.onEscapePressed: root.backRequested()
        }
    }

    PickRow {
        width: parent.width
        label: root.phase === "success" || root.phase === "error" || root.browsing ? "Back to Bluetooth" : "Cancel pairing"
        icon: "󰌍"
        onClicked: root.backRequested()
    }

    PickRow {
        width: parent.width
        visible: root.phase === "confirm" || root.enteringCode
        enabled: !root.enteringCode || code.valid
        label: root.enteringCode ? "Submit code" : "Confirm pairing request"
        icon: "󰄬"
        onClicked: root.answer(root.enteringCode ? code.text : "yes")
    }

    PickRow {
        width: parent.width
        visible: root.phase === "idle" || root.phase === "error"
        label: "Scan again"
        icon: "󰑐"
        onClicked: root.scan()
    }
}
