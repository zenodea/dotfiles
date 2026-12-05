pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.style

Singleton {
    id: root

    readonly property string id: "system"
    readonly property string label: "System"
    readonly property string tag: "System"
    readonly property bool fleeting: true
    readonly property string glyph: "\u{f04c5}"
    property var battery: UPower.displayDevice

    readonly property var entries: {
        const found = [];
        const share = value => `${Math.round(value * 100)}%`;
        // Only opted-in pages publish a compact reading. Missing data is not a zero.
        const stat = (value, attention, suffix = "") => Number.isFinite(value) && value >= 0 && value <= 1
            ? {preview: share(value) + suffix, attention} : {};
        const cpu = Monitor.ready ? Monitor.cpu.usage : null;
        const page = (name, icon, sub, keywords, hint, live = {}) => found.push({
            name, icon, sub, keywords, preview: live.preview, attention: live.attention,
            opens: { monitor: name.toLowerCase(), label: name, pageCommand: name, hint }
        });
        page("Processes", "\u{f018d}", "Process activity by CPU or memory", "tasks apps processes cpu memory top", "Filter by process name…", {preview: Monitor.ready ? String(Monitor.count) : ""});
        page("CPU", "\u{f0ee0}", "Core load, frequency and temperature", "processor load usage cores frequency system stats", "Filter cores…", stat(cpu, cpu >= 0.90 ? 50 : 0));
        page("Network", "\u{f0928}", "Traffic history, interfaces and processes", "wifi ethernet internet speed traffic interfaces system stats", "Filter interfaces or processes…", {
            preview: Monitor.ready && Monitor.net.iface && (Monitor.net.rx || Monitor.net.tx) ? `↓ ${Monitor.rate(Monitor.net.rx)}  ↑ ${Monitor.rate(Monitor.net.tx)}` : ""
        });

        const add = (id, name, icon, summary, keywords, readings, meter = -1, tint = Theme.accent, live = {}) => found.push({
            name, icon, summary, readings, meter, tint, preview: live.preview, attention: live.attention, keywords: `system stats ${keywords}`,
            opens: { monitor: "system-detail", id, label: name, pageCommand: name, hint: "Filter readings…" }
        });
        const row = (label, value, meter = -1, tint = Theme.accent) => ({label, value, meter, tint});
        const load = value => value >= 0.9 ? Theme.red : value >= 0.7 ? Theme.orange : Theme.accent;
        const group = p => p.name + (p.count > 1 ? `  ×${p.count}` : "");

        const profiles = [[PowerProfile.PowerSaver, "Power saver", "󰾆"], [PowerProfile.Balanced, "Balanced", "󰾅"]];
        if (PowerProfiles.hasPerformanceProfile) profiles.push([PowerProfile.Performance, "Performance", "󰓅"]);
        const profileRows = profiles.map(([profile, label, icon]) => ({
            label, icon, profile, action: "profile", active: profile === PowerProfiles.profile,
            value: profile === PowerProfiles.profile ? "Active power profile" : "Power profile"
        }));
        const currentProfile = profiles.find(p => p[0] === PowerProfiles.profile)?.[1] ?? "";
        add("power-profile", "Power profile", "󰾅", currentProfile || "Power profiles", "battery performance balanced saver energy", profileRows, -1, Theme.accent, {preview: currentProfile});

        if (battery?.isLaptopBattery) {
            const raw = battery.percentage ?? 0;
            const level = raw <= 1 ? raw : raw / 100;
            const charging = battery.state === UPowerDeviceState.Charging;
            const full = battery.state === UPowerDeviceState.FullyCharged;
            const status = full ? "Full" : charging ? "Charging" : Monitor.power.ac ? "Plugged in" : "On battery";
            const left = duration(charging ? battery.timeToFull : battery.timeToEmpty);
            const parts = [share(level), status];
            const rows = [...profileRows, ...chargeRows(Charge)];
            if (left && !full)
                parts.push(charging ? `${left} until full` : `${left} left`);
            if (Math.abs(battery.changeRate ?? 0) > 0.05)
                rows.push(row(charging ? "Charging at" : "Drawing", `${Math.abs(battery.changeRate).toFixed(1)} W`));
            if (battery.energyCapacity > 0)
                rows.push(row("Charge", `${battery.energy.toFixed(1)} of ${battery.energyCapacity.toFixed(1)} Wh`));
            if (battery.healthSupported && battery.healthPercentage > 0)
                rows.push(row("Health", `${Math.round(battery.healthPercentage)}%`, battery.healthPercentage / 100));
            add("battery", "Battery", charging || full ? "\u{f0084}" : "\u{f0079}", parts.join(" · "), "power charge", rows, level, level <= 0.1 ? Theme.red : level <= 0.2 ? Theme.yellow : Theme.green,
                stat(battery.isPresent !== false && Number.isFinite(battery.percentage) ? level : null, level < 0.15 ? 90 : 0));
        }

        if (Monitor.ready) {
            const mem = Monitor.mem;
            const total = Math.max(1, mem.total);
            const swap = mem.swapTotal ? `${Monitor.size(mem.swapUsed)} / ${Monitor.size(mem.swapTotal)}${mem.zram ? " (zram)" : ""}` : "Not configured";
            const ram = [
                row("Used", Monitor.size(mem.used), Monitor.memShare),
                row("Cache", Monitor.size(mem.cache), mem.cache / total),
                row("Free", Monitor.size(mem.free), mem.free / total),
                row("Swap", swap)
            ];
            for (const p of Monitor.byMem)
                ram.push(row(group(p), `${Monitor.size(p.mem)}  ·  ${Math.round(p.cpu)}% CPU`, p.mem / total));
            add("memory", "Memory", "\u{f035b}", `${Monitor.size(mem.used)} of ${Monitor.size(mem.total)} · swap ${Monitor.size(mem.swapUsed)}`, "ram swap", ram, Monitor.memShare, load(Monitor.memShare),
                stat(mem.total > 0 ? Monitor.memShare : null, Monitor.memShare >= 0.90 ? 60 : 0));

            Monitor.gpus.forEach((gpu, i) => {
                const engines = gpu.engines ?? [];
                const busy = Math.max(0, ...engines.map(e => e.busy));
                const rows = engines.map(e => row(`${e.name} engine`, share(e.busy), e.busy, Theme.purple));
                if (gpu.driver)
                    rows.push(row("Driver", gpu.driver));
                if (gpu.maxFreq)
                    rows.push(row("Frequency", gpu.freq ? `${gpu.freq} / ${gpu.maxFreq} MHz` : "Asleep"));
                if (gpu.awake != null)
                    rows.push(row("Awake", share(gpu.awake), gpu.awake));
                if (gpu.media != null)
                    rows.push(row("Media awake", share(gpu.media), gpu.media));
                if (gpu.mem)
                    rows.push(row("Held by apps", Monitor.size(gpu.mem)));
                if (gpu.vramTotal)
                    rows.push(row("VRAM", `${Monitor.size(gpu.vram)} / ${Monitor.size(gpu.vramTotal)}`, gpu.vram / gpu.vramTotal));
                if (gpu.throttle?.length)
                    rows.push(row("Throttled", gpu.throttle.join(", ")));
                // Client accounting is system-wide, not attributed to a specific card.
                if (i === 0) {
                    const suffix = Monitor.gpus.length > 1 ? " (all GPUs)" : "";
                    for (const p of Monitor.byGpu)
                        rows.push(row(group(p) + suffix, `${share(p.gpu)}  ·  ${Monitor.size(p.gpuMem)} VRAM`, p.gpu));
                }
                add(`gpu-${i}`, Monitor.gpus.length > 1 ? `GPU ${i + 1}` : "GPU", "\u{f08ae}", `${gpu.name} · ${share(busy)} busy`, "graphics vram video", rows, busy, load(busy),
                    gpu.throttle?.length ? {preview: "Throttled", attention: 40} : stat(engines.length ? busy : null, busy >= 0.95 ? 30 : 0));
            });

            const disks = Monitor.disks.map(d => row(d.name, `Read ${Monitor.rate(d.read)} · Write ${Monitor.rate(d.write)}`));
            disks.unshift(row("Root filesystem", `${share(1 - Monitor.disk)} free`, 1 - Monitor.disk));
            add("disk", "Disk", "\u{f02ca}", `/ · ${share(Monitor.disk)} used`, "storage ssd space drive", disks, Monitor.disk, load(Monitor.disk),
                stat(Monitor.disk, Monitor.disk >= 0.95 ? 70 : 0, " used"));

            const hottest = Math.max(0, ...Monitor.temps.map(t => t.value));
            const temps = Monitor.temps.map(t => row(t.name, `${t.value}°C`, t.value / 100, Monitor.heat(t.value)));
            add("temperatures", "Temperatures", "\u{f050f}", hottest ? `Peak ${hottest}°C` : "No sensor readings", "heat thermal sensors", temps, hottest ? hottest / 100 : -1, Monitor.heat(hottest), {
                preview: hottest ? `${hottest}°C` : "", attention: hottest >= 90 ? 80 : 0
            });
            const fans = Monitor.fans.map((rpm, i) => row(`Fan reading ${i + 1}`, `${rpm} rpm`));
            add("fans", "Fans", "\u{f0210}", fans.length ? `${Monitor.fans.join(", ")} rpm` : "No active fan readings", "cooling rpm", fans, -1, Theme.accent, {preview: fans.length ? `${Math.max(...Monitor.fans)} rpm` : ""});

            const power = Monitor.power;
            const draw = power.watts > 0 ? `${power.watts.toFixed(1)} W` : "No wattage reported";
            const powerRows = power.battery ? [row("Battery power", draw), row("Status", power.status || "Unknown"), row("AC connected", power.ac ? "Yes" : "No")] : [];
            add("power", "Power draw", "\u{f140b}", [draw, power.status].filter(Boolean).join(" · "), "watts energy", powerRows, -1, Theme.accent, {preview: power.watts > 0 ? draw : ""});
            const boot = new Date(Date.now() - Monitor.uptime * 1000);
            add("uptime", "Uptime", "\u{f0150}", Monitor.uptimeText, "boot running since", [row("Running for", Monitor.uptimeText), row("Started at", Qt.formatDateTime(boot, "ddd, d MMM yyyy HH:mm"))], -1, Theme.accent, {preview: Monitor.uptimeText});
        }

        const updates = Updates.known ? [
            row("Official repositories", String(Updates.repo)),
            row("AUR", String(Updates.aur)),
            row("Cache age at last probe", Updates.age < 60 ? "Less than a minute" : duration(Updates.age))
        ] : [];
        updates.push({ label: "Refresh updates", value: "Check cache", action: "refresh" });
        add("updates", "Updates", "\u{f06b0}", Updates.summary || "No update count available", "packages pacman aur upgrade", updates, -1, Theme.accent, {preview: Updates.known && Updates.total > 0 ? String(Updates.total) : ""});
        return found;
    }

    function chargeRows(charge): var {
        if (!charge.supported) return [{label: "Charge limit", value: "Unavailable on this system"}];
        return charge.presets.map(limit => ({
            action: "charge", limit, label: limit === 100 ? "Full" : `${limit}%`, icon: "󰂄",
            value: `Charge limit ${limit}%`, active: limit === charge.limit, writable: charge.writable,
            title: `CHARGE LIMIT  ·  ${charge.limit}%${charge.writable ? "" : "  ·  READ-ONLY"}`
        }));
    }

    function duration(seconds: real): string {
        if (!seconds || seconds <= 0)
            return "";
        const h = Math.floor(seconds / 3600);
        const m = Math.floor((seconds % 3600) / 60);
        return h > 0 ? `${h}h ${m}m` : `${m}m`;
    }

    function results(query: string): var {
        const q = query.trim().toLowerCase();
        return entries.filter(e => !q || e.name.toLowerCase().includes(q));
    }
}
