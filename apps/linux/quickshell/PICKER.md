# Super+Space: what the picker reaches

Source audit at `48e3ef9`, including local AirPods work noted below. **Extend the command palette, not the grid launcher.** [Hyprland](../hypr/templates/hyprland.lua) binds Super+Space to `quickshell:palette`; [Palette.qml](config/palette/Palette.qml) opens it on the focused screen via [Panels](config/services/Panels.qml). Super+Q and Super+R instead open the [grid launcher](config/launcher/LauncherModel.qml): apps, themes, fonts, wallpapers and session actions.

## What already works

| Reach from Super+Space | Examples and source |
| --- | --- |
| Search directly | Launch [apps and desktop actions](config/providers/AppProvider.qml); find and focus open windows through [Workspaces](config/palette/WorkspacePage.qml); apply themes, fonts and wallpapers; lock, suspend or end the [session](config/providers/SessionProvider.qml). Both pickers share those appearance and session providers. |
| Run a shell action | The [commands](config/providers/CommandProvider.qml) include keep-awake, DND, night light, Zen, appearance changes, screenshots and recording. [Custom executables](config/providers/ScriptProvider.qml) come from the shell config’s `commands/` directory when present. |
| Inspect or change live state | [Controls](config/providers/ControlProvider.qml) offer Wi-Fi/Bluetooth/VPN toggles, paired-device connections, recent VPN locations, output selection and speaker/mic mute. [Media](config/providers/MediaProvider.qml) has transport controls. [System](config/providers/SystemProvider.qml) has battery, CPU/GPU, memory, disk, network and more, including detail rows and a handoff to the system monitor. |
| Ask or enter a scope | [Calculator](config/providers/CalcProvider.qml) answers arithmetic/conversions inline; type `=` to enter the labeled Calculator scope for any expression; [web](config/providers/WebProvider.qml) offers a URL/search fallback. Prefixes select [files `/`](config/providers/FileProvider.qml), [clipboard `;`](config/providers/ClipboardProvider.qml), [symbols `:`](config/providers/SymbolProvider.qml) or [shell commands `!`](config/providers/RunProvider.qml). Availability depends on the backing tools. |

[PaletteModel](config/palette/PaletteModel.qml) searches titles, keywords and subtitles, ranks by match and usage, and supports pins. [PaletteView](config/palette/PaletteView.qml) uses Enter for the default action and Tab for alternatives. **Details are not an index:** children are inserted only after expanding a ranked parent, up to five. Searching a Bluetooth device or output by name is not equivalent to searching a top-level entry.

## Historical gaps at the baseline

| In the shell, but missing or partial in the baseline palette | Where it already works |
| --- | --- |
| Adjust speaker volume or brightness; select mic input; adjust/mute individual app streams | [Levels](config/controls/Levels.qml), [Audio picker](config/controls/AudioPicker.qml). Selecting a sound output and muting the default mic already work in the palette. |
| Choose a power profile or charge ceiling; copy a full-screen screenshot | [Profiles](config/controls/Profiles.qml), [charge presets](config/controls/ChargeLimit.qml), [Capture](config/controls/Capture.qml). Reading the charge limit or copying a *region* is not the same action. |
| Join a Wi-Fi network (including passwords/retries), pair a new Bluetooth device, or use a tray item's nested menu | [Wi-Fi picker](config/controls/WifiPicker.qml), [Bluetooth picker](config/controls/BluetoothPicker.qml), [tray menu](config/controls/TrayMenu.qml). These workflows need more than an on/off switch. |
| Reach dashboard notifications/weather, the agent conversation, or numbered workspaces by name | [Dashboard](config/drawer/Dashboard.qml), [Agent tab](config/agent/AgentPage.qml), [workspace strip](config/bar/Workspaces.qml). DND, system stats and window focus are already searchable; they don't open those other destinations. |

**Local-only at audit time:** the edited [volume button](config/bar/Volume.qml) shows an AirPods popout for a recognized default Bluetooth output. `config/bar/AirPodsPopout.qml` displays component batteries and supported noise modes; `config/services/AirPods.qml` talks to `config/scripts/airpods.py`. Those three files were untracked. Don't make the committed palette depend on them until the companion files ship together.

## Implemented in the Zen palette

