pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import qs.style

Item {
    id: root

    readonly property string hint: problem || (ready ? "Saved locally  ·  Esc Back" : "Opening notes…")
    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/dotfiles`
    readonly property string notePath: `${stateDir}/palette-notes.txt`
    property bool ready: false
    property bool dirty: false
    property string problem: ""
    signal backRequested()

    function open(): void {
        editor.forceActiveFocus();
        // Never replace a draft after a failed write, even if the page was hidden.
        if (dirty) return;
        ready = false;
        problem = "";
        prepare.running = true;
    }

    onVisibleChanged: if (visible) open()
    Component.onCompleted: if (visible) open()

    Process {
        id: prepare

        // Create a private file on first use; append mode cannot truncate an existing note.
        command: ["sh", "-c", 'umask 077; mkdir -p -- "$1" && { test -e "$2" || : >> "$2"; }', "notes", root.stateDir, root.notePath]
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
            editor.text = text();
            editor.cursorPosition = editor.length;
            root.ready = true;
        }
        onLoadFailed: root.problem = "Could not read notes  ·  Reopen to retry"
        onSaved: {
            root.dirty = false;
            root.problem = "";
        }
        onSaveFailed: root.problem = "Not saved  ·  Copy your text or edit to retry"
    }

    Controls.ScrollView {
        anchors.fill: parent
        anchors.margins: 10
        clip: true
        Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff

        Controls.TextArea {
            id: editor

            readOnly: !root.ready
            placeholderText: root.ready ? "Write a note…" : ""
            placeholderTextColor: Theme.muted
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            color: Theme.fgBright
            font.family: Theme.fontMono
            font.pixelSize: 14
            selectionColor: Theme.alpha(Theme.accent, 0.35)
            selectedTextColor: Theme.fgBright
            background: Rectangle { color: Theme.alpha(Theme.fg, 0.04) }
            Keys.onEscapePressed: root.backRequested()
            onTextEdited: {
                root.dirty = true;
                file.setText(text);
            }
        }
    }
}
