pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property string id: "controls"
    readonly property string label: "Controls"
    readonly property string tag: "Control"
    readonly property string glyph: "\u{f04c5}"
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    function page(id: string, name: string, icon: string, sub: string, keywords: string, hint: string): var {
        return {
            kind: "settings", name: id === "audio" ? "Sound output" : name, title: name, icon, sub, keywords,
            opens: { settings: id, label: name, pageCommand: name, hint }
        };
    }

    readonly property var entries: {
        const found = [
            page("wifi", "Wi-Fi", "\u{f05a9}", "Wireless networks and radio", "wifi wlan wireless network internet ssid", "Filter networks…"),
            page("bluetooth", "Bluetooth", "\u{f00af}", "Radio and paired devices", "bt headphones wireless pairing devices", "Filter devices…"),
            page("vpn", "VPN", "\u{f099d}", "Connection and recent locations", "mullvad tunnel privacy relay", "Filter locations…"),
            page("audio", "Audio", "\u{f04c3}", "Volume, outputs, microphones and apps", "sound output input speakers sink source mic mixer", "Filter audio controls…")
        ];
        if (sink?.audio)
            found.push({
                name: "Mute sound",
                sub: `Volume ${Math.round(sink.audio.volume * 100)}%`,
                keywords: "audio volume silence speaker toggle",
                icon: sink.audio.muted ? "\u{f075f}" : "\u{f057e}",
                on: sink.audio.muted,
                tag: sink.audio.muted ? "On" : "Off",
                run: () => { if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted; }
            });
        if (source?.audio)
            found.push({
                name: "Mute microphone",
                keywords: "audio mic input toggle",
                icon: source.audio.muted ? "\u{f036d}" : "\u{f036c}",
                on: source.audio.muted,
                tag: source.audio.muted ? "On" : "Off",
                run: () => { if (root.source?.audio) root.source.audio.muted = !root.source.audio.muted; }
            });
        return found;
    }

    function results(query: string): var {
        const q = query.trim().toLowerCase();
        return entries.filter(e => !q || (e.title ?? e.name).toLowerCase().includes(q));
    }

    function actions(item: var): var {
        return [{ label: item.on ? "Turn off" : "Turn on", stay: true, run: item.run }];
    }

    PwObjectTracker {
        objects: [root.sink, root.source].filter(Boolean)
    }
}
