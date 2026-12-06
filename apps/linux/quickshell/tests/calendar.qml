import QtQuick
import QtTest
import Quickshell
import qs.palette
import qs.services

ShellRoot {
    id: test
    property int stage: 0
    function check(ok, message) { if (!ok) throw Error(message); }
    function key(k, mod = Qt.NoModifier) { keys.keyClick(k, mod, 0); }
    function date() { return Qt.formatDate(view.pageItem.selected, "yyyy-MM-dd"); }
    function label(item, text) {
        if (item.visible && item.text === text) return item;
        for (const child of item.children ?? []) {
            const result = label(child, text);
            if (result) return result;
        }
        return null;
    }
    TestEvent { id: keys }
    PaletteModel { id: search }
    FloatingWindow {
        visible: true; implicitWidth: view.width; implicitHeight: view.height
        PaletteView { id: view; model: search; onActivated: (entry, action) => search.run(entry, action) }
    }
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            try {
                if (!test.stage) {
                    view.input.forceActiveFocus();
                    for (const query of ["date", "calendar", "clock", "time", "weather"]) {
                        view.input.text = query;
                        test.check(view.current?.opens?.calendar && /\d\d:\d\d/.test(view.current.preview), "page and clock preview for " + query);
                    }
                    test.key(Qt.Key_Return);
                } else if (test.stage === 1) {
                    const page = view.pageItem;
                    test.check(view.calendarPage && !!page && !view.input.text && !Panels.anyOpen && !Monitor.palettePage, "inline Calendar opens with no drawer");
                    page.now = new Date(2024, 0, 31, 17, 42);
                    test.check(test.date() === "2024-01-31" && test.label(page, "17:42"), "live date and time");
                    Weather.known = false;
                    test.check(test.label(page, "Weather unavailable") && !test.label(page, "0°C"), "missing weather is not zero degrees");
                    Weather.temp = 0; Weather.low = -2; Weather.high = 3; Weather.known = true;
                    test.check(test.label(page, "0°C") && test.label(page, "Low -2°   High 3°"), "real zero temperature and range");
                    test.key(Qt.Key_PageDown);
                    test.check(test.date() === "2024-02-29", "paging from January 31 clamps to leap day");
                    test.key(Qt.Key_Right); test.key(Qt.Key_J, Qt.ControlModifier);
                    test.check(test.date() === "2024-03-08", "one arrow moves a day, one vertical step a week");
                    view.input.text = "2025-02-29"; test.key(Qt.Key_Return);
                    test.check(test.date() === "2024-03-08" && view.input.text === "2025-02-29", "invalid date does not roll into March");
                    view.input.text = "2026-01-01"; test.key(Qt.Key_Return);
                    test.check(test.date() === "2026-01-01" && !view.input.text, "Enter jumps to a valid typed date");
                    test.key(Qt.Key_PageUp);
                    test.check(test.date() === "2025-12-01", "previous month across a year boundary");
                    test.key(Qt.Key_Home); page.now = new Date(2024, 1, 1, 0, 0);
                    test.check(test.date() === "2024-02-01" && test.label(page, "00:00"), "Today follows the live clock across midnight");
                } else {
                    const page = view.pageItem;
                    const day = test.label(page, "15");
                    test.check(day && day.width > 0 && day.height > 0, "calendar cells are rendered");
                    keys.mouseClick(day, day.width / 2, day.height / 2, Qt.LeftButton, Qt.NoModifier, 0);
                    test.check(test.date() === "2024-02-15", "click selects the displayed day");
                    test.key(Qt.Key_Escape);
                    test.check(!search.scope && !view.input.text && !Panels.anyOpen, "Escape returns to empty Home");
                    console.log("PASS: calendar navigation, date jumps, clock and weather"); Qt.quit();
                }
                test.stage++;
            } catch (e) { console.log("FAIL: " + e); Qt.quit(); }
        }
    }
}
