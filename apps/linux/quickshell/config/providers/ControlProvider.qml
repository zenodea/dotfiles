pragma Singleton

import QtQuick
import Quickshell

Singleton {
    readonly property string id: "controls"
    readonly property string label: "Controls"
    readonly property string tag: "Control"
    readonly property string glyph: "\u{f04c5}"

    function page(id: string, title: string, icon: string, sub: string, keywords: string, hint: string): var {
        return {
            // Keep the old sound-output pin when renaming its page.
            name: id === "output" ? "Sound output" : title, title, icon, sub, keywords,
            opens: { settings: id, label: title, pageCommand: title, hint }
        };
    }

    readonly property var entries: [
        page("wifi", "Wi-Fi", "\u{f05a9}", "Wireless networks and radio", "wifi wlan wireless network internet ssid", "Filter networks…"),
        page("bluetooth", "Bluetooth", "\u{f00af}", "Radio and paired devices", "bt headphones wireless pairing devices", "Filter devices…"),
        page("vpn", "VPN", "\u{f099d}", "Connection and recent locations", "mullvad tunnel privacy relay", "Filter locations…"),
        page("input", "Input", "\u{f036c}", "Microphones, recording level and mute", "audio sound input microphone mic source", "Filter microphones or recording apps…"),
        page("output", "Output", "\u{f057e}", "Speakers, headphones and playback volume", "audio sound output speakers headphones sink mute", "Filter speakers or playback apps…")
    ]

    function results(query: string): var {
        const q = query.trim().toLowerCase();
        return entries.filter(e => !q || e.title.toLowerCase().includes(q));
    }
}
