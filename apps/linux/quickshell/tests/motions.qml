import QtQuick
import QtQuick.Controls as Controls
import QtTest
import Quickshell
import qs.palette

ShellRoot {
    TestEvent { id: keys }
    FloatingWindow {
        visible: true
        Controls.TextArea {
            id: field
            textFormat: TextEdit.PlainText
            focus: true
            Keys.onEscapePressed: event => event.accepted = vim.leaveMode()
            Keys.onPressed: event => event.accepted = vim.handle(event)
        }
        NoteMotions {
            id: vim
            editor: field
            property int calls: 0
            onEdited: calls++
        }
        TextEdit { id: clipboard; visible: false }
        Timer {
            interval: 50
            running: true
            function check(ok, message) { if (!ok) throw new Error(message); }
            function type(k) {
                if (typeof k === "string") keys.keyClickChar(k, Qt.NoModifier, 0);
                else keys.keyClick(k, Qt.NoModifier, 0);
            }
            onTriggered: {
                try {
                    field.forceActiveFocus();
                    field.text = "a😀b two\n猫\nlast";
                    field.cursorPosition = 0;
                    vim.reset("normal");
                    type(Qt.Key_L); type(Qt.Key_X);
                    check(field.text === "ab two\n猫\nlast" && vim.calls === 1, "x removes one code point and signals the edit");
                    type(Qt.Key_U);
                    check(field.text.startsWith("a😀b") && vim.calls === 2, "u restores the emoji");
                    type(Qt.Key_0); type(Qt.Key_Y); type(Qt.Key_W);
                    clipboard.paste();
                    check(clipboard.text === "a😀b ", "yw copies to clipboard");
                    type(Qt.Key_D); type(Qt.Key_W);
                    check(field.text.startsWith("two"), "dw");
                    type("P");
                    check(field.text.startsWith("a😀b two"), "P puts deleted word before cursor");
                    type(Qt.Key_Down); type(Qt.Key_D); type(Qt.Key_D);
                    check(field.text === "a😀b two\nlast", "dd removes the middle line");
                    clipboard.clear(); clipboard.paste();
                    check(clipboard.text === "a😀b ", "delete leaves clipboard untouched");
                    type("P");
                    check(field.text === "a😀b two\n猫\nlast", "linewise P");
                    type("G"); type(Qt.Key_Y); type(Qt.Key_Y); type(Qt.Key_P);
                    check(field.text.endsWith("last\nlast"), "G yy p duplicates the final line");
                    type(Qt.Key_D); type(Qt.Key_D);
                    check(field.text === "a😀b two\n猫\nlast", "dd on the last line removes preceding separator");
                    type(Qt.Key_G); type(Qt.Key_G); type(Qt.Key_L); type(Qt.Key_V); type(Qt.Key_L);
                    check(field.selectedText === "😀b", "visual motion selects whole code points inclusively");
                    type(Qt.Key_D);
                    check(vim.mode === "normal" && field.text.startsWith("a two"), "visual delete");
                    type("$"); type(Qt.Key_B); type(Qt.Key_V); type(Qt.Key_Left); type(Qt.Key_Y);
                    clipboard.clear(); clipboard.paste();
                    check(clipboard.text === " t" && vim.mode === "normal", "b, backward visual selection and yank");
                    type(Qt.Key_D); type(Qt.Key_Escape);
                    check(!vim.pending && !vim.leaveMode(), "Escape cancels pending commands before exiting normal");
                    type(Qt.Key_Z);
                    check(field.text.startsWith("a two"), "unhandled normal keys do not type");
                    type("A"); type(Qt.Key_Z); type(Qt.Key_Escape);
                    check(vim.mode === "normal" && field.text.startsWith("a twoz\n"), "A types natively then Escape returns to normal");
                    console.log("PASS: note motions, registers and Unicode editing");
                } catch (e) { console.log("FAIL: " + e); }
                Qt.quit();
            }
        }
    }
}
