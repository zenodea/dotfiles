import QtQuick
import QtTest
import Quickshell
import qs.controls
import qs.widgets

ShellRoot {
    id: root
    property int stage: 0
    readonly property var target: ({name: "Test headphones", address: "00:11:22:33:44:55", dbusPath: "/org/bluez/hci0/dev_00_11_22_33_44_55"})

    QtObject {
        id: adapter
        property bool discovering: false
        readonly property bool enabled: true
        readonly property var devices: ({values: [root.target, {name: "Old device", paired: true}]})
    }

    TestEvent { id: keys }
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 500
        implicitHeight: 320
        Loader {
            id: body
            anchors.fill: parent
            sourceComponent: Component { BluetoothPairing { adapter: body.rootAdapter } }
            readonly property var rootAdapter: adapter
        }
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            const page = body.item;
            if (root.stage === 6 && !page) {
                console.log("PASS: inline Bluetooth discovery, confirmation, passkey and result");
                Qt.quit();
                return;
            }
            if (!page) return;
            const heading = page.children.find(c => c instanceof Label && c.font.bold);
            const glide = heading?.children.find(c => c instanceof DividerGlide);
            if (!glide || glide.visible !== ["scanning", "pairing"].includes(page.phase)) throw new Error("Wrong divider state in " + page.phase);
            if (root.stage === 0) {
                if (page.phase !== "scanning" || !adapter.discovering || page.nearby.length !== 1) throw new Error("Expected scanning and one unpaired device");
                page.pair(root.target);
                if (page.phase !== "pairing" || adapter.discovering) throw new Error("Expected pairing progress and release of scan");
            } else if (root.stage === 1) {
                if (page.phase !== "confirm") return;
                const confirm = page.children.find(c => c.visible && c.label === "Confirm pairing request");
                if (!confirm) throw new Error("No explicit confirmation control");
                confirm.activate();
            } else if (root.stage === 2) {
                if (page.phase !== "passkey") return;
                const field = window.contentItem.Window.window.activeFocusItem;
                if (field.echoMode !== TextInput.Password) throw new Error("Passkey entry did not take focus in a masked field");
                for (const key of [Qt.Key_0, Qt.Key_0, Qt.Key_1, Qt.Key_2, Qt.Key_3, Qt.Key_4]) keys.keyClick(key, Qt.NoModifier, 0);
                keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
                if (field.text !== "") throw new Error("Secret remains in the editor");
            } else if (root.stage === 3) {
                if (page.phase !== "success") return;
                body.active = false;
                body.active = true;
                if (!adapter.discovering) throw new Error("Expected new scan");
                body.active = false;
                // Loader destruction is deferred until the end of this event.
                Qt.callLater(() => {
                    if (adapter.discovering) throw new Error("Owned scan outlived page");
                    adapter.discovering = true;
                    body.active = true;
                });
            } else if (root.stage === 4) {
                page.stopScan();
                if (!adapter.discovering) throw new Error("Page stopped another client's discovery");
                page.pair(root.target);
            } else if (root.stage === 5) {
                if (page.phase !== "confirm") return;
                body.active = false; // dismiss a live prompt without answering it
            }
            root.stage++;
        }
    }
}
