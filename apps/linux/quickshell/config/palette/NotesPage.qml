pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import qs.services
import qs.style

Item {
    id: root

    readonly property string hint: {
        if (problem) return problem;
        if (!ready) return "Opening notes…";
        if (!editing) return removed ? "Note deleted  ·  Ctrl+Z Undo  ·  Type a new note" : "Type a new note  ·  ↑↓ Select  ·  Enter Open  ·  Ctrl+D Delete  ·  Esc Back";
        if (vim.mode === "insert") return "INSERT  ·  Esc Normal";
        if (vim.visual) return `${vim.mode === "vline" ? "VISUAL LINE" : "VISUAL"}${vim.pending ? "  " + vim.pending : ""}  ·  iw Word  ·  ip Paragraph  ·  y Copy  ·  d Delete  ·  Esc Normal`;
        return `NORMAL${vim.pending ? "  " + vim.pending : ""}  ·  i Insert  ·  v/V Select  ·  Ctrl+A All  ·  Backspace List  ·  Esc Home`;
    }
    readonly property alias field: editor
    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/dotfiles`
    readonly property string notePath: `${stateDir}/palette-notes.json`
    property var notes: []
    property int editIndex: -1
    property var removed: null
    readonly property bool editing: editIndex >= 0
    property bool ready: false
    property bool dirty: false
    property string problem: ""
    signal backRequested()

    function showList(index: int): void {
        editIndex = -1;
        editor.text = "";
        vim.reset("insert");
        notes = nonempty(notes);
        list.currentIndex = Math.min(index, notes.length - 1);
        if (list.currentIndex >= 0) list.positionViewAtIndex(list.currentIndex, ListView.Contain);
        if (visible) editor.forceActiveFocus();
    }

    function open(): void {
        // A failed write leaves the draft in notes, even while this page is hidden.
        if (!dirty) notes = [];
        removed = null;
        showList(notes.length ? 0 : -1);
        if (dirty && ready) return;
        ready = false;
        problem = "";
        prepare.running = true;
    }

    function openNote(index: int): void {
        if (index < 0 || index >= notes.length) return;
        removed = null;
        editIndex = index;
        editor.text = notes[index].text;
        editor.cursorPosition = 0;
        vim.reset("normal");
        editor.forceActiveFocus();
    }

    function maxId(rows: var): real {
        return rows.reduce((last, n) => Math.max(last, n.id), 0);
    }

    function nonempty(rows: var): var {
        return rows.filter(n => n.text.trim().length > 0);
    }

    function save(): void {
        dirty = true;
        // Keep an empty draft in the editor, never in the saved list.
        if (ready) file.setText(JSON.stringify(nonempty(notes)));
    }

    function importClip(id: string): void {
        const text = ClipboardHistory.readText(id);
        if (!text.trim()) {
            problem = "Clipboard entry is empty or no longer available";
            return;
        }
        notes = [{ id: maxId(notes) + 1, text }, ...notes];
        openNote(0);
        save();
    }

    function recordEdit(): void {
        const text = editor.text;
        if (!editing) {
            if (!text.length) return;
            removed = null;
            notes = [{ id: maxId(notes) + 1, text }, ...notes];
            editIndex = 0;
        } else {
            if (notes[editIndex].text === text) return;
            notes[editIndex].text = text;
        }
        save();
    }

    function leaveEditor(): void {
        if (dirty) save();
        showList(editIndex);
    }

    function deleteSelected(): void {
        const index = list.currentIndex;
        if (!ready || !notes[index]) return;
        removed = { index, note: notes[index] };
        notes = notes.filter((_, i) => i !== index);
        showList(index);
        save();
    }

    function undoDelete(): void {
        if (!removed) return;
        const index = removed.index;
        notes = [...notes.slice(0, index), removed.note, ...notes.slice(index)];
        removed = null;
        showList(index);
        save();
    }

    onVisibleChanged: if (visible) open()
    Component.onCompleted: if (visible) open()

    Process {
        id: prepare

        // Publish the initial store only after the complete legacy note is imported. Never modify the source.
        command: ["sh", "-c", `set -eu
            umask 077
            mkdir -p -- "$1"
            if test -e "$2"; then
                test -f "$2" && test ! -L "$2" && chmod go-rwx -- "$2"
                exit
            fi
            tmp=$(mktemp -- "$2.XXXXXX")
            trap 'rm -f -- "$tmp"' EXIT
            src=$3
            if test -e "$src" || test -L "$src"; then test -f "$src"; else src=/dev/null; fi
            jq -Rs 'if length == 0 then [] else [{id: 1, text: .}] end' < "$src" > "$tmp"
            ln -T -- "$tmp" "$2"`, "notes", root.stateDir, root.notePath, `${root.stateDir}/palette-notes.txt`]
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                root.problem = "Could not open notes  ·  Reopen to retry";
            } else if (file.path === root.notePath) {
                file.reload();
            } else {
                file.path = root.notePath;
            }
        }
    }

    FileView {
        id: file

        atomicWrites: true
        blockWrites: true
        printErrors: false
        onLoaded: {
            try {
                const rows = JSON.parse(text());
                const ids = new Set();
                if (!Array.isArray(rows)) throw new Error();
                for (const n of rows) {
                    if (typeof n?.text !== "string" || !Number.isSafeInteger(n.id) || n.id <= 0 || ids.has(n.id)) throw new Error();
                    ids.add(n.id);
                }
                root.ready = true;
                if (root.dirty) {
                    // Typing needn't wait for I/O: prepend drafts captured during loading.
                    let id = root.maxId(rows);
                    root.notes = [...root.notes.map(n => ({ id: ++id, text: n.text })), ...rows];
                    root.save();
                } else {
                    root.notes = root.nonempty(rows);
                    if (root.notes.length !== rows.length) root.save();
                }
                if (!root.editing) root.showList(root.notes.length ? 0 : -1);
            } catch (_) {
                root.problem = "Could not read notes  ·  Reopen to retry";
            }
        }
        onLoadFailed: root.problem = "Could not read notes  ·  Reopen to retry"
        onSaved: {
            root.dirty = false;
            root.problem = "";
        }
        onSaveFailed: root.problem = "Not saved  ·  Copy your text or edit to retry"
    }

    NoteMotions {
        id: vim
        editor: root.field
        onEdited: root.recordEdit()
    }

    // Keep native text input focused in the list: paste, dead keys and IME commits
    // become the start of the new note without reconstructing text from key codes.
    Controls.ScrollView {
        anchors.fill: parent
        anchors.margins: 10
        clip: true
        opacity: root.editing || editor.inputMethodComposing ? 1 : 0
        Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff

        Controls.TextArea {
            id: editor

            readOnly: !root.ready && root.problem !== ""
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            inputMethodHints: Qt.ImhMultiLine | Qt.ImhSensitiveData
            color: Theme.fgBright
            font.family: Theme.fontMono
            font.pixelSize: 14
            selectionColor: Theme.alpha(Theme.accent, 0.35)
            selectedTextColor: Theme.fgBright
            // Qt places the Insert caret. In Visual the active character can be on a
            // different line from Qt's selection endpoint, so draw the block there.
            cursorDelegate: Rectangle {
                objectName: "noteInsertCaret"
                width: 2
                color: Theme.accent
                opacity: root.editing && vim.mode === "insert" ? 1 : 0
            }
            FontMetrics { id: metrics; font: editor.font }
            Rectangle {
                objectName: "noteBlockCursor"
                visible: root.editing && vim.mode !== "insert" && editor.activeFocus
                readonly property rect cell: {
                    if (!visible) return Qt.rect(0, 0, 0, 0);
                    // A delete shortens the document before the Visual head moves.
                    const at = Math.min(editor.length, vim.visual ? vim.head : Math.min(editor.cursorPosition, vim.last(editor.cursorPosition)));
                    const after = Math.min(editor.length, vim.next(at));
                    const a = at === editor.cursorPosition ? editor.cursorRectangle : editor.positionToRectangle(at);
                    const b = editor.positionToRectangle(after);
                    const inline = a.y === b.y && a.x !== b.x;
                    return Qt.rect(inline ? Math.min(a.x, b.x) : a.x, a.y,
                        inline ? Math.abs(b.x - a.x) : Math.max(1, metrics.advanceWidth(editor.text.slice(at, after) || " ")), a.height);
                }
                x: cell.x; y: cell.y; width: cell.width; height: cell.height
                color: Theme.alpha(Theme.accent, 0.45)
                border.color: Theme.accent
                z: 1
            }
            background: Rectangle { color: Theme.alpha(Theme.fg, 0.04) }
            Keys.onEscapePressed: {
                if (root.editing && vim.mode !== "normal") {
                    vim.leaveMode();
                    return;
                }
                if (root.editing) root.leaveEditor();
                root.backRequested();
            }
            Keys.onPressed: event => {
                if (root.editing) {
                    if (vim.mode === "normal" && event.key === Qt.Key_Backspace && event.modifiers === Qt.NoModifier) {
                        root.leaveEditor();
                        event.accepted = true;
                    } else {
                        event.accepted = vim.handle(event);
                    }
                    return;
                }
                if (event.matches(StandardKey.Paste)) return;
                const ctrl = event.modifiers === Qt.ControlModifier;
                let by = 0;
                if (ctrl && event.key === Qt.Key_D) { if (!event.isAutoRepeat) root.deleteSelected(); }
                else if (ctrl && event.key === Qt.Key_Z) root.undoDelete();
                else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) by = 1;
                else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) by = -1;
                else if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) root.openNote(list.currentIndex);
                else if (event.key !== Qt.Key_Tab && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return;
                if (by && list.count) {
                    list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + by));
                    list.positionViewAtIndex(list.currentIndex, ListView.Contain);
                }
                event.accepted = true;
            }
            onTextEdited: root.recordEdit()
        }
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.margins: 10
        visible: (root.ready || root.dirty) && !root.editing && !editor.inputMethodComposing
        model: visible ? root.notes : null
        clip: true
        keyNavigationEnabled: false
        Controls.ScrollBar.vertical: Controls.ScrollBar { }

        delegate: Rectangle {
            id: row

            required property int index
            required property var modelData
            width: list.width
            height: 40
            color: ListView.isCurrentItem ? Theme.alpha(Theme.accent, 0.18) : "transparent"
            Text {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                text: row.modelData.text.split("\n", 1)[0].trim() || "Untitled note"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                font.family: Theme.fontMono
                color: Theme.fgBright
            }
            TapHandler { onTapped: root.openNote(row.index) }
        }

        Text {
            anchors.centerIn: parent
            visible: !list.count
            text: "No notes yet. Type or paste to start your first note."
            font.family: Theme.fontMono
            color: Theme.muted
        }
    }
}
