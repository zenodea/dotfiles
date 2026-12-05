pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import qs.style

Item {
    id: root

    readonly property string hint: problem || (!ready ? "Opening notes…" : editing ? "Esc Return to notes" : "Type a new note  ·  ↑↓ Select  ·  Enter Open  ·  Esc Back")
    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/dotfiles`
    readonly property string notePath: `${stateDir}/palette-notes.json`
    property var notes: []
    property int editIndex: -1
    readonly property bool editing: editIndex >= 0
    property bool ready: false
    property bool dirty: false
    property string problem: ""
    signal backRequested()

    function showList(index: int): void {
        editIndex = -1;
        editor.text = "";
        list.currentIndex = index;
        if (index >= 0) list.positionViewAtIndex(index, ListView.Contain);
        if (visible) editor.forceActiveFocus();
    }

    function open(): void {
        // A failed write leaves the draft in notes, even while this page is hidden.
        if (!dirty) notes = [];
        showList(notes.length ? 0 : -1);
        if (dirty && ready) return;
        ready = false;
        problem = "";
        prepare.running = true;
    }

    function openNote(index: int): void {
        if (index < 0 || index >= notes.length) return;
        editIndex = index;
        editor.text = notes[index].text;
        editor.cursorPosition = editor.length;
        editor.forceActiveFocus();
    }

    function maxId(rows: var): real {
        return rows.reduce((last, n) => Math.max(last, n.id), 0);
    }

    function save(): void {
        dirty = true;
        if (ready) file.setText(JSON.stringify(notes));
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
                    root.notes = rows;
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
            background: Rectangle { color: Theme.alpha(Theme.fg, 0.04) }
            Keys.onEscapePressed: {
                if (root.editing) {
                    if (root.dirty) root.save();
                    root.showList(root.editIndex);
                } else {
                    root.backRequested();
                }
            }
            Keys.onPressed: event => {
                if (root.editing || event.matches(StandardKey.Paste)) return;
                const ctrl = event.modifiers === Qt.ControlModifier;
                let by = 0;
                if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) by = 1;
                else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) by = -1;
                else if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) root.openNote(list.currentIndex);
                else if (event.key !== Qt.Key_Tab && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return;
                if (by && list.count) {
                    list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + by));
                    list.positionViewAtIndex(list.currentIndex, ListView.Contain);
                }
                event.accepted = true;
            }
            onTextEdited: {
                if (!root.editing) {
                    if (!text.length) return;
                    root.notes = [{ id: root.maxId(root.notes) + 1, text }, ...root.notes];
                    root.editIndex = 0;
                } else {
                    root.notes[root.editIndex].text = text;
                }
                root.save();
            }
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
