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
            function sequence(command) { for (const c of command) type(c); }
            function sample(value, p = 0) {
                field.text = value;
                field.cursorPosition = p;
                vim.reset("normal");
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
                    const note = "one\nblue fox\n\nlast 📝";
                    sample(note, 6);
                    type("V");
                    check(vim.mode === "vline" && field.selectedText === "blue fox\n", "V selects the whole logical line");
                    sequence("jok");
                    check(field.selectedText === "one\nblue fox\n\n", "linewise expansion works backwards from the swapped endpoint");
                    type(Qt.Key_Escape);
                    check(vim.mode === "normal" && field.text === note, "Esc cancels a line selection without editing");
                    sequence("ggVGy");
                    clipboard.clear(); clipboard.paste();
                    check(clipboard.text === note, "ggVG y copies the complete note including the last character");
                    keys.keyClick(Qt.Key_A, Qt.ControlModifier, 0);
                    check(field.selectedText === note, "Ctrl+A selects the entire note");
                    sequence("dp");
                    check(field.text === note, "deleting and putting a whole note does not add a blank line");
                    sample("one\ntwo\n"); sequence("ggVGdp");
                    check(field.text === "one\ntwo\n", "whole-note put preserves a trailing empty line");
                    sample("  top\nbase", 2); sequence("oz");
                    check(field.text === "  top\nz\nbase" && vim.mode === "insert", "o opens a line below and starts typing");
                    type(Qt.Key_Escape); sequence("Oq");
                    check(field.text === "  top\nq\nz\nbase" && vim.mode === "insert", "O opens a line above");
                    type(Qt.Key_Escape); sequence("ggIx");
                    check(field.text.startsWith("  xtop\n"), "I types at the first nonblank");
                    sample("say (old) now", 6); sequence("ci)z");
                    check(field.text === "say (z) now" && vim.mode === "insert", "ci) replaces only the contents and starts Insert");
                    sample("a fox-tail ran", 3);
                    sequence("viw"); check(field.selectedText === "fox", "viw selects the word at the cursor");
                    type(Qt.Key_Escape); sequence("vaW"); check(field.selectedText === "fox-tail ", "vaW includes punctuation and outer whitespace");
                    sample(note, 6); sequence("vip"); check(field.selectedText === "one\nblue fox\n", "vip selects contiguous nonblank lines");
                    type(Qt.Key_Escape); sequence("vap"); check(field.selectedText === "one\nblue fox\n\n", "vap includes the separator");
                    sample('say "odd \\" cat"', 10); sequence('vi"');
                    check(field.selectedText === 'odd \\" cat', "vi quote ignores an escaped quote");
                    sample("a (outer [tiny (📝)] end)", 17); sequence("va(");
                    check(field.selectedText === "(📝)", "around nested parentheses selects the innermost pair");
                    sample("{prefix\n\n}", 4); sequence("vi{");
                    check(field.selectedText === "prefix\n\n", "inside a multiline pair preserves trailing newlines");
                    sample("x [blue] end", 4); sequence("di]");
                    check(field.text === "x [] end", "operators use the same inside ranges as Visual");
                    sample("unmatched(", 9); sequence("da(");
                    check(field.text === "unmatched(", "missing pair must not delete adjoining text");
                    console.log("PASS: note motions, registers and Unicode editing");
                } catch (e) { console.log("FAIL: " + e); }
                Qt.quit();
            }
        }
    }
}
