import QtQuick
import QtTest
import Quickshell
import qs.palette

ShellRoot {
    id: root
    property int activations: 0
    property int triggers: 0
    property int alternates: 0
    property int dismissals: 0
    property int openers: 0
    readonly property var player: ({ title: "Music", id: "org.test.player", hasMenu: true, menu: topMenu, activate() { ++root.activations; } })
    readonly property var chat: ({ title: "Chat", id: "chat", onlyMenu: true, hasMenu: true, menu: topMenu })

    QtObject {
        id: topMenu
        property var entries: [separator, settings]
    }
    QtObject { id: separator; property bool isSeparator: true }
    QtObject {
        id: settings
        property string text: "Preferences"
        property bool enabled: true
        property bool hasChildren: true
        property var entries: [sound]
    }
    QtObject {
        id: sound
        property string text: "<Sound>"
        property bool enabled: true
        property bool hasChildren: true
        property var entries: [mute]
    }
    QtObject {
        id: mute
        property string text: "Mute"
        property bool enabled: false
        signal triggered()
        onTriggered: ++root.triggers
    }

    function check(ok, message) { if (!ok) throw new Error(message); }
    function finish(error) {
        if (error) console.error("FAIL:", error.message);
        else console.log("PASS: tray search, nested menus and explicit activation");
        Qt.exit(error ? 1 : 0);
    }
    TestEvent { id: mouse }
    FloatingWindow {
        visible: true
        implicitWidth: 720
        implicitHeight: 320
        SystemTrayPage {
            id: page
            anchors.fill: parent
            items: []
            openerComponent: Component {
                QtObject {
                    required property var menu
                    readonly property var children: ({ values: menu.entries })
                    Component.onCompleted: ++root.openers
                    Component.onDestruction: --root.openers
                }
            }
            onDismissed: ++root.dismissals
            onClearSearch: query = ""
        }
        Timer {
            interval: 30; running: true
            onTriggered: {
                try {
                    root.check(!page.step(1) && !page.accept() && !page.back(), "Empty tray is inert");
                    page.items = [root.player, root.chat, { id: "gone", onlyMenu: true, hasMenu: false }];
                    page.query = "gone";
                    root.check(page.rows.length === 1 && !page.accept(), "Menu-only app without a menu cannot be activated");
                    page.query = "MUS";
                    root.check(page.rows.length === 1 && page.rows[0].label === "Music", "Filter app title");
                    page.query = "TEST.PLAYER";
                    root.check(page.rows.length === 1 && page.accept() && !page.query && root.openers === 1, "Filter by id, Enter to browse");
                    root.check(page.rows.length === 2 && page.rows[0].label === "Activate Music", "Include an explicit primary action, omit separators");
                    page.query = "ferenc";
                    root.check(page.rows.length === 1 && page.accept() && !page.query, "Filter menu labels and enter submenu");
                    root.check(page.rows[0].label === "<Sound>" && page.accept() && root.openers === 3, "Keep both ancestor openers alive");
                    root.check(!page.accept() && !root.activations && !root.triggers && !root.dismissals, "Browsing and disabled actions never activate");
                    mute.enabled = true;
                    root.check(page.accept() && root.triggers === 1 && root.dismissals === 1, "Enter triggers a live enabled leaf once");
                    settings.enabled = false;
                    root.check(!page.rows.length && !page.accept(), "Refuse activation under disabled ancestor");
                    settings.enabled = true;
                    topMenu.entries = [];
                    root.check(!page.rows.length && !page.accept(), "Refuse activation under removed ancestor");
                    topMenu.entries = [separator, settings];
                    root.check(page.back() && page.rows[page.row].source === sound && page.back() && page.rows[page.row].source === settings, "Back restores submenu selections");
                    page.items = [root.chat];
                    root.check(!page.rows.length && !page.accept() && page.back(), "Removed app cannot be activated");
                    root.check(page.accept() && page.rows.length === 1 && page.rows[0].source === settings, "No primary action for menu-only app");
                    page.back();
                    page.items = [root.chat, root.player];
                    click.start();
                } catch (e) { root.finish(e); }
            }
        }
        Timer {
            id: click
            interval: 60
            onTriggered: {
                try {
                    root.check(!root.openers, "Back releases every opener");
                    mouse.mouseClick(page, 80, 52, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(page.app === root.player && root.activations === 0, "Click browses the exact app, not the keyboard selection");
                    page.step(1);
                    activate.start();
                } catch (e) { root.finish(e); }
            }
        }
        Timer {
            id: activate
            interval: 60
            onTriggered: {
                try {
                    mouse.mouseClick(page, 80, 42, Qt.LeftButton, Qt.NoModifier, 0);
                    root.check(root.activations === 1 && root.triggers === 1 && root.dismissals === 2, "Click invokes only the chosen primary action");
                    page.back();
                    root.check(!page.alternate() && !root.alternates, "An app with a menu uses its menu, never alternate activation");
                    page.items = [{ id: "a", hasMenu: false, activate() { ++root.activations; }, secondaryActivate() { ++root.alternates; } }];
                    root.check(page.accept() && root.activations === 2 && root.dismissals === 3 && !page.back(), "Menu-less primary action and back to Home");
                    root.check(page.alternate() && root.alternates === 1 && root.activations === 2 && root.dismissals === 4, "Explicit alternate action activates only the secondary action");
                    root.finish();
                } catch (e) { root.finish(e); }
            }
        }
    }
}
