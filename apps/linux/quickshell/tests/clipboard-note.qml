import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.palette
import qs.providers
import qs.services

ShellRoot {
    id: test
    readonly property bool isolated: Quickshell.env("XDG_STATE_HOME") === `${Quickshell.shellDir}/clip-state` && Quickshell.env("XDG_CACHE_HOME") === `${Quickshell.shellDir}/cache`
    property int stage: 0
    TestEvent { id: keys }
    PaletteModel { id: search }
    FileView { id: expected; path: test.isolated ? `${Quickshell.shellDir}/note-text` : ""; blockLoading: true }
    FloatingWindow {
        visible: true
        PaletteView {
            id: view
            model: search
            onActivated: (entry, action) => search.run(entry, action)
        }
    }
    Timer {
        interval: 100; repeat: true; running: true
        function check(ok, reason) { if (!ok) throw new Error(reason); }
        onTriggered: {
            try {
                check(test.isolated, "use temporary clipboard and note storage");
                if (test.stage === 0) {
                    if (!ClipboardHistory.entries.length) return;
                    search.scope = ClipboardProvider;
                    view.input.forceActiveFocus();
                    const index = view.actions.findIndex(a => a.label === "Save as note");
                    check(index > 0 && view.current.title.length < expected.text().length, "explicit secondary action on a truncated text preview");
                    keys.keyClick(Qt.Key_Tab, Qt.NoModifier, 0);
                    for (let i = 0; i < index; i++) keys.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                    keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
                } else if (test.stage === 1) {
                    if (!view.pageItem?.ready) return;
                    check(view.notesPage && view.pageItem.editing && view.pageItem.field.text === expected.text(), "selected clip opens in Notes with its exact text");
                    check(!view.input.text && !search.query && !Object.keys(search.usage).length, "no clip in search or usage history");
                    keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                    check(!search.scope, "saved note opens in Normal; Escape returns to Home");
                    search.scope = CommandProvider.notesPage;
                } else {
                    if (!view.pageItem?.ready) return;
                    check(view.pageItem.notes.length === 1 && !view.pageItem.editing, "reopening Notes doesn't import again");
                    ClipboardHistory.entries = [{id: "aaaaaaaaaaaaaaaa", kind: "image", preview: "png"}];
                    check(!ClipboardProvider.actions(ClipboardProvider.results("")[0]).some(a => a.label === "Save as note"), "images don't offer a text action");
                    view.pageItem.importClip("bbbbbbbbbbbbbbbb");
                    check(view.pageItem.problem && view.pageItem.notes.length === 1, "vanished clip creates no blank note");
                    console.log("PASS: clipboard to Notes without truncation or query history");
                    Qt.quit();
                }
                test.stage++;
            } catch (e) {
                console.log("FAIL: " + e);
                Qt.quit();
            }
        }
    }
}
