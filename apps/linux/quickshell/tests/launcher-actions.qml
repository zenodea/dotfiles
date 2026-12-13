import QtQuick
import QtTest
import Quickshell
import qs.palette
import qs.providers
import qs.services
import qs.widgets

ShellRoot {
    id: test
    property int phase: 0
    readonly property string question: "Does $(echo hello) mean something?"
    function findGlide(item) {
        if (item instanceof DividerGlide) return item;
        for (const child of item.children ?? []) { const glide = findGlide(child); if (glide) return glide; }
        return null;
    }
    function check(ok, message) { if (!ok) throw new Error(message); }
    TestEvent { id: keys }
    PaletteModel { id: search }
    FloatingWindow {
        visible: true
        implicitWidth: 720; implicitHeight: view.height
        PaletteView {
            id: view
            model: search
            onActivated: (entry, action) => search.run(entry, action)
        }
    }
    Timer {
        running: true; repeat: true; interval: 100
        onTriggered: {
            try {
                test.check(Quickshell.env("PATH").startsWith(Quickshell.shellDir + "/bin:") && Quickshell.env("XDG_CACHE_HOME") === Quickshell.shellDir + "/cache" && Quickshell.env("ASK_FIXTURE") === "1", "requires isolated executables and clipboard history");
                switch (test.phase) {
                case 0:
                    if (!ClipboardHistory.entries.length) return;
                    view.input.forceActiveFocus();
                    view.input.text = "ask";
                    test.check(view.current?.opens === AskProvider && !AskProvider.showing, "Ask is searchable, not a web fallback");
                    view.accept();
                    test.check(search.scope === AskProvider && !view.current, "opening Ask doesn't send a request");
                    keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                    view.input.text = "?" + test.question;
                    test.check(search.scope?.label === "Ask" && view.input.text === test.question && !AskProvider.job, "pasting a question opens Ask without submitting");
                    break;
                case 1:
                    test.check(!AskProvider.job, "typing alone doesn't launch Claude");
                    keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
                    test.check(AskProvider.showing, "Enter submits question");
                    break;
                case 2:
                    if (!AskProvider.text) return;
                    test.check(!findGlide(view).visible, "answer restores a still header");
                    test.check(AskProvider.canCopy && AskProvider.text === "fixture answer", "only explicit question goes to tool-free Claude");
                    view.accept(); // copies to the fixture wl-copy
                    keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                    test.check(!search.scope && !AskProvider.job && !view.input.text && !JSON.stringify(search.usage).includes(test.question), "Escape clears Ask without retaining question");
                    view.input.text = "?hold";
                    view.accept();
                    break;
                case 3:
                    test.check(findGlide(view).visible, "pending Ask glides along the header divider");
                    view.visible = false;
                    test.check(!AskProvider.job && !AskProvider.text && !search.scope && !view.input.text, "closing the palette cancels an outstanding request and discards the question");
                    view.visible = true;
                    view.input.forceActiveFocus();
                    view.input.text = "?fail";
                    view.accept();
                    break;
                case 4:
                    if (!AskProvider.text) return;
                    test.check(AskProvider.failed && !AskProvider.canCopy && AskProvider.text.includes("sign in"), "login failures are visible");
                    keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                    view.input.text = "Notifications";
                    test.check(view.current?.title === "Notifications" && view.current?.preview === String(Notifs.count), "waiting count on Home");
                    view.accept();
                    test.check(view.toolPage === "notifications" && view.pageItem && !Panels.anyOpen, "notification inbox opens inline");
                    keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                    view.input.text = "Copy screen to clipboard";
                    test.check(view.current?.title === "Copy screen to clipboard", "capture command found");
                    view.accept(); // screenshot timer calls fixture grim | wl-copy
                    view.input.text = "Clear clipboard history";
                    test.check(view.current?.title === "Clear clipboard history", "cleanup command found");
                    view.accept();
                    test.check(search.scope === ClipboardProvider.clearPage && view.current?.title === "Cancel", "clear command defaults to cancel");
                    view.accept();
                    test.check(search.scope === ClipboardProvider && ClipboardHistory.entries.length > 0 && view.current?.item.kind === "clip", "cancel preserves history and normal selection");
                    keys.keyClick(Qt.Key_Delete, Qt.ControlModifier, 0);
                    test.check(search.scope === ClipboardProvider.clearPage && ClipboardHistory.entries.length > 0, "scope shortcut requests confirmation");
                    keys.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                    test.check(view.current?.title === "Clear all saved entries", "must choose destructive action");
                    keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
                    break;
                default:
                    if (ClipboardHistory.entries.length || shotDelay.running) return;
                    console.log("PASS: explicit Ask, notifications routing, copy screen and confirmed clipboard cleanup");
                    Qt.quit();
                }
                if (test.phase === 4) shotDelay.start();
                ++test.phase;
            } catch (e) { console.error("FAIL:", e.message); Qt.exit(1); }
        }
    }
    Timer { id: shotDelay; interval: 550 }
}
