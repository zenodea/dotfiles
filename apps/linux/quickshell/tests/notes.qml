import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.palette
import qs.style

ShellRoot {
    id: root

    // This test replaces its own store with a directory to induce a write failure.
    readonly property bool isolated: Quickshell.env("XDG_STATE_HOME") === `${Quickshell.shellDir}/notes-state`
    property int step: -1
    property bool back: false
    property bool failed: false
    property int firstId: -1

    function check(ok: bool, message: string): void {
        if (!ok) {
            failed = true;
            console.log(`FAIL: ${message}`);
            Qt.quit();
        }
    }
    function key(k, mods = Qt.NoModifier) { keys.keyClick(k, mods, 0); }
    function reload(): void { loader.active = false; loader.active = true; }

    TestEvent { id: keys }
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 718
        implicitHeight: 320
        TextEdit { id: clipboard; visible: false; text: "東京 café\nsecond line" }
        Loader {
            id: loader
            anchors.fill: parent
            active: root.isolated
            sourceComponent: NotesPage { onBackRequested: root.back = true }
        }
    }

    Process {
        id: fixture
        onExited: (code, status) => root.check(code === 0 && status === 0, "fixture or on-disk check failed")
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
            const block = page?.field?.children.find(c => c.objectName === "noteBlockCursor");
            const caret = page?.field?.children.find(c => c.objectName === "noteInsertCaret");
            switch (root.step) {
            case -1:
                if (!page.ready) return;
                root.check(!page.editing && !page.notes.length, "fresh Notes opens on the empty list");
                root.key(Qt.Key_J, Qt.ControlModifier);
                root.key(Qt.Key_A, Qt.AltModifier);
                root.key(Qt.Key_Return);
                root.check(!page.editing, "shortcuts and empty-list Return do not create a note");
                for (const keys of [[Qt.Key_Space], [Qt.Key_X, Qt.Key_Backspace]]) {
                    for (const k of keys) root.key(k);
                    root.key(Qt.Key_Escape); // Insert → Normal
                    root.key(Qt.Key_Backspace); // Normal → list
                    root.check(!page.editing && !page.notes.length && !root.back, "abandoned empty drafts do not create list entries");
                }
                page.open();
                root.check(!page.ready, "store is loading");
                root.key(Qt.Key_X);
                root.key(Qt.Key_Return);
                root.key(Qt.Key_Y);
                root.check(page.editing && editor.text === "x\ny", "first keystroke during loading starts a multiline note");
                break;
            case 0:
                if (!page.ready) return;
                root.check(editor.text === "x\ny", "loading the store did not replace the draft");
                root.check(!block?.visible && caret?.width === 2 && caret.opacity === 1 && caret.color.toString() === Theme.accent.toString(), "Insert shows a thin theme-accent caret instead of a block");
                root.firstId = page.notes[0].id;
                root.key(Qt.Key_Escape);
                root.check(page.editing && page.hint.includes("NORMAL"), "Escape from quick capture enters Normal mode");
                root.key(Qt.Key_Backspace);
                root.check(!root.back && !page.editing && !page.dirty, "Backspace from Normal returns to the list");
                clipboard.selectAll();
                clipboard.copy();
                root.key(Qt.Key_V, Qt.ControlModifier);
                root.check(page.editing && editor.text === clipboard.text, "pasting Unicode starts a second note with the complete paste");
                root.key(Qt.Key_Escape);
                root.key(Qt.Key_Backspace);
                root.key(Qt.Key_J, Qt.ControlModifier);
                root.key(Qt.Key_Return);
                root.check(editor.text === "x\ny", "Ctrl+J selects the first-created note below the new one");
                root.key(Qt.Key_Backspace);
                root.key(Qt.Key_K, Qt.ControlModifier);
                root.key(Qt.Key_Enter);
                root.check(editor.text === clipboard.text, "Ctrl+K selects the previous note");
                root.key(Qt.Key_Escape);
                root.check(root.back && !page.dirty, "Escape in Normal exits Notes directly");
                root.reload();
                break;
            case 1:
                if (!page.ready) return;
                root.check(!page.editing && page.notes.length === 2, "immediate reopen begins with both notes on the list");
                root.key(Qt.Key_D, Qt.ControlModifier);
                root.check(!page.editing && page.notes.length === 1 && page.notes[0].id === root.firstId, "Ctrl+D deletes only the selected note");
                root.key(Qt.Key_Z, Qt.ControlModifier);
                root.check(page.notes.length === 2 && page.notes[0].text === clipboard.text, "list undo restores the whole note at its original position");
                keys.mouseClick(page, 40, 30, Qt.LeftButton, Qt.NoModifier, 0);
                root.check(page.editing && editor.text === clipboard.text, "clicking the first note opens it");
                root.check(block?.visible && block.width > 1 && block.height > 1 && caret?.opacity === 0, "Normal displays a character-sized block instead of a beam");
                keys.keyClickChar("V", Qt.NoModifier, 0); root.key(Qt.Key_J);
                const head = editor.positionToRectangle(editor.text.indexOf("\n") + 1);
                root.check(page.hint.includes("VISUAL LINE") && block?.visible && block.x === head.x && block.y === head.y, "Visual Line block tracks the moving head, not the end of the highlighted line");
                root.key(Qt.Key_Escape);
                root.key(Qt.Key_A, Qt.ControlModifier); root.key(Qt.Key_D);
                root.check(editor.text === "" && block.x === editor.cursorRectangle.x, "Visual delete keeps the block within the now-empty document");
                root.key(Qt.Key_U); root.key(Qt.Key_G); root.key(Qt.Key_G);
                root.key(Qt.Key_D); root.key(Qt.Key_D);
                root.check(page.notes[0].text === "second line" && !page.dirty, "Vim dd saves through the same path as typing");
                root.key(Qt.Key_U);
                root.check(page.notes[0].text === clipboard.text && !page.dirty, "Vim undo also saves");
                root.key(Qt.Key_Backspace);
                root.key(Qt.Key_Down);
                root.key(Qt.Key_Up);
                root.key(Qt.Key_Down);
                root.key(Qt.Key_Return);
                root.check(page.notes[page.editIndex].id === root.firstId && editor.text === "x\ny", "selection and stable ID survive reopen");
                fixture.exec(["sh", "-ec", 'test "$(stat -c %a "$1")" = 600; mv -- "$1" "$1.bak"; mkdir -- "$1"', "test", page.notePath]);
                break;
            case 2:
                keys.keyClickChar("G", Qt.NoModifier, 0);
                keys.keyClickChar("A", Qt.NoModifier, 0); // append at end of last line
                root.key(Qt.Key_Z);
                root.check(page.dirty && page.problem && editor.text === "x\nyz", "failed save marks the draft unsaved");
                loader.visible = false;
                loader.visible = true;
                root.key(Qt.Key_Down);
                root.key(Qt.Key_Return);
                root.check(page.editing && editor.text === "x\nyz", "hidden failed draft can be reopened from the list");
                root.reload();
                break;
            case 3:
                if (!page.problem) return;
                root.check(!page.ready && editor.readOnly, "unreadable store is never treated as empty");
                root.key(Qt.Key_W);
                fixture.exec(["sh", "-ec", 'rmdir -- "$1"; mv -- "$1.bak" "$1"', "test", page.notePath]);
                break;
            case 4:
                root.reload();
                break;
            case 5:
                if (!page.ready) return;
                root.check(page.notes.length === 2 && page.notes[1].text === "x\ny", "failed write leaves the original store intact");
                root.key(Qt.Key_D, Qt.ControlModifier);
                fixture.exec(["sh", "-ec", 'jq -e "length == 1" "$1" > /dev/null; mv -- "$1" "$1.bak"; printf "legacy\\ntext\\n" > "$2/palette-notes.txt"', "test", page.notePath, page.stateDir]);
                break;
            case 6:
                root.reload();
                break;
            case 7:
                if (!page.ready) return;
                root.check(page.notes.length === 1 && page.notes[0].text === "legacy\ntext\n", "legacy note is imported exactly");
                root.key(Qt.Key_Return);
                keys.keyClickChar("G", Qt.NoModifier, 0);
                keys.keyClickChar("A", Qt.NoModifier, 0);
                root.key(Qt.Key_Z);
                root.key(Qt.Key_Escape);
                root.reload();
                break;
            case 8:
                if (!page.ready) return;
                root.check(page.notes.length === 1 && page.notes[0].text === "legacy\ntext\nz", "legacy note is not imported twice");
                fixture.exec(["sh", "-ec", 'printf "legacy\\ntext\\n" | cmp - "$2/palette-notes.txt"; printf "{broken" > "$1"', "test", page.notePath, page.stateDir]);
                break;
            case 9:
                root.reload();
                break;
            case 10:
                if (!page.problem) return;
                root.check(!page.ready && editor.readOnly, "malformed JSON cannot be overwritten by typing");
                root.key(Qt.Key_A);
                fixture.exec(["sh", "-ec", 'printf "{broken" | cmp - "$1"', "test", page.notePath]);
                break;
            case 11:
                if (!root.failed) console.log("PASS: local notes, focus, immediate reopen and I/O errors");
                Qt.quit();
                break;
            }
            root.step++;
        }
    }
}
