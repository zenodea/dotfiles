import QtQuick
import QtTest
import Quickshell
import qs.palette

ShellRoot {
    id: root
    property var calls: []
    function check(ok, message) { if (!ok) throw new Error(message); }

    QtObject {
        id: backlightFake
        property bool available: true
        property bool writable: true
        property int percent: 42
        property string device: "panel0"
        function set(pct) { root.calls.push(`${device}:${pct}`); percent = pct; }
    }
    QtObject {
        id: nightFake
        property bool available: true
        property int temperature: 6500
        readonly property bool on: temperature === 4000
        function refresh() {} // No hardware probe or write in this fixture.
        function toggle() { temperature = on ? 6500 : 4000; root.calls.push(`night:${temperature}`); }
    }
    TestEvent { id: mouse }
    FloatingWindow {
        visible: true
        implicitWidth: 720
        implicitHeight: 320

        DisplayPage {
            id: page
            anchors.fill: parent
            backlight: backlightFake
            night: nightFake
            screens: [{ name: "DP-1", width: 1600, height: 900, devicePixelRatio: 1.5 },
                      { name: "HDMI-A-1", model: "Desk", width: 1600, height: 900, devicePixelRatio: 2 }]
            compositor: QtObject {
                property var monitors: ({ values: [{ name: "DP-1", description: "Studio", scale: 1.6666666, lastIpcObject: { width: 2400, height: 1350, refreshRate: 119.997 } }] })
                function refreshMonitors() {}
            }
        }
        Timer {
            running: true; interval: 80
            onTriggered: {
                try {
                    root.check(page.rows.length === 4 && page.selected.kind === "brightness", "Merge compositor and shell outputs by connector");
                    root.check(!page.accept() && page.horizontal(1) && page.targetPercent === 47, "Draft starts from current reading");
                    page.step(1);
                    root.check(page.selected.kind === "night" && !page.horizontal(1), "Browse Night Light without changing it");
                    page.query = "studio";
                    root.check(page.selected.detail === "2400 × 1350 px · 120 Hz · 1.67× scale" && !page.accept(), "Filter by description; compositor mode is pixel resolution");
                    page.query = "desk";
                    root.check(page.selected.detail === "1600 × 900 logical · 2× scale", "Shell-only geometry is labeled as logical size, not pixels");
                    page.query = "no match";
                    root.check(!page.rows.length && !page.accept(), "Empty search is inert");
                    page.query = "brightness";
                    root.check(page.targetPercent === 42 && !root.calls.length, "No writes on enter page, browse, filter, or cancel draft");
                    page.horizontal(-1);
                    root.check(page.accept() && !page.accept() && root.calls.join() === "panel0:37", "Apply sends the exact chosen target once");
                    page.horizontal(-100);
                    root.check(page.targetPercent === 1, "Respect service minimum");
                    backlightFake.device = "panel1";
                    root.check(!page.accept(), "Never transfer a draft to a different device");
                    page.horizontal(100);
                    root.check(page.targetPercent === 100, "Respect maximum");
                    backlightFake.writable = false;
                    root.check(!page.horizontal(1) && !page.accept() && page.selected.detail.includes("Read only"), "Read-only brightness stays visible and inert");
                    backlightFake.available = false;
                    root.check(page.selected.detail === "No backlight detected" && !page.accept(), "Missing brightness device");
                    page.query = "night";
                    root.check(page.accept() && root.calls.join() === "panel0:37,night:4000", "Enter explicitly toggles Night Light");
                    nightFake.available = false;
                    root.check(!page.accept() && page.selected.detail.includes("Unavailable"), "Unavailable night service is inert");
                    nightFake.available = true;
                    nightFake.temperature = 0;
                    root.check(!page.accept(), "Don't toggle when first temperature is unknown");
                    page.compositor.monitors = { values: [] }; page.screens = []; page.query = "display";
                    root.check(page.selected.title === "No connected displays" && !page.accept(), "Missing monitors are reported honestly");
                    backlightFake.available = true; backlightFake.writable = true; nightFake.temperature = 4000; page.query = "";
                    clicks.start();
                } catch (e) { console.error("FAIL:", e.message); Qt.exit(1); }
            }
        }
        Timer {
            id: clicks
            interval: 50
            onTriggered: {
                try {
                    const click = (x, y) => mouse.mouseClick(page, x, y, Qt.LeftButton, Qt.NoModifier, 0);
                    click(60, 90); click(60, 28);
                    root.check(root.calls.length === 2, "Clicking row labels only browses");
                    click(605, 28);
                    root.check(page.targetPercent === 42 && root.calls.length === 2, "Clicking + adjusts draft without writing");
                    click(670, 28); click(655, 90);
                    root.check(root.calls.join() === "panel0:37,night:4000,panel1:42,night:6500", "Click Apply and Night Light target only their own controls");
                    console.log("PASS: display browsing, brightness drafts, night light and monitor modes"); Qt.exit(0);
                } catch (e) { console.error("FAIL:", e.message); Qt.exit(1); }
            }
        }
    }
}
