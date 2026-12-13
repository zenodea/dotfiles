pragma Singleton

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property string id: "commands"
    readonly property string label: "Commands"
    readonly property string tag: "Command"
    readonly property string verb: "Run"
    readonly property string glyph: "\u{f018d}"

    readonly property date now: clock.date
    SystemClock { id: clock; precision: SystemClock.Minutes }

    readonly property var notesPage: ({ notes: true, label: "Notes", pageCommand: "Notes", hint: "" })

    readonly property var entries: [
        {
            name: "Notes",
            sub: "Open a note or start typing a new one",
            keywords: "scratchpad quick notes jot memo text",
            icon: "󰎞",
            opens: root.notesPage
        },
        {
            name: "Notifications",
            sub: "Review waiting messages, open or dismiss them",
            keywords: "notification inbox alerts messages pending history",
            icon: "󰂚",
            preview: String(Notifs.count),
            opens: { page: "notifications", label: "Notifications", pageCommand: "Notifications", aliases: ["inbox"], hint: "Filter waiting notifications…" }
        },
        {
            name: "Workspaces",
            sub: "Find a running program or window by workspace",
            keywords: "workspace windows desktops apps programs switch focus hyprland",
            icon: "󰖯",
            opens: { workspaces: true, label: "Workspaces", pageCommand: "Workspaces", hint: "Search programs, window titles or workspaces…" }
        },
        {
            name: "Date & Calendar",
            sub: "Local clock, month view and weather",
            keywords: "date calendar clock time today month year weather forecast outdoor temperature",
            icon: "󰃭",
            preview: Qt.formatDateTime(root.now, "ddd d MMM · HH:mm"),
            opens: { calendar: true, label: "Date & Calendar", pageCommand: "Date & Calendar", aliases: ["calendar", "date", "clock", "time", "weather"], hint: "Jump to YYYY-MM-DD…" }
        },
        {
            name: "Display",
            sub: "Brightness, Night Light and connected monitors",
            keywords: "display screen brightness backlight monitor outputs night light refresh rate resolution scale",
            icon: "󰍹",
            preview: Brightness.available ? `${Brightness.percent}% brightness` : "",
            opens: { page: "display", label: "Display", pageCommand: "Display", aliases: ["brightness", "monitors"], hint: "Filter controls or monitors…" }
        },
        {
            name: "System Tray",
            sub: "Browse tray applications and their menus",
            keywords: "system tray status notifier applet indicator menu icons background apps",
            icon: "󰏖",
            opens: { page: "tray", label: "System Tray", pageCommand: "System Tray", aliases: ["tray"], hint: "Filter tray apps or menu items…" }
        },
        {
            name: "Keep awake",
            sub: "Stop the screen from sleeping",
            keywords: "caffeinate caffeine coffee idle sleep inhibit",
            icon: Idle.inhibited ? "\u{f0176}" : "\u{f0faa}",
            on: Idle.inhibited,
            hidden: !Idle.available,
            stay: true,
            run: () => Idle.toggle()
        },
        {
            name: "Do not disturb",
            sub: "Hold back notifications",
            keywords: "dnd silence quiet mute notifications",
            icon: Notifs.dnd ? "\u{f009b}" : "\u{f009a}",
            on: Notifs.dnd,
            stay: true,
            run: () => Notifs.dnd = !Notifs.dnd
        },
        {
            name: "Night light",
            sub: "Warm the screen colours",
            keywords: "toggle night mode warm blue",
            icon: Night.on ? "\u{f0594}" : "\u{f0599}",
            on: Night.on,
            hidden: !Night.available,
            stay: true,
            run: () => Night.toggle()
        },
        {
            name: "Zen mode",
            sub: "Hide the bar and frame",
            keywords: "toggle focus fullscreen",
            icon: "\u{f0293}",
            on: Panels.hidden,
            run: () => Panels.toggleZen()
        },
        {
            name: "Automatic theme",
            sub: "Follow the time of day",
            keywords: "toggle auto light dark",
            icon: "\u{f050e}",
            on: Dotfiles.autoTheme,
            stay: true,
            run: () => Dotfiles.toggleAuto()
        },
        {
            name: "Light and dark",
            sub: "Switch to the other variant",
            keywords: "toggle appearance theme",
            icon: Dotfiles.light ? "\u{f05a8}" : "\u{f0594}",
            state: Dotfiles.light ? "Light" : "Dark",
            hidden: !Dotfiles.paired,
            run: () => Dotfiles.toggleAppearance()
        },
        {
            name: "Record screen",
            sub: "Save to Videos",
            icon: "\u{f044a}",
            on: Recorder.recording,
            run: () => Recorder.toggle(false)
        },
        {
            name: "Record region",
            sub: "Save to Videos",
            icon: "\u{f0ec2}",
            on: Recorder.recording,
            run: () => Recorder.toggle(true)
        },
        {
            name: "Screenshot region",
            sub: "Save to Pictures",
            icon: "\u{f0e51}",
            run: () => Screenshot.take("region")
        },
        {
            name: "Screenshot region to clipboard",
            icon: "\u{f018f}",
            run: () => Screenshot.take("clip")
        },
        {
            name: "Screenshot screen",
            sub: "Save to Pictures",
            icon: "\u{f0379}",
            run: () => Screenshot.take("screen")
        },
        {
            name: "Copy screen to clipboard",
            sub: "Take a full-screen screenshot",
            keywords: "screenshot capture full screen copy clipboard",
            icon: "󰆏",
            hidden: !Tools.has("grim") || !Tools.has("wl-copy"),
            run: () => Screenshot.take("clipScreen")
        },
        {
            name: "Clear clipboard history",
            sub: "Remove all saved clipboard entries…",
            keywords: "wipe clean delete clipboard history",
            icon: "󰩹",
            hidden: !ClipboardHistory.available,
            opens: ClipboardProvider.clearPage
        }
    ]

    function results(query: string): var {
        const q = query.trim().toLowerCase();
        return entries.filter(c => !c.hidden && (!q || c.name.toLowerCase().includes(q))).map(c => Object.assign({
                kind: "command",
                tag: c.state ?? (c.on === undefined ? root.tag : c.on ? "On" : "Off")
            }, c));
    }

    function activate(item: var): void {
        item.run();
    }

    function actions(item: var): var {
        return [
            {
                label: item.on === undefined ? root.verb : item.on ? "Turn off" : "Turn on",
                stay: item.stay === true,
                run: item.run
            }
        ];
    }
}