- `?` or `Ask` opens a one-question [Claude prompt](config/providers/AskProvider.qml). Submit explicitly; ordinary searches never contact Claude. Enter on the answer copies it; Esc cancels and clears the page. Requires a signed-in Claude Code CLI supporting `--safe-mode`. Ask does not enable tools, attach desktop data or save an Agent session.
- A thin accent glides along the Ask header while Claude is answering, under an individual Wi-Fi or Bluetooth row while its connection changes, and under the Bluetooth pairing heading during discovery or pairing. Passwords, code prompts, errors and completed operations stay still. With reduced motion enabled, a static accent line replaces the glide.
- `Copy screen to clipboard` captures the whole desktop directly. To wipe saved clipboard history, search `Clear clipboard history` or use **Clear history…** (`Ctrl+Delete`) inside `;`. The confirmation defaults to Cancel. Wiping does not replace the current clipboard.
- `Notifications` (`inbox`) shows the waiting count and opens a filterable [inbox](config/palette/NotificationsPage.qml). Enter invokes the first action if one exists. Dismiss one or confirm **Clear all…** on the unfiltered list. This works without showing the drawer.

- Home shows `Theme`, `Wallpaper` and `Font`, never individual catalog entries. Each page scrolls vertically in the original provider order, including mono/text font pairs. Filtering preserves that order; usage and pins do not reorder the grids. Theme opens on night previews; Tab switches to the matching light/night variant, keeping the filter. The check is the current choice; the border is the selection. Enter applies; Esc returns to Home with empty input. Random theme/wallpaper commands have been removed from the palette.
- `Processes` lists process groups by CPU or RAM. `CPU` shows model, load and logical-core meters. `Network` shows default-route history and per-interface and attributable process traffic. All are read-only, filterable pages. Detail sampling speeds up while they are visible; the full process list is only requested on `Processes`.
- Other system entries open a vertical [readings page](config/palette/SystemDetailPage.qml): battery, memory, each GPU, disk, temperatures, fans, power draw, uptime and package updates, as available. Enter copies the selected reading or runs its explicit update check.
- `Wi-Fi`, `Bluetooth` and `VPN` open [connection settings](config/palette/SettingsPage.qml), not toggles. `Input` and `Output` are separate device pickers, each with its own level and mute control. Filter and select settings inside the page; secured Wi-Fi uses a separate masked editor. In Bluetooth, `Pair new device…` starts a 30-second scan and shows nearby devices. Select one to pair; progress, code comparisons and masked PIN/passkey prompts stay in the palette. Esc cancels and returns to Bluetooth; the drawer still uses Blueman.
- `Power profile` and `Battery` show the supported power modes together. The tint and “Active” label mark the current mode; the outline marks keyboard focus. Use ←/→ or `Ctrl H/L` to move along the selector. On supported laptops, Battery adds a `Charge limit` strip (60%, 80%, 90%, Full). ↑/↓ or `Ctrl J/K` moves between strips and readings, remembering the horizontal position in each. Unwritable limits are read-only; unsupported hardware has no preset buttons. Enter or a click applies the selected mode; browsing never changes it. Battery level, status and remaining time appear only in the live summary, not again as detail rows.
- `Now Playing` previews the playing track beside its name. Open it for title, artist, artwork and playback controls. ←/→ chooses an available control, ↑/↓ moves between playback and player rows, and Enter applies. Filter by player, artist or track; choosing a player does not start it. The direct play/pause and skip commands are still available.
- `Display` (`brightness`, `monitors`) lists backlight level, Night Light and available monitor modes. On brightness, ←/→ drafts a 5-point change; Enter or **Apply** commits it. Browsing away discards the draft. Monitor rows are read-only, and unsupported controls cannot write.
- `System Tray` (`tray`) searches applications by name or ID. Enter opens the selected menu, or activates an app with no menu. Alt+Enter or right-click requests the alternate action on a menu-less app that supports one. Inside a menu, filter the current level and press Enter on a submenu or enabled action; Esc backs up one level. Browsing never invokes an app or opens a drawer.
- `Date & Calendar` (`date`, `time`, `clock`, `calendar` or `weather`) shows local time, today’s weather and a month grid. Arrows or `Ctrl H/J/K/L` move by day/week, `PgUp/PgDn` changes month, and `Home` returns to today. Click a day or type `YYYY-MM-DD` and press Enter to jump. The weather stays on today while browsing other dates.
- `Workspaces` groups live windows into workspace rows. Search by program (desktop name or app ID/class), window title, or workspace name/number. Use `Ctrl J/K` between workspaces, `Ctrl H/L` between matching windows, and Enter or a window click to focus that exact window, even on another workspace. Empty rows switch to the workspace itself. Browsing does not switch workspaces, and individual windows are not repeated on Home.
- In Clipboard (`;`), Tab → `Save as note` opens the full selected text in Notes. It uses the history entry, not the current system clipboard or its shortened preview. Images do not offer this action.
- `Notes` opens a list. Use ↑/↓ or `Ctrl J/K`, then Enter to edit. Typing starts a new note immediately; its first line is the list title. Blank or whitespace-only notes aren’t kept. `Ctrl+D` deletes the selected note; `Ctrl+Z` in the list undoes that deletion. New notes start in Insert mode, existing notes open in Normal. Esc goes Insert/Visual → Normal → empty Home. Backspace in Normal returns to the note list. Notes live in `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/palette-notes.json`; an existing `palette-notes.txt` is imported once. Note contents never become launcher queries or history.
- Use arrows or `Ctrl H/J/K/L`. On Processes, left/right switches the sort; on an audio level, it adjusts volume. On a long table, up/down scrolls through the rows.

