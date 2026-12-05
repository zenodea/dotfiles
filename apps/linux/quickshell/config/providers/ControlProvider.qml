pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import qs.services

Singleton {
    readonly property string id: "controls"
    readonly property string label: "Controls"
    readonly property string tag: "Control"
    readonly property string glyph: "\u{f04c5}"

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSource, Pipewire.defaultAudioSink]
    }

    function wifiPreview(devices, enabled): string {
        const active = enabled && devices.find(d => d.type === DeviceType.Wifi && d.connected);
        const ssid = active ? active.networks.values.find(n => n.connected)?.name : "";
        return ssid?.replace(/\s+/g, " ").trim() || "";
    }

    function bluetoothStatus(adapter): var {
        if (!adapter?.enabled) return { preview: "" };
        const connected = adapter.devices.values.filter(d => d.connected);
        const nameOf = device => device.name?.replace(/\s+/g, " ").trim() || "";
        const low = connected.filter(d => d.batteryAvailable && Number.isFinite(d.battery) && d.battery >= 0 && d.battery < 0.15).sort((a, b) => a.battery - b.battery)[0];
        if (low) {
            return { preview: [nameOf(low), `${Math.round(low.battery * 100)}%`].filter(Boolean).join(" "), attention: 25 };
        }
        return { preview: connected.map(nameOf).filter(Boolean).join(", ") };
    }

    function audioPreview(node): string {
        if (!node?.ready || !node.audio) return "";
        if (node.audio.muted) return "Muted";
        const volume = node.audio.volume;
        return Number.isFinite(volume) && volume >= 0 ? `${Math.round(100 * volume)}%` : "";
    }

    function pages(devices, wifiEnabled, adapter, vpn, source, sink): var {
        const page = (id, title, icon, sub, keywords, hint, preview, attention = 0) => ({
            // Keep the old sound-output pin when renaming its page.
            name: id === "output" ? "Sound output" : title, title, icon, sub, keywords, preview, attention,
            opens: { settings: id, label: title, pageCommand: title, hint }
        });
        const bt = bluetoothStatus(adapter);
        const vpnPreview = vpn.state === "connected" ? vpn.city || "" : vpn.state === "down" ? "Daemon down" : "";
        return [
            page("wifi", "Wi-Fi", "\u{f05a9}", "Wireless networks and radio", "wifi wlan wireless network internet ssid", "Filter networks…", wifiPreview(devices, wifiEnabled)),
            page("bluetooth", "Bluetooth", "\u{f00af}", "Radio and paired devices", "bt headphones wireless pairing devices", "Filter devices…", bt.preview, bt.attention),
            page("vpn", "VPN", "\u{f099d}", "Connection and recent locations", "mullvad tunnel privacy relay", "Filter locations…", vpnPreview, vpn.state === "down" ? 15 : 0),
            page("input", "Input", "\u{f036c}", "Microphones, recording level and mute", "audio sound input microphone mic source", "Filter microphones or recording apps…", audioPreview(source)),
            page("output", "Output", "\u{f057e}", "Speakers, headphones and playback volume", "audio sound output speakers headphones sink mute", "Filter speakers or playback apps…", audioPreview(sink))
        ];
    }

    readonly property var entries: pages(Networking.devices.values, Networking.wifiEnabled, Bluetooth.defaultAdapter, Vpn, Pipewire.defaultAudioSource, Pipewire.defaultAudioSink)

    function results(query: string): var {
        const q = query.trim().toLowerCase();
        return entries.filter(e => !q || e.title.toLowerCase().includes(q));
    }
}
