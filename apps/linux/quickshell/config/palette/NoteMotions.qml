import QtQuick
import QtQuick.Controls as Controls

QtObject {
    required property Controls.TextArea editor
    property string mode: "insert"
    property string pending: ""
    property int anchor: 0
    property int head: 0
    property string registerText: ""
    property bool linewise: false
    signal edited()

    readonly property string text: editor.text
    // QTextCursor offsets count UTF-16 units. Never split a surrogate pair.
    function next(p) { return Math.min(text.length, p + (text.codePointAt(p) > 0xffff ? 2 : 1)); }
    function prev(p) {
        const unit = text.charCodeAt(p - 1);
        return Math.max(0, p - (unit >= 0xdc00 && unit <= 0xdfff ? 2 : 1));
    }
    function start(p) { return p > 0 ? text.lastIndexOf("\n", p - 1) + 1 : 0; }
    function end(p) {
        const n = text.indexOf("\n", p);
        return n === -1 ? text.length : n;
    }
    function last(p) { return Math.max(start(p), prev(end(p))); }
    function wordClass(p) {
        const c = text[p];
        return /\s/.test(c) ? 0 : /[\w\u0080-\uffff]/.test(c) ? 1 : 2;
    }
    function word(p) {
        const kind = wordClass(p);
        while (p < text.length && wordClass(p) === kind) p = next(p);
        while (p < text.length && !wordClass(p)) p = next(p);
        return p;
    }
    function motion(key, p) {
        switch (key) {
        case "h": return Math.max(start(p), prev(p));
        case "l": return Math.min(last(p), next(p));
        case "0": return start(p);
        case "$": return last(p);
        case "gg": return 0;
        case "G": return start(text.length);
        case "w": return word(p);
        case "b":
            p = prev(p);
            while (p > 0 && !wordClass(p)) p = prev(p);
            while (p > 0 && wordClass(prev(p)) === wordClass(p)) p = prev(p);
            return p;
        case "j": case "k": {
            const s = start(p);
            const target = key === "j" ? end(p) + 1 : s ? start(s - 1) : -1;
            if (target < 0 || target > text.length) return p;
            let dest = target;
            const stop = last(target);
            for (let i = s; i < p && dest < stop; i = next(i)) dest = next(dest);
            return dest;
        }
        default: return -1;
        }
    }

    function cursor(p) {
        editor.deselect();
        editor.cursorPosition = Math.min(p, last(p));
    }
    function selectTo(p) {
        head = Math.min(p, last(p));
        if (head < anchor) editor.select(next(anchor), head);
        else editor.select(anchor, next(head));
    }
    function reset(newMode) {
        pending = "";
        mode = newMode;
        if (mode === "normal") cursor(editor.cursorPosition);
        else editor.deselect();
    }
    function leaveMode() {
        if (mode === "normal" && !pending) return false;
        const p = editor.cursorPosition;
        cursor(mode === "visual" ? head : mode === "insert" && p > start(p) ? prev(p) : p);
        mode = "normal";
        pending = "";
        return true;
    }
    function operate(op, from, to, wholeLine, restore) {
        if (op === "d" && editor.readOnly) return;
        linewise = wholeLine;
        registerText = text.slice(from, to);
        // A line register stores contents, not the separator used to remove the line.
        if (wholeLine && registerText.endsWith("\n")) registerText = registerText.slice(0, -1);
        if (op === "y") {
            editor.select(from, to);
            editor.copy();
            cursor(restore);
        } else {
            if (wholeLine && to === text.length && from > 0 && (from === to || text[to - 1] !== "\n")) from--;
            if (from < to) {
                editor.remove(from, to);
                cursor(wholeLine ? start(Math.min(from, text.length)) : from);
                edited();
            }
        }
        mode = "normal";
    }
    function put(p, after) {
        if (editor.readOnly || (!linewise && !registerText)) return;
        let value = registerText;
        if (linewise) {
            p = after ? end(p) : start(p);
            value = after ? "\n" + value : value + "\n";
        } else if (after) p = Math.min(end(p), next(p));
        editor.insert(p, value);
        cursor(linewise ? p + (after ? 1 : 0) : prev(p + value.length));
        edited();
    }
    function commandKey(event) {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return "";
        switch (event.key) {
        case Qt.Key_Left: return "h";
        case Qt.Key_Down: return "j";
        case Qt.Key_Up: return "k";
        case Qt.Key_Right: return "l";
        default: return event.text;
        }
    }
    function handle(event) {
        if (mode === "insert") return false;
        if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta].includes(event.key)) return true;
        const key = commandKey(event);
        const p = mode === "visual" ? head : Math.min(editor.cursorPosition, last(editor.cursorPosition));
        const op = pending;
        pending = "";
        if (op === "y" || op === "d") {
            if (key === op) operate(op, start(p), Math.min(text.length, end(p) + 1), true, p);
            else if (key === "w") operate(op, p, word(p), false, p);
        } else if (!op && key === "g") pending = "g";
        else {
            const dest = motion(op === "g" ? (key === "g" ? "gg" : "") : key, p);
            if (dest >= 0) {
                if (mode === "visual") selectTo(dest);
                else cursor(dest);
            } else if (op) return true;
            else if (mode === "visual") {
                if (key === "y" || key === "d") operate(key, editor.selectionStart, editor.selectionEnd, false, editor.selectionStart);
                else if (key === "v") leaveMode();
            } else {
                switch (key) {
                case "d": case "y": pending = key; break;
                case "x": if (p < end(p)) operate("d", p, next(p), false, p); break;
                case "P": case "p": put(p, key === "p"); break;
                case "v": mode = "visual"; anchor = p; selectTo(p); break;
                case "i": case "a": case "A":
                    editor.deselect();
                    editor.cursorPosition = key === "i" ? p : key === "A" ? end(p) : Math.min(end(p), next(p));
                    mode = "insert";
                    break;
                case "u":
                    if (!editor.readOnly && editor.canUndo) { editor.undo(); cursor(editor.cursorPosition); edited(); }
                    break;
                }
            }
        }
        return true;
    }
}
