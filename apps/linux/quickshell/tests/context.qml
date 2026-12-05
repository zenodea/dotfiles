import QtQuick
import Quickshell
import qs.providers
import qs.palette
import qs.services

ShellRoot {
    id: test
    property int stage: 0
    PaletteModel { id: search }
    FloatingWindow {
        visible: true
        implicitWidth: 720; implicitHeight: view.height
        PaletteView { id: view; model: search }
    }
    Timer {
        interval: 100; running: true; repeat: true
        function check(ok, message) { if (!ok) throw new Error(message); }
        function battery(level) { SystemProvider.battery = {isLaptopBattery: true, isPresent: true, percentage: level}; }
        function entry(title) { return search.candidates.find(r => r.title === title); }
        onTriggered: {
            try {
                if (test.stage === 0) {
                    check(Quickshell.env("XDG_RUNTIME_DIR") === `${Quickshell.shellDir}/runtime`, "run only in the test fixture");
                    search.pins = ["commands:Zen mode", "commands:Notes"];
                    search.usage = {};
                    Monitor.cpu = {usage: 0.96}; Monitor.mem = {used: 92, total: 100}; Monitor.disk = 0.98;
                    Monitor.temps = [{name: "Package", value: 93}]; Monitor.gpus = [{name: "Test card", engines: [{name: "Render", busy: 0.98}]}];
                    Monitor.net = {iface: "test0", rx: 65536, tx: 1024}; Monitor.power = {watts: 12.3, battery: true};
                    Monitor.fans = [2500]; Monitor.uptime = 5400; Monitor.count = 200; Monitor.ready = true;
                    Updates.age = 30; Updates.repo = 2; Updates.aur = 0;
                    battery(14);
                    check(search.results.slice(0, 6).map(r => r.title).join() === "Battery,Temperatures,Disk,Memory,CPU,GPU", "live warnings outrank pins by severity");
                    check(entry("Battery").preview === "14%" && entry("CPU").preview === "96%", "battery and total CPU preview their readings");
                    check(entry("Network").preview.includes("64") && entry("Power draw").preview === "12.3 W" && entry("Updates").preview === "2", "traffic, wattage and updates preview real readings");
                    check(entry("Processes").preview.includes("200") && entry("Fans").preview.includes("2500") && entry("Uptime").preview === Monitor.uptimeText, "other monitor pages also have useful previews");
                    view.input.text = "power";
                    const matches = search.results.map(r => r.title);
                    check(matches.includes("Battery") && matches.indexOf("Battery") > matches.indexOf("Power profile") && matches.includes("Power profile"), "an urgent keyword match does not outrank a better title match");
                    view.input.text = "CPU";
                    check(search.results[0].title === "CPU" && !search.results.some(r => r.title === "Battery"), "typing does not prepend unrelated alerts");
                } else {
                    const row = view.resultView.currentItem;
                    const title = row?.children.find(c => c.visible && c.textFormat === Text.StyledText);
                    check(title?.width > 0 && title.text.replace(/<[^>]+>/g, "") === "CPU (96%)" && !title.truncated, "reading appears in parentheses immediately after the title");
                    battery(0.15); Monitor.cpu = {usage: 0.899}; Monitor.temps = []; Monitor.gpus = []; Monitor.disk = 0.94; Monitor.mem = {used: 89, total: 100};
                    Vpn.state = "absent";
                    view.input.text = "";
                    check(search.results[0].key === search.pins[0] && !entry("CPU").attention && !entry("Battery").attention, "warnings clear at the boundary and pins resume");
                    view.step(1);
                    check(view.current?.title === "Notes", "manually selected Notes");
                    Monitor.cpu = {usage: 0.90}; battery(0.14);
                    check(search.results[0].title === "Battery" && search.results[1].title === "CPU" && view.current?.title === "Notes", "a live reordering preserves the user's chosen entry");
                    search.pins = ["system:Battery"];
                    check(search.results.filter(r => r.key === "system:Battery").length === 1 && search.results[0].preview.includes("14%"), "pinning an urgent page keeps one row and its preview");
                    battery(null); Monitor.cpu = {};
                    check(!entry("Battery").preview && !entry("Battery").attention && !entry("CPU").preview && !entry("CPU").attention, "missing samples are not alarms or zeroes");
                    console.log("PASS: live result previews, contextual ranking and stable keyboard selection");
                    Qt.quit();
                }
                test.stage++;
            } catch (e) { console.log("FAIL: " + e); Qt.quit(); }
        }
    }
}