### Context on Home

Readings sit next to the name: `Battery (14%)`, `CPU (96%)`, `Temperatures (72°C)`. Other system pages show memory and disk use, GPU load, fan RPM, process count, network rates, wattage, profile, uptime or pending update count. Wi-Fi and Bluetooth show connected names, VPN shows the connected city or a service failure, and Input/Output show mute or volume. Idle radios have no suffix. Previews use existing services without scanning or speeding up polling.

On **empty Home only**, `Now Playing` leads while any player is playing, even if a different, paused player was previously chosen. When playback stops or pauses, normal ranking resumes. Other attention-worthy entries rise above ordinary pins and usage: battery <15%, temperature ≥90°C, root disk ≥95% used, memory ≥90%, CPU ≥90%, a throttled GPU or ≥95% GPU use, a connected Bluetooth accessory below 15%, or a down Mullvad daemon. Muted audio, disabled radios and a disconnected VPN never raise a page. Searching keeps the normal ranking. Once you move the selection, a new warning doesn’t change which item Enter opens.

### Notes editor keys

Normal and Visual use a block cursor; Insert uses a thin caret. Both shapes follow the theme accent.

| In Normal mode | Keys |
| --- | --- |
| Start typing | `i` / `a` before / after the cursor; `I` / `A` at first nonblank / end of line; `o` / `O` on a new line below / above |
| Move | `h/j/k/l` or arrows, `w/e/b` by word, `0` / `$` to line edges, `gg` / `G` to first / last line |
| Select | `v` by character; `V` by line. Extend with motions; `o` swaps the moving end. `ggVG` or `Ctrl+A` selects the whole note. |
| Select a whole unit | `viw` word, `viW` non-space word, `vip` paragraph, `vi"` inside quotes, `va(` around parentheses. `i` means inside; `a` includes surrounding space or delimiters. |
| Act on the selection | `y` copies, `d` deletes, `c` starts a replacement. The same units work directly: `diw`, `yi"`, `ci(`. `p` puts the last copied/deleted text; `u` undoes an edit. |

## Design direction: use the palette as the shell in Zen mode

1. Keep category pages and direct actions in the same window. Esc goes back; Esc at the top dismisses. The [theme provider](config/providers/ThemeProvider.qml) is shared with the original grid launcher.
2. Keep one-step verbs distinct from category pages. For richer interactions, reuse the existing controls as the [Wi-Fi page](config/controls/WifiPicker.qml) does. Keep passwords out of command input and history.
3. Test the defining flow with Zen on: `theme` → Theme → filter → apply, plus cancellation/back and keeping catalog entries off Home. Verify that navigation never shows the frame, drawer, or grid and never toggles Zen. Reuse the [offscreen tests](tests/palette.qml); verify focus return on a live session.

Run `bash apps/linux/quickshell/tests/run.sh` from the repo root for the [fixture checks](tests/run.sh). Pairing uses a private D-Bus service and a simulated device, never real hardware; Notes uses disposable local state.
