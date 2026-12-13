import QtQuick
import QtTest
import Quickshell
import Quickshell.Services.UPower
import qs.style
import qs.launcher
import qs.palette
import qs.providers
import qs.services

ShellRoot {
    id: root

    property int at: -1
    property int failed: 0
    property int waits: 0
    property string focusCommand: ""

    TestEvent { id: keys }

    function check(value: bool, message: string): void {
        if (value)
            return;
        failed++;
        console.log(`FAIL: ${message}`);
    }

    function first(): var {
        return search.results[0] ?? ({});
    }

    readonly property var steps: [
        () => {
            check(launcher.modes.map(m => m.id).join() === "apps,themes,fonts,wallpapers,session", "launcher keeps its five modes");
            launcher.mode = "session";
            check(launcher.results.length === 6, "launcher lists six session actions");
            check(!launcher.activate({
                kind: "blank"
            }), "launcher ignores grid padding");
            launcher.mode = "themes";
            launcher.query = "light";
            check(launcher.results.length === 2 && launcher.results[0].base === "kanagawa", "launcher filters themes by substring");
            view.input.text = "kana";
        },
        () => {
            const catalogs = [ThemeProvider, FontProvider, WallpaperProvider];
            check(!search.candidates.some(e => catalogs.includes(e.provider) && !e.opens), "Home never indexes individual appearance entries");
            check(!search.results.some(e => e.provider === ThemeProvider), "a theme-name search cannot apply a theme from Home");
            check(search.results[search.results.length - 1].provider === WebProvider, "web search is the last result");
            if (!Panels.hidden) Panels.toggleZen();
            Panels.togglePalette();
            view.input.forceActiveFocus();
            search.usage = { "themes:nord": { n: 50, t: Date.now() } };
            check(!search.candidates.some(e => ["Random theme", "Random wallpaper", "Browse fonts", "Browse wallpapers"].includes(e.title)), "obsolete actions are gone");
            view.input.text = "theme";
            check(first().title === "Theme" && first().opens === ThemeProvider && first().key === "commands:Browse themes", "theme finds the page first and keeps the old pin key");
            const row = view.resultView.currentItem;
            const glyph = row?.children.find(c => c.visible && c.text === first().glyph);
            const caption = row?.children.find(c => c.visible && c.textFormat === Text.StyledText);
            check(!!glyph && !!caption && caption.x >= glyph.x + glyph.width && caption.width > 0, "Home leaves space between the page icon and its label");
            if (first().opens === ThemeProvider) keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
        },
        () => {
            check(search.gridPage && search.scope === ThemeProvider && view.input.text === "", "Enter opens a clean Themes page");
            check(Panels.hidden && Panels.palette && !Panels.anyOpen, "browsing stays in the palette in Zen");
            check(view.resultView.count === 4 && view.resultView.flow === GridView.FlowLeftToRight, "theme grid scrolls vertically");
            check(!view.actions.some(a => a.label.includes("Pin")), "private catalog items cannot be pinned to Home");
            check(view.results.map(e => e.item.name).join() === ThemeProvider.results("").filter(i => !i.light).map(i => i.name).join(), "night grid keeps original order");
            check(!view.lightThemes && view.current?.title === "Kanagawa" && !view.current?.item.current, "Theme starts on night even when the active variant is light");
            keys.keyClick(Qt.Key_Right, Qt.NoModifier, 0);
            check(view.current?.title === "Ayu", "Right moves one tile");
            keys.keyClick(Qt.Key_H, Qt.ControlModifier, 0);
            check(view.current?.title === "Kanagawa", "Ctrl+H moves left");
            keys.keyClick(Qt.Key_J, Qt.ControlModifier, 0);
            check(view.current?.title === "Nord", "Ctrl+J moves down");
            keys.keyClick(Qt.Key_K, Qt.ControlModifier, 0);
            check(view.current?.title === "Kanagawa", "Ctrl+K moves up");
            keys.keyClick(Qt.Key_L, Qt.ControlModifier, 0);
            check(view.current?.title === "Ayu" && !view.input.text, "Ctrl+L moves right without typing");
            keys.keyClick(Qt.Key_Tab, Qt.NoModifier, 0);
            check(view.lightThemes && !view.acting && view.current?.title === "Ayu Light", "Tab selects the matching light variant without opening actions");
            view.input.text = "kana";
            check(view.resultView.count === 1 && view.current?.item.current, "current light variant is marked");
            keys.keyClick(Qt.Key_Tab, Qt.NoModifier, 0);
            check(view.current?.title === "Kanagawa" && view.input.text === "kana", "Tab returns to night without clearing the filter");
            keys.keyClick(Qt.Key_Tab, Qt.NoModifier, 0);
            keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
            check(!search.scope && view.input.text === "" && !search.query && Panels.palette, "Escape returns from a filtered grid to empty Home");
            keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
            check(Panels.hidden && !Panels.palette, "Escape from home dismisses without leaving Zen");
            Panels.togglePalette();
            view.input.text = "themes";
            if (first().opens === ThemeProvider) keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
            check(!view.lightThemes, "reopening Theme always starts on night");
            view.input.text = "ayu";
            keys.keyClick(Qt.Key_Tab, Qt.NoModifier, 0);
            if (search.gridPage && view.current?.title === "Ayu Light" && Dotfiles.repo === Quickshell.shellDir)
                keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
            check(Panels.hidden && !Panels.palette && !Panels.anyOpen, "applying the selected tile dismisses only the palette");
            search.scope = null;
            Panels.togglePalette();
            for (const [command, provider] of [["Wallpaper", WallpaperProvider], ["Font", FontProvider]]) {
                view.input.text = command.toLowerCase();
                check(first().opens === provider && first().title === command, `${command} is a singular page command`);
                if (first().opens !== provider) continue;
                view.accept();
                launcher.mode = provider.id;
                launcher.query = "";
                check(search.results.map(e => e.item.name).join() === launcher.results.map(i => i.name).join(), `${command} keeps all original entries, order and spacers`);
                if (provider === FontProvider) {
                    view.input.text = "book";
                    check(view.current?.item.kind === "text-font", "a text-only font match skips the mono spacer");
                }
                keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
            }
            view.input.text = "do not";
        },
        () => {
            const before = Notifs.dnd;
            check(first().title === "Do not disturb" && first().tag === (before ? "On" : "Off"), "toggle shows its state");
            check(view.actions[0].stay === true, "toggle keeps the palette open");
            view.accept();
            check(Notifs.dnd !== before && first().tag === (before ? "Off" : "On"), "Enter flips the toggle and the row follows");
            Notifs.dnd = before;
            view.input.text = "";
            const zen = search.candidates.find(c => c.key === "commands:Zen mode");
            search.run(zen, search.pinAction(zen));
        },
        () => {
            const pinned = search.results.find(e => !e.attention);
            check(pinned?.key === "commands:Zen mode" && pinned.tag === "Pinned", "pins lead ordinary suggestions after any live warnings");
            const zen = search.candidates.find(c => c.key === "commands:Zen mode");
            search.run(zen, search.pinAction(zen));
            check(search.pins.length === 0, "unpinning clears the pin");
            view.input.text = ":";
        },
        () => {
            check(search.scope === SymbolProvider, "colon opens the symbol scope");
            check(SymbolProvider.entries.length > 1000, "the symbol list loaded");
            view.input.text = "rocket";
        },
        () => {
            check(first().title === "rocket", `symbol search finds the rocket, got ${first().title}`);
            search.scope = null;
            view.input.text = "/";
        },
        () => {
            check(!FileProvider.enabled || search.scope === FileProvider, "slash opens the file scope");
            search.scope = null;
            view.input.text = "!";
        },
        () => {
            check(search.scope === RunProvider, "bang opens the run scope");
            view.input.text = "printf 'one\\ntwo\\n'; echo three >&2; exit 3";
        },
        () => view.accept(),
        () => {
            check(view.runner === RunProvider, "running a command shows the output pane");
            check(RunProvider.text === "one\ntwo\nthree" && RunProvider.code === 3, `output and exit code are captured, got ${JSON.stringify(RunProvider.text)} ${RunProvider.code}`);
            check(RunProvider.history[0].startsWith("printf"), "the command is remembered");
            view.input.text = "";
        },
        () => {
            check(view.runner === null && first().tag === "History", "editing leaves the output and history is offered");
            search.scope = null;
            view.input.text = "6 * 7";
        },
        () => {
            check(!CalcProvider.enabled || (!search.scope && first().card && first().title === "42"), `calculator answers inline, got ${first().title}`);
            if (CalcProvider.enabled) {
                view.input.text = "";
                keys.keyClick(Qt.Key_Equal, Qt.NoModifier, 0);
                check(search.scope?.label === "Calculator" && !view.input.text && !search.results.length, "equals opens an empty, labeled Calculator scope");
                keys.keyClick(Qt.Key_Backspace, Qt.NoModifier, 0);
                check(!search.scope && !view.input.text, "Backspace exits the empty Calculator");
                view.input.text = "=sqrt(81)";
                check(search.scope === CalcProvider && view.input.text === "sqrt(81)", "pasting a prefixed expression keeps its text");
            }
        },
        () => {
            if (CalcProvider.enabled) {
                check(search.results.length === 1 && first().provider === CalcProvider && first().title === "9", "explicit Calculator evaluates functions without unrelated results");
                keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                check(!search.scope && !search.query, "Escape from Calculator returns to empty Home");
            }
            // A very long description must elide in its own colour, not the highlighted title's.
            search.scope = {id: "fixture", label: "Fixture", tag: "Test", glyph: "!", results: () => [{name: "Fixture title", preview: "<b>A&B</b>", sub: "Long description ".repeat(80)}]};
            view.input.text = "fix";
        },
        () => {
            const row = view.resultView.currentItem;
            const title = row?.children.find(c => c.visible && c.textFormat === Text.StyledText);
            const desc = row?.children.find(c => c.visible && c.text === first().sub);
            check(title?.text.endsWith(" (&lt;b&gt;A&amp;B&lt;/b&gt;)"), "device names in the title suffix are escaped, not markup");
            check(!!title && title.text.includes("<font") && !!desc && desc.truncated && desc.color.toString() === Theme.muted.toString() && desc.textFormat === Text.PlainText, "a truncated result keeps a muted ellipsis and separate match highlighting");
            search.scope = null;
            view.input.text = "Notes";
            check(first().opens?.notes === true, "Home offers the Notes page");
            if (first().opens?.notes) keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
        },
        () => {
            check(view.notesPage && !view.pageItem?.editing && !view.input.activeFocus, "Notes begins on its list, not the editor or Home search");
            keys.keyClick(Qt.Key_J, Qt.ControlModifier, 0);
            check(!view.pageItem?.editing, "Ctrl+J in the list is navigation, not capture");
            keys.keyClick(Qt.Key_X, Qt.NoModifier, 0);
            const editor = view.Window.window.activeFocusItem;
            check(view.pageItem?.editing && editor?.text === "x" && !search.query && !view.input.text, "typing from the list starts a note without losing the first key");
            keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
            check(view.notesPage && view.pageItem?.editing && view.pageItem.hint.includes("NORMAL"), "Escape enters Normal mode without leaving the note");
            keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
            check(!view.pageItem && !search.scope && view.input.activeFocus && !view.input.text && Panels.palette, "Escape from Normal exits Notes to empty Home");
            view.input.text = "Workspaces";
            check(first().opens?.workspaces && !search.providers.some(p => p.id === "windows"), "Home offers Workspaces instead of individual Window entries");
            if (first().opens?.workspaces) view.accept();
        },
        () => {
            check(view.workspacePage && view.pageItem && !Monitor.palettePage && !Panels.anyOpen, "Workspaces opens in Zen without a drawer or system sampling");
            if (view.workspacePage) {
                const window = address => ({address, title: "same title", lastIpcObject: {class: "org.test.FixtureEditor"}, wayland: null});
                view.pageItem.workspaces = [{id: 2, name: "2", toplevels: {values: [window("aa"), window("bb")]}}];
                view.input.text = "fixtureeditor";
                keys.keyClick(Qt.Key_L, Qt.ControlModifier, 0);
                check(view.pageItem.selected?.windows.length === 2 && view.pageItem.column === 1 && !root.focusCommand && Panels.palette, "program search and horizontal selection leave focus unchanged");
                keys.keyClick(Qt.Key_Return, Qt.NoModifier, 0);
                check(root.focusCommand === 'hl.dsp.focus({ window = "address:0xbb" })' && !Panels.palette, "Enter requests the selected window by address without a Wayland handle");
                Panels.togglePalette();
                search.scope = null;
            }
            for (const [query, page] of [["brightness", "display"], ["tray", "tray"]]) {
                view.input.text = query;
                check(first().opens?.page === page, `${query} finds the inline page`);
                view.accept();
                check(view.pageItem && view.toolPage === page && !Panels.anyOpen && !Monitor.palettePage, `${page} stays inside the Zen palette`);
                view.input.text = "no-such-item";
                check(!view.pageItem.rows.length, `${page} filters inside the page`);
                keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                check(!search.scope && !view.input.text, `${page} returns to empty Home`);
            }
            view.input.text = "memory";
        },
        () => {
            const all = SystemProvider.entries;
            const profile = all.find(e => e.opens.id === "power-profile");
            check(profile?.readings.length === (PowerProfiles.hasPerformanceProfile ? 3 : 2) && profile.readings.every(r => r.action === "profile") && profile.readings.some(r => r.profile === PowerProfiles.profile), "Power profile offers supported choices and the active mode");
            const battery = all.find(e => e.opens.id === "battery");
            check(!battery || (battery.readings.some(r => r.action === "profile") && !battery.readings.some(r => ["Battery level", "Status", "Time left", "Until full"].includes(r.label))), "Battery omits duplicate live readings");
            check(all.length > 3 && all.every(e => e.opens?.monitor), "every system command opens a page");
            for (const {name: command, opens} of all) {
                view.input.text = command;
                check(first().title === command && first().opens?.monitor, `${command} is an inline app`);
                if (!first().opens?.monitor) continue;
                view.accept();
                check(view.pageItem !== null && Monitor.palettePage === opens.monitor && Panels.hidden && !Panels.anyOpen, `${command} loads without opening shell panels`);
                if (opens.monitor === "system-detail")
                    check(view.pageItem?.entry?.opens.id === opens.id, `${command} resolves the matching live readings`);
                if (opens.id === "power-profile") {
                    const before = PowerProfiles.profile;
                    const firstMode = view.pageItem.selected.profile;
                    keys.keyClick(Qt.Key_L, Qt.ControlModifier, 0);
                    const chosen = view.pageItem.selected.profile;
                    check(chosen !== firstMode, "Ctrl+L moves focus along the profile selector");
                    keys.keyClick(Qt.Key_K, Qt.ControlModifier, 0);
                    keys.keyClick(Qt.Key_J, Qt.ControlModifier, 0);
                    check(view.pageItem.selected.profile === chosen, "vertical movement stays put on a profile-only page");
                    // Supply two battery readings even on the private bus with no UPower device.
                    view.pageItem.entry = {readings: [...view.pageItem.profiles, {label: "Draw", value: "2 W"}, {label: "Health", value: "99%"}]};
                    keys.keyClick(Qt.Key_J, Qt.ControlModifier, 0);
                    check(view.pageItem.selected.label === "Draw", "Ctrl+J skips the remaining profiles and enters the readings");
                    keys.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                    check(view.pageItem.selected.label === "Health", "Down moves to the next reading");
                    keys.keyClick(Qt.Key_Up, Qt.NoModifier, 0);
                    keys.keyClick(Qt.Key_K, Qt.ControlModifier, 0);
                    check(view.pageItem.selected.profile === chosen, "Ctrl+K returns to the same column of the profile strip");
                    keys.keyClick(Qt.Key_Left, Qt.NoModifier, 0);
                    check(view.pageItem.selected.profile === firstMode && before === PowerProfiles.profile, "Left returns focus without applying a profile");
                }
                view.input.text = "no-matching-entry";
                keys.keyClick(Qt.Key_J, Qt.ControlModifier, 0);
                keys.keyClick(Qt.Key_H, Qt.ControlModifier, 0);
                keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                check(!view.pageItem && !view.input.text && !search.query && !Monitor.palettePage, `${command} releases detail sampling and clears search`);
            }
            check(!ControlProvider.entries.some(e => e.title === "Audio"), "audio has no combined command");
            for (const id of ["wifi", "bluetooth", "vpn", "input", "output"]) {
                view.input.text = id;
                check(first().opens?.settings === id && view.actions[0]?.label === "Open", `${id} opens settings instead of toggling the device`);
                if (first().opens?.settings !== id) continue;
                view.accept();
                check(view.pageItem?.page === id && !Monitor.palettePage && Panels.hidden && !Panels.anyOpen, `${id} is a settings page in Zen, not a drawer`);
                if (id === "input" || id === "output") {
                    const labels = view.pageItem.rows.map(r => r.label ?? r.parent.label ?? "");
                    check(!labels.includes(id === "input" ? "Output volume" : "Microphone input volume"), "audio levels belong to their own page");
                }
                view.input.text = "no matches here";
                keys.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
                check(!view.pageItem?.current, "no matching setting is actionable");
                keys.keyClick(Qt.Key_Escape, Qt.NoModifier, 0);
                check(!view.pageItem && !search.scope && !view.input.text, "Esc unloads settings and clears search");
            }
            view.input.text = "Processes";
            if (first().opens?.monitor === "processes") view.accept();
        },
        () => {
            if (!Monitor.processes.length && root.waits++ < 5) {
                root.at--;
                return;
            }
            check(Monitor.processes.length > 0 && Monitor.processes.reduce((sum, p) => sum + p.count, 0) === Monitor.count, "Processes requests all name groups from the live sampler");
            keys.keyClick(Qt.Key_L, Qt.ControlModifier, 0);
            check(view.pageItem?.sortByRam === true, "Ctrl+L switches the process ranking");
            view.visible = false;
            check(!view.pageItem && Monitor.sampling === "closed" && !Monitor.processes.length, "hiding the palette unloads the app and releases full process data");
            console.log(root.failed ? `FAIL: ${root.failed} palette checks failed` : "PASS: palette search, scopes, toggles, pins, and command output");
            Qt.quit();
        }
    ]

    LauncherModel {
        id: launcher
    }

    PaletteModel {
        id: search
    }

    FloatingWindow {
        visible: true
        implicitWidth: 700
        implicitHeight: 520

        PaletteView {
            id: view

            model: search
            onDismissed: Panels.palette = false
            onWorkspaceFocusRequested: command => { Panels.palette = false; root.focusCommand = command; }
            onActivated: (entry, action) => {
                if (!action.stay) Panels.palette = false;
                search.run(entry, action);
            }
        }
    }

    Timer {
        id: tick

        interval: 450
        repeat: true
        onTriggered: {
            root.at++;
            if (root.at < root.steps.length)
                root.steps[root.at]();
        }
    }

    Timer {
        interval: 2600
        running: true
        onTriggered: {
            Dotfiles.repo = Quickshell.shellDir;
            Dotfiles.themes = ["kanagawa", "kanagawa-light", "ayu", "ayu-light", "gruvbox", "nord"].map(name => ({ name }));
            Dotfiles.wallpapers = Array.from({length: 205}, (_, i) => ({name: `${205-i}.png`, label: `Picture ${205-i}`, thumb: ""}));
            Dotfiles.fonts = [{name: "Mono A"}, {name: "Mono B"}];
            Dotfiles.textFonts = [{name: "Book", family: "Book"}];
            tick.start();
        }
    }
}
