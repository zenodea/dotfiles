import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.palette

ShellRoot {
    id: root

    // This test temporarily replaces its own note with a directory to induce I/O errors.
    readonly property bool isolated: Quickshell.env("XDG_STATE_HOME") === `${Quickshell.shellDir}/notes-state`
    property int step: 0
    property bool back: false
    property bool failed: false

    function check(ok: bool, message: string): void {
        if (!ok) {
            failed = true;
            console.log(`FAIL: ${message}`);
            Qt.quit();
        }
    }

    TestEvent { id: keys }
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 718
        implicitHeight: 320
        Loader {
            id: loader
            anchors.fill: parent
            active: root.isolated
            sourceComponent: NotesPage { onBackRequested: root.back = true }
        }
    }

    Process {
        id: fixture
        onExited: (code, status) => root.check(code === 0 && status === 0, "could not prepare test fixture")
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            root.check(root.isolated, "run only with XDG_STATE_HOME=$fixture/notes-state");
            if (root.failed || fixture.running) return;
            const page = loader.item;
            const editor = window.contentItem.Window.window.activeFocusItem;
            switch (root.step) {
            case 0:
                if (!page.ready) return;
                root.check(editor?.text === "", "fresh scratchpad takes focus");
                keys.keyClick(Qt.Key_X, Qt.NoModifier, 0);
                keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
                keys.keyClick(Qt.Key_Y, Qt.NoModifier, 0);
                keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                root.check(root.back && !page.dirty, "Escape requests back with the edit already saved");
                loader.active = false;
                loader.active = true;
                break;
            case 1:
                if (!page.ready) return;
                root.check(editor?.text === "x\ny", "multiline note survives immediate close/reopen");
                fixture.exec(["sh", "-c", 'test "$(stat -c %a "$1")" = 600 && mv -- "$1" "$1.bak" && mkdir -- "$1"', "test", page.notePath]);
                break;
            case 2:
                keys.keyClick(Qt.Key_Z, Qt.NoModifier, 0);
                root.check(page.dirty && page.problem && editor.text === "x\nyz", "failed save marks the draft unsaved");
                loader.visible = false;
                loader.visible = true;
                root.check(editor.text === "x\nyz", "hiding a failed draft does not discard it");
                loader.active = false;
                loader.active = true;
                break;
            case 3:
                if (!page.problem) return;
                root.check(!page.ready && editor.readOnly, "unreadable target is never treated as an empty editable note");
                keys.keyClick(Qt.Key_W, Qt.NoModifier, 0);
                fixture.exec(["sh", "-c", 'rmdir -- "$1" && mv -- "$1.bak" "$1"', "test", page.notePath]);
                break;
            case 4:
                loader.visible = false;
                loader.visible = true;
                break;
            case 5:
                if (!page.ready) return;
                root.check(editor?.text === "x\ny", "retry loads the original note");
                if (!root.failed) console.log("PASS: local notes, focus, immediate reopen and I/O errors");
                Qt.quit();
                break;
            }
            root.step++;
        }
    }
}
