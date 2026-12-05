import QtQuick
import Quickshell
import Quickshell.Networking
import qs.providers

ShellRoot {
    function expect(rows, previews, attention): void {
        previews.forEach((preview, index) => {
            const row = rows[index];
            if (row.preview !== preview || row.attention !== (attention[row.opens.settings] ?? 0))
                throw new Error(`unexpected preview or attention on ${row.title}`);
        });
    }

    Component.onCompleted: {
        try {
            const wifi = { type: DeviceType.Wifi, connected: true, networks: { values: [{ connected: true, name: "Test\nWi-Fi" }] } };
            const bt = { enabled: true, devices: { values: [
                { connected: true, name: "Test\nkeyboard", batteryAvailable: true, battery: 0.15 },
                { connected: true, name: "Mouse", batteryAvailable: false, battery: 0 },
                { connected: true, batteryAvailable: true, battery: -1 },
                { connected: false, batteryAvailable: true, battery: 0.05 }
            ] } };
            const mic = { ready: true, audio: { muted: true, volume: 0.5 } };
            const sink = { ready: true, audio: { muted: false, volume: 0.42 } };
            const pages = ControlProvider.pages;
            expect(pages([wifi], true, bt, {state: "connected", city: "Oslo"}, mic, sink), ["Test Wi-Fi", "Test keyboard, Mouse", "Oslo", "Muted", "42%"], {});
            expect(pages([wifi], false, { enabled: false }, {state: "disconnected"}, null, {ready: true, audio: {volume: 0}}), ["", "", "", "", "0%"], {});
            expect(pages([{type: DeviceType.Wifi, connected: false}], true, {enabled: true, devices: {values: []}}, {state: "connecting"}, null, null), ["", "", "", "", ""], {});
            bt.devices.values.push({ connected: true, name: "Headphones", batteryAvailable: true, battery: 0.12 });
            expect(pages([], false, bt, {state: "down"}, {ready: false, audio: {volume: 0}}, {ready: true, audio: {volume: NaN}}), ["", "Headphones 12%", "Daemon down", "", ""], {bluetooth: 25, vpn: 15});
            expect(pages([{ type: DeviceType.Wired, connected: true }], true, null, {state: "absent"}, null, null), ["", "", "", "", ""], {});
            console.log("PASS: passive device previews and attention");
        } catch (e) {
            console.log("FAIL: " + e);
        }
        Qt.callLater(Qt.quit);
    }
}
