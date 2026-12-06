import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.palette
import qs.providers
import qs.services

ShellRoot {
    id: test
    property int stage: 0
    function check(ok, why) { if (!ok) throw Error(why); }
    function key(code) { keys.keyClick(code, Qt.NoModifier, 0); }
    function label(item, text) {
        if (item.visible && item.text === text) return item;
        for (const child of item.children ?? []) { const result = label(child, text); if (result) return result; }
        return null;
    }
    Process { id: radio; command: ["python3", Quickshell.shellDir + "/media-player.py", "Radio"] }
    Process { id: library; command: ["python3", Quickshell.shellDir + "/media-player.py", "Library"] }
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
                const page = view.pageItem;
                switch (test.stage) {
                case 0:
                    test.check(Quickshell.env("XDG_RUNTIME_DIR") === Quickshell.shellDir + "/runtime" && Media.players.length === 0, "use the isolated fixture");
                    view.input.forceActiveFocus(); view.input.text = "music"; test.key(Qt.Key_Return);
                    test.check(view.pageItem && test.label(view.pageItem, "No media players available"), "page exists without any player");
                    test.key(Qt.Key_Escape); search.pins = ["commands:Notes"];
                    SystemProvider.battery = {isLaptopBattery: true, isPresent: true, percentage: 0.10};
                    radio.running = true; library.running = true;
                    break;
                case 1: {
                    if (Media.players.length !== 2 || !Media.playing || Media.playing.trackTitle !== "Radio track") return;
                    Media.select(Media.players.find(p => p.identity === "Library"));
                    test.check(view.results[0].title === "Now Playing" && view.results[0].preview === "Radio track", "any playing player leads Home even above pins and low battery");
                    view.input.text = "battery"; test.check(view.current.title === "Battery", "typing outranks unrelated media");
                    view.input.text = ""; test.key(Qt.Key_Return);
                    test.check(view.pageItem.player === Media.playing && Media.player.identity === "Library" && !Panels.anyOpen, "open on the playing source without changing preferred player");
                    test.key(Qt.Key_Down); test.key(Qt.Key_Up);
                    test.check(view.pageItem.controls.map(c => c.id).join() === "toggle" && view.pageItem.row === 0, "browsing is passive and unsupported controls are omitted");
                    test.key(Qt.Key_Return); break;
                }
                case 2:
                    if (Media.playing) return;
                    test.key(Qt.Key_Escape);
                    test.check(view.results[0].title === "Battery" && !search.candidates.find(r => r.title === "Now Playing").attention, "paused playback releases top position");
                    view.input.text = "now playing"; test.key(Qt.Key_Return);
                    view.input.text = "Library track"; test.key(Qt.Key_Return);
                    test.check(!view.input.text && view.pageItem.player.identity === "Library" && !view.pageItem.player.isPlaying, "choosing a player by track does not start it");
                    break;
                case 3: {
                    const next = test.label(page, "Next");
                    test.check(next?.width > 0, "Next control is visible on supported source");
                    keys.mouseClick(next, next.width / 2, next.height / 2, Qt.LeftButton, Qt.NoModifier, 0); break;
                }
                case 4: library.running = false; break;
                case 5:
                    if (Media.players.length !== 1) return;
                    test.check(page.player?.identity === "Radio", "closed player falls back to a live handle");
                    test.key(Qt.Key_Escape);
                    test.check(!view.input.text && !search.scope, "Escape returns to empty Home");
                    console.log("PASS: active media recommendation, player selection and transport"); Qt.quit(); break;
                }
                test.stage++;
            } catch (e) { console.log("FAIL: " + e); Qt.quit(); }
        }
    }
}
