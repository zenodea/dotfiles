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
    readonly property bool visual: mode === "visual" || mode === "vline"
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
        case "e": {
            let at = next(p);
            while (at < text.length && !wordClass(at)) at = next(at);
            while (next(at) < text.length && wordClass(next(at)) === wordClass(at)) at = next(at);
            return Math.min(at, last(at));
        }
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

    // Text objects return [start, exclusive end, linewise?], shared by Visual and operators.
    function objectRange(key, p, around) {
        if (key === "w" || key === "W") {
            const lo = start(p), hi = end(p);
            if (p >= hi) return null;
            const kind = i => key === "W" ? Math.min(1, wordClass(i)) : wordClass(i);
            let a = p, b = next(p);
            while (a > lo && kind(prev(a)) === kind(p)) a = prev(a);
            while (b < hi && kind(b) === kind(p)) b = next(b);
            if (around && !kind(p) && b < hi) {
                const k = kind(b);
                while (b < hi && kind(b) === k) b = next(b);
            } else if (around && b < hi && !kind(b)) {
                while (b < hi && !kind(b)) b = next(b);
            } else if (around) {
                while (a > lo && !kind(prev(a))) a = prev(a);
            }
            return [a, b];
        }
        if (key === "p") {
            const blank = i => !text.slice(i, end(i)).trim();
            let a = start(p), b = a;
            const empty = blank(a);
            while (a > 0 && blank(start(a - 1)) === empty) a = start(a - 1);
            while (end(b) < text.length && blank(end(b) + 1) === empty) b = end(b) + 1;
            if (around && !empty) {
                if (end(b) < text.length) {
                    while (end(b) < text.length && blank(end(b) + 1)) b = end(b) + 1;
                } else {
                    while (a > 0 && blank(start(a - 1))) a = start(a - 1);
                }
            }
            return [a, Math.min(text.length, end(b) + 1), true];
        }
        if (["\"", "'", "`"].includes(key)) {
            let a = -1, escaped = false;
            const limit = end(p);
            for (let i = start(p); i < limit; i++) {
                if (text[i] === key && !escaped) {
                    if (a < 0) a = i;
                    else if (p <= i) return around ? [a, i + 1] : [a + 1, i];
                    else a = -1;
                }
                escaped = text[i] === "\\" && !escaped;
            }
            return null;
        }
        const pair = ["()", "[]", "{}", "<>"].find(s => s.includes(key === "b" ? "(" : key === "B" ? "{" : key));
        if (key && pair) {
            let depth = 0, a = p;
            for (; a >= 0; a--) {
                if (text[a] === pair[1] && a !== p) depth++;
                if (text[a] === pair[0] && depth-- === 0) break;
            }
            if (a < 0) return null;
            depth = 0;
            for (let b = a + 1; b < text.length; b++) {
                if (text[b] === pair[0]) depth++;
                if (text[b] === pair[1] && depth-- === 0) return around ? [a, b + 1] : [a + 1, b];
            }
        }
        return null;
    }

    function cursor(p) {
        editor.deselect();
        editor.cursorPosition = Math.min(p, last(p));
    }
    function selectTo(p) {
        head = Math.max(0, Math.min(p, text.length));
        if (mode === "vline") {
            const lo = start(Math.min(anchor, head));
            const hi = Math.min(text.length, end(Math.max(anchor, head)) + 1);
            editor.select(head < anchor ? hi : lo, head < anchor ? lo : hi);
        } else if (head < anchor) editor.select(next(anchor), head);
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
        cursor(visual ? head : mode === "insert" && p > start(p) ? prev(p) : p);
        mode = "normal";
        pending = "";
        return true;
    }
    function operate(op, from, to, wholeLine, restore) {
        if (op !== "y" && editor.readOnly) return;
        linewise = wholeLine;
        registerText = text.slice(from, to);
        // A line register stores contents, not the separator used to remove the line.
        const includesLastEmptyLine = mode === "vline" && Math.max(anchor, head) === text.length;
        if (wholeLine && !includesLastEmptyLine && registerText.endsWith("\n")) registerText = registerText.slice(0, -1);
        if (op === "y") {
            editor.select(from, to);
            editor.copy();
            cursor(restore);
        } else if (op === "c") {
            // Leave one line to type on when changing whole lines.
            if (wholeLine && !includesLastEmptyLine && text[to - 1] === "\n") to--;
            if (to > from) { editor.remove(from, to); edited(); }
            editor.deselect();
            editor.cursorPosition = from;
            mode = "insert";
            return;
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
        const insertBelow = linewise && after && text.length > 0;
        if (linewise) {
            p = after ? end(p) : start(p);
            if (text.length) value = after ? "\n" + value : value + "\n";
        } else if (after) p = Math.min(end(p), next(p));
        editor.insert(p, value);
        cursor(linewise ? p + (insertBelow ? 1 : 0) : prev(p + value.length));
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
        if (event.matches(StandardKey.SelectAll)) {
            pending = "";
            mode = "vline";
            anchor = 0;
            selectTo(text.length);
            return true;
        }
        const key = commandKey(event);
        const p = visual ? head : Math.min(editor.cursorPosition, last(editor.cursorPosition));
        const op = pending;
        pending = "";
        if (op.endsWith("i") || op.endsWith("a")) {
            const range = objectRange(key, p, op.endsWith("a"));
            if (!range) return true;
            const [lo, hi, lines] = range;
            if (visual) {
                mode = lines ? "vline" : "visual";
                anchor = lo;
                selectTo(Math.max(lo, prev(hi)));
                if (lo === hi) editor.select(lo, lo);
            } else if (lo < hi || op[0] === "c") operate(op[0], lo, hi, !!lines, lo);
        } else if ((["y", "d", "c"].includes(op) || (visual && !op)) && (key === "i" || key === "a")) {
            pending = op + key;
        } else if (["y", "d", "c"].includes(op)) {
            if (key === op) operate(op, start(p), Math.min(text.length, end(p) + 1), true, p);
            else if (key === "w" && op === "c" && wordClass(p)) {
                let to = p;
                while (to < text.length && wordClass(to) === wordClass(p)) to = next(to);
                operate(op, p, to, false, p);
            } else if (key === "w") operate(op, p, word(p), false, p);
            else if (key === "$") operate(op, p, end(p), false, p);
        } else if (!op && key === "g") pending = "g";
        else {
            const dest = motion(op === "g" ? (key === "g" ? "gg" : "") : key, p);
            if (dest >= 0) {
                if (visual) selectTo(dest);
                else cursor(dest);
            } else if (op) return true;
            else if (key === "v" || key === "V") {
                const target = key === "v" ? "visual" : "vline";
                if (mode === target) leaveMode();
                else {
                    if (!visual) anchor = p;
                    mode = target;
                    selectTo(p);
                }
            } else if (visual) {
                if (["y", "d", "x", "c"].includes(key)) operate(key === "x" ? "d" : key, editor.selectionStart, editor.selectionEnd, mode === "vline", editor.selectionStart);
                else if (key === "o") { const other = anchor; anchor = head; selectTo(other); }
            } else {
                switch (key) {
                case "d": case "y": case "c": pending = key; break;
                case "D": case "C": operate(key.toLowerCase(), p, end(p), false, p); break;
                case "o": case "O": {
                    if (editor.readOnly) break;
                    const below = key === "o";
                    const at = below ? end(p) : start(p);
                    editor.insert(at, "\n");
                    editor.cursorPosition = at + (below ? 1 : 0);
                    mode = "insert";
                    edited();
                    break;
                }
                case "x": if (p < end(p)) operate("d", p, next(p), false, p); break;
                case "P": case "p": put(p, key === "p"); break;
                case "i": case "I": case "a": case "A":
                    editor.deselect();
                    if (key === "I") editor.cursorPosition = start(p) + text.slice(start(p), end(p)).match(/^[ \t]*/)[0].length;
                    else editor.cursorPosition = key === "i" ? p : key === "A" ? end(p) : Math.min(end(p), next(p));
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
