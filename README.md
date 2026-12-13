# dotfiles

My configs for Linux (Hyprland) and macOS (AeroSpace), with one theme system
that recolors everything at once.

![Desktop](screenshots/desktop.png)

<table>
  <tr>
    <td width="50%"><img src="screenshots/terminal.png" alt="Terminal"><br><sub>Ghostty over the blurred wallpaper</sub></td>
    <td width="50%"><img src="screenshots/theme-picker.png" alt="Theme picker"><br><sub>Launcher, themes tab</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="screenshots/dashboard.png" alt="Dashboard"><br><sub>Drawer: dashboard</sub></td>
    <td width="50%"><img src="screenshots/control-center.png" alt="Control centre"><br><sub>Control centre</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="screenshots/agent.png" alt="Agent"><br><sub>Control centre, agent tab</sub></td>
    <td width="50%"><img src="screenshots/lock.png" alt="Lock screen"><br><sub>Lock screen</sub></td>
  </tr>
</table>

## Install

On a new machine, one command does everything:

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/zenodea/dotfiles/main/bootstrap.sh)"
```

`bootstrap.sh` installs Apple's command-line tools on macOS, clones the repo
into `~/Github/dotfiles` (set `DOTFILES_DIR` to change that), installs the
packages, runs `install.sh`, and makes fish the login shell (set
`LOGIN_SHELL` to another shell, or to an empty string to skip). Fish sets up
`PATH` and hands every interactive session to nushell, so terminals open in nu
while scripts and remote commands still get a normal shell. On macOS it
ends with a short list of permissions only you can grant in System Settings.
It's safe to rerun.

The same steps by hand:

```sh
git clone --recurse-submodules https://github.com/zenodea/dotfiles ~/Github/dotfiles
cd ~/Github/dotfiles
bin/install-packages   # optional: Arch, Fedora, Debian or Homebrew
./install.sh
```

On macOS the package list is `bin/packages/macos/Brewfile`, and
`dotfiles --doctor` reports anything from it that's missing.

`install-packages` picks the script for your OS from `bin/packages/`. You can
also run one of those directly. On Arch it asks before touching the AUR and
defaults to no, fetching the cursor theme, oh-my-zsh and Commit Mono from
upstream instead; pass `--aur` or `--no-aur` to skip the question.

`install.sh` symlinks the configs and the `dotfiles` command, checks out the
missing Neovim, wallpapers and Pi submodules, and renders the current theme. Any file
it would replace gets moved to `<file>.bak` first.

## Layout

```
apps/<general|mac|linux>/<name>/
    app.sh        how to render and reload the app
    templates/    themed config templates
    config/       static config, symlinked to ~/.config/<name>

home/<general|mac|linux>/    mirrors $HOME (.zshrc, scripts/, …)
skills/<name>/SKILL.md       agent skills, symlinked into Claude Code, Codex and pi
themes/<name>.sh             palettes
fonts/<name>.sh              mono fonts
fonts/text/<name>.sh         proportional fonts
bootstrap.sh                 one-command setup for a new machine
bin/                         dotfiles, switch-theme, install-packages
bin/packages/macos/Brewfile  everything macOS installs
lib/common.sh                helpers shared by bin/ and install.sh
lib/dotfiles/                the dotfiles command's subcommands
apps/general/nvim/config/    submodule: github.com/zenodea/nvim-config
wallpapers/                  submodule: github.com/zenodea/wallpapers
screenshots/                 images for this README
```

`general/` is used on both systems, `mac/` and `linux/` only on their own.
Apps without an `app.sh` (lazygit, yazi, aerospace) are only symlinked. Apps
without a `config/` (ghostty, fuzzel) are fully generated and written
straight to `~/.config`.

## Linux shell

The bar, launcher and panels are a [Quickshell](https://quickshell.org) config
in `apps/linux/quickshell/`. It replaced waybar and rofi. Both are still
installed and themed, and the `rofi-dotfiles` and `rofi-power` scripts in
`home/linux/scripts/` still work, but nothing starts them by default.

- **Frame**: bar along the top with workspaces, clock, volume, brightness,
  power profile, VPN, Wi-Fi, Bluetooth, media and battery. It hides for
  fullscreen windows.
- **Command palette** (`Super Space`): works in Zen mode. `Theme`, `Wallpaper`
  and `Font` open vertically scrolling preview grids in the original catalog
  order. A result can show a reading or connected device right next to its name:
  `Battery (14%)`, `CPU (96%)`, `Bluetooth (Headphones)`. Empty Home brings up
  pages that need attention, like low battery or a nearly full disk. Typing a
  search keeps the usual ranking. Each system entry opens a monitor page (e.g. `CPU`, `Processes`,
  `Memory`, `Disk`, `Network`). `Wi-Fi`, `Bluetooth` and `VPN` open connection
  settings. `Input` handles microphones; `Output` handles playback devices and
  app volume. `Battery` offers power profiles and charge limits on supported
  hardware. Each selector is one vertical stop; browse across with `Ctrl H/L`.
  `Now Playing` is first on empty Home while music or video is playing. Open it
  to pick a player or control playback. `Display` lets you preview a brightness
  change before applying it, toggle Night Light and inspect monitor modes.
  `?` opens Ask: Enter sends one question to Claude, Enter on the answer copies it,
  and Esc cancels. Ordinary searches are not sent. `=` opens Calculator.
  `Notifications` shows waiting messages and their actions without opening the drawer.
  `Copy screen to clipboard` captures the whole desktop; `Clear clipboard history`
  (also `Ctrl+Delete` in `;`) asks before erasing saved entries.
  `System Tray` opens app menus inline, even with the bar hidden. Alt+Enter or
  right-click invokes the alternate action of a menu-less app when supported.
  `Date & Calendar` shows local time, today’s weather and a browsable month.
  Use arrows to move by day/week, `PgUp/PgDn` to change month or `Home` for today.
  `Workspaces` groups open windows by workspace; type a program name or window
  title to filter, then press Enter or click a window to focus it. Individual
  windows aren’t repeated in Home search.
  Opening settings does not change device state. `Bluetooth` → `Pair new device…`
  shows discovery, pairing progress and confirmations in the palette. Bluetooth
  PINs and Wi-Fi passwords use masked fields, not search. `Notes` opens a list:
  use ↑/↓ or `Ctrl J/K` and Enter to edit, or just start typing to create a note.
  In the list, `Ctrl+D` deletes a note and `Ctrl+Z` restores it. Empty notes
  aren’t kept. New notes start in Insert mode; existing notes open in Normal
  mode with Vim motions. `viw` selects a word, `vip` a paragraph, `V` whole
  lines, and `ggVG` or `Ctrl+A` the whole note; `y` copies and `d` deletes
  the selection. `o`/`O` start typing on a new line below/above. The cursor
  uses the theme accent: a block in Normal and Visual, a thin caret in Insert.
  Esc goes from Insert to Normal, then exits Notes to Home. Backspace in Normal
  returns to the note list. From Clipboard (`;`), Tab → `Save as note` opens
  the selected text in Notes without pasting it. Home shows commands, not note contents.
  Inside a page, type to filter, move with arrows or `Ctrl H/J/K/L`, and press
  Esc for a clean Home search.
  Theme starts in night mode. Tab switches between night and light previews
  without changing your desktop. Enter applies the selected variant.
- **Launcher** (bottom): apps, themes, fonts, wallpapers and a session page.
- **Drawer** (left): dashboard (clock, weather, notifications, system stats,
  top processes, per-process network traffic) and an in-depth page (every
  core's load, clock and temperature, GPU engines and the apps using them,
  memory, power draw, fans, sensors, disk and interface throughput).
- **Control centre** (right): volume, brightness, Wi-Fi, Bluetooth, Mullvad,
  mic, power profile, charge limit, keep awake, night mode, screenshots and
  screen recording, plus a clipboard history tab.
- **Agent** (right, second tab): a Claude or Codex chat for the system, with
  saved sessions and tool approvals in the panel. `Ctrl P` attaches a
  screenshot, `Ctrl H` opens the session history (type to search, `Ctrl R`
  renames, `Ctrl D` deletes) and `Ctrl S` the settings: agent, model, effort,
  permissions, MCP servers and usage.
- **Lock screen**: the frame's sides close in over the desktop, then the clock,
  weather, battery and password field fade in. hypridle and the session page
  lock through it too.

| Key | |
|---|---|
| `Super Space` | command palette |
| `Super Q` / `Super R` | grid launcher |
| `Super T` / `Super F` / `Super W` | themes / fonts / wallpapers |
| `Super Shift P` | session |
| `Super D` | dashboard |
| `Super Shift D` | in-depth system page |
| `Super Shift V` | clipboard |
| `Super C` | control centre |
| `Super A` | agent |
| `Super O` / `Super Shift L` | lock |

The shell reads its colors from a JSON file the theme switch writes, so it
recolors without restarting.

## Themes

```sh
dotfiles --theme <name>     # switch theme (tab-completes)
dotfiles --pick             # pick with fzf
dotfiles --random
dotfiles --list
dotfiles --current
```

Switching re-renders every app's config from its templates and reloads the
apps that are running.

Themed apps: hyprland, hyprlock, quickshell, waybar, fuzzel, rofi, gtk, vifm,
Renux, Raycast, Rex, ghostty, tmux, herdr, pi, Claude Code,
Codex, lazygit, delta, nvim, zed, Firefox, Zen (macOS), Hermes, Obsidian,
and the wallpaper.

Themes (each has a `-light` version): ayu, bamboo, blueloco, catppuccin-mocha,
cobalt2, cyberdream, dracula, embark, everforest, flexoki, github, gruvbox,
gruvbox-material, horizon, kanagawa, melange, miasma, monaspace, monokai-pro,
mosel, night-owl, nightfox, nord, nordic, onedark, oxblood, oxocarbon,
prickly-pear, rose-pine, selenized, shades-of-purple, silkcircuit, silverpoint,
solarized-osaka, sonokai, synthwave-84, tokyo-night, witches-brew, zenbones.

Every theme, light halves included, has its own wallpaper; no two share one.

## Fonts

```sh
dotfiles --font <name>          # mono font
dotfiles --text-font <name>     # proportional font
dotfiles --font                 # list mono fonts
dotfiles --text-font            # list text fonts
```

Fonts are separate from themes. The current choice is stored in
`.current-font` and reapplied on every theme switch. A font file looks like
this:

```sh
FONT_MONO_FAMILY="Berkeley Mono"        # ghostty, zed editor, code
FONT_TEXT_FAMILY="IBM Plex Sans Text"   # zed UI, Obsidian
FONT_SIZE="14"                          # optional, terminal size
FONT_CELL_HEIGHT="10%"                  # optional, ghostty line height
FONT_CELL_WIDTH="0%"                    # optional, ghostty cell width
```

The mono font goes to ghostty (and so everything in the terminal), zed's
editor, Obsidian code blocks and Firefox's `monospace`. The text font goes to
zed's UI, Obsidian, Firefox's UI and its `sans-serif`.
`--text-font` swaps only the text font.

## Light / dark

```sh
dotfiles --auto on          # follow light/dark automatically
dotfiles --auto off
dotfiles --auto             # status
```

A theme counts as light or dark based on how bright its background is. That
also decides terminal opacity and zed's base theme. `gruvbox` is the dark
version and `gruvbox-light` the light one. `--auto on` follows whichever pair
the current theme belongs to.

To add a light version of a theme, add `themes/<name>-light.sh`. Nothing else
needs changing.

On macOS it follows the system appearance, so set Appearance to **Auto** in
System Settings. A launchd agent checks once a minute and only re-renders when
the mode changes. On Linux it goes by the clock: light from 07:00 to 19:00, set
by `DOTFILES_DAY_START` and `DOTFILES_DAY_END`, run by a systemd user timer.
`--auto on` installs the agent or timer and `--auto off` removes it.

If you pick a theme by hand while auto is on, your pick holds until the next
light/dark change. If that theme has a pair, auto switches to following it.

A light theme uses its dark version's `WALLPAPER` unless it sets its own.

`MUTED` (comments, placeholders, line numbers) is worked out from `FG` and
`BG`: it's the faintest color that still has 4.5:1 contrast against the
background. A theme can set `MUTED=` to use its own color instead.

On light themes, any text color under 4.5:1 against `BG` is darkened in Oklab
until it reads, keeping its hue, so every app gets legible accents without a
per-app fix. Ghostty also sets `minimum-contrast = 3` on light themes, which
catches the 24-bit colors that TUIs built for dark terminals send.

Auto mode never changes the macOS system appearance, because setting Light or
Dark by hand turns macOS's Auto off.

### Adding an app

Make `apps/<general|mac|linux>/<name>/` with an `app.sh`:

```sh
render() {                          # paths are relative to this app's dir
    generate config "$HOME/.config/ghostty/config"
}

reload() {                          # optional
    pgrep -x ghostty > /dev/null 2>&1 || return 0
    pkill -SIGUSR2 ghostty
    note "reloaded"
}
```

`generate <template> <dest>` reads from the app's `templates/`. `<dest>` is
either an absolute path or a path inside the app dir (like `config/…`) for
files that get symlinked. A `general/` app that reloads differently on each OS
can define `reload_mac` and `reload_linux`.

`switch-theme` runs each `app.sh` in its own subshell with the palette exported
(`$BG`, `$ACCENT`, `$ACCENT_RGB`, `$THEME_APPEARANCE`, …) and the helpers
`generate`, `copy`, `note`, `skip` and `have`. An app can have only a `reload`
(like `mac/appearance` or `linux/gtk`). If one app fails, it's reported and the
rest still run. `--no-reload` renders without reloading anything.

<<<<<<< Updated upstream
### Rex and Renux

[Rex](https://rex.superlogical.com) keeps its key bindings on the server, so
[`apps/general/rex/`](apps/general/rex/) links one `init.lua` to `~/.config/rex` on both
systems: the `C-a` prefix, splits, tabs, sessions and popups work the same in
Rex.app on the Mac and in Renux on Linux. A theme switch asks a running server
to read it again; `C-a r` does the same by hand.

The clients are themed apart. [`apps/mac/rex/`](apps/mac/rex/) imports a Ghostty theme file
into Rex.app. [`apps/linux/renux/`](apps/linux/renux/) writes the same kind of file to
`~/.config/renux/themes/dotfiles` and sets the theme, font and opacity in
Renux's `settings.ini`, touching only those keys. Renux watches both files, so
it recolors without a reload.

### Zen (macOS)
=======
### Zen
>>>>>>> Stashed changes

[`apps/general/zen/`](apps/general/zen/) generates browser-UI CSS in Zen's default profile.
Theme switches apply live: render copies a small autoconfig loader
([`loader/`](apps/general/zen/loader/)) into `Zen.app/Contents/Resources`, and it
reloads the stylesheet within half a second of a change. This modifies the app
bundle, so `codesign --verify` reports it as altered; Zen updates replace the
bundle, and the next render puts the loader back.

When the running Zen has no loader yet (first install, or right after an
update), changed colors load through a normal quit/reopen, with session
restoration enabled. A closed Zen stays closed; `--no-reload` writes the CSS
without restarting. Cancelled or stalled quits are never force-killed. macOS
may ask permission for Terminal to control Zen on the first restart.

On Linux, Zen is the official tarball unpacked to `~/.local/opt/zen` (override
with `ZEN_APP`); the loader goes into that folder and the profile is read from
`~/.config/zen`. `zen.widget.linux.transparency` makes the window translucent
so Hyprland blurs it. Linux has no polite way to ask Zen to quit, so when the
loader isn't running yet a theme change tells you to restart Zen instead.

The sidebar, tabs, toolbar, and URL bar follow the palette with native macOS blur
and the terminal's opacity. Websites keep their own styling. Existing unrelated
`userChrome.css` or `user.js` files are left alone rather than overwritten;
`ZEN_PROFILE` can select a profile explicitly.

### Hermes (macOS and Linux)

[`apps/general/hermes/`](apps/general/hermes/) generates a `dotfiles` skin for the default
Hermes home and existing local profiles. Background, text, accents, borders, and
status colors follow the palette; Hermes derives its remaining surface shades
and may adjust the accent for readability. This also themes Hermes CLI/TUI
sessions using those profiles.

The adapter uses Hermes' supported `display.skin` setting and `skins/dotfiles.yaml`,
not app patches or Chromium storage. Its native gateway watcher can apply updates
without restarting active sessions. If a saved desktop theme takes precedence,
select **Dotfiles** once in Hermes' Appearance settings. Remote gateways retain
their own configuration.

`--no-reload` stages the palette without changing Hermes' active files. Publishing
preserves unrelated configuration and backs up each config before its first
change. Unsupported YAML layouts are refused rather than rewritten. A closed
Hermes stays closed. Node.js and the YAML parser from the existing Hermes
installation are required; `HERMES_HOME` selects its data directory and
`HERMES_REPO` can select a nonstandard installation directory.

## Other commands

```sh
dotfiles --wallpaper <name|random>   # change the wallpaper only
dotfiles --update                    # git pull, then reapply the theme
dotfiles --doctor                    # check symlinks, dependencies, drift
dotfiles --save [msg]                # add, commit, push
dotfiles --sync                      # re-run install.sh
```

## Agent harnesses

I use three coding agents: [pi](https://pi.dev), Claude Code and Codex. pi is
the one I shape, because an extension can change anything in it. The other two
only have settings, so they are configured to get as close to pi as those
settings allow. `apps/general/pi/pi-config/` is the reference, a submodule
(github.com/zenodea/pi-config); `claude/` and `codex/`
approximate it. When I change how I want an agent to behave, I change pi first
and then mirror what the others can express.

What I'm after, in every harness:

- **One quiet line of status.** Model and effort, context used, permission
  state, active mode. Nothing I don't read: no vendor names, no token counters,
  no path I already know.
- **Nothing moves.** The line I type on stays where it is. The working
  indicator sits on the editor border, the completion list opens above the
  prompt at a fixed height, and sidebar headings stay put.
- **Keyboard first, vim everywhere.** A modal prompt, `ctrl+h/j/k/l` in every
  list, and keys to scroll the transcript and jump back to my last message.
- **Replies shaped for attention.** Result first, progress restated, one next
  step, no tangents. One rules file, `pi/pi-config/rules/adhd.md`, feeds all three.
- **A judge instead of yolo or prompts.** Fixed rules settle the obvious cases,
  a small model reviews the rest, and I'm asked only about what's left.
- **Themed like everything else.** The harness follows the dotfiles palette.
- **Merge, never overwrite.** Orca, Superset and herdr write hooks into the
  same config files, so each `app.sh` sets its own keys and leaves the rest.
- **Small and mine.** A fifty-line extension beats a plugin I don't control.
  Forks I depend on live in the repo (`pi/team-vendor/`).

How far each one gets:

| | pi | Claude Code | Codex |
|---|---|---|---|
| Status line | `extensions/footer.ts`, drawn on the editor border | `statusline.sh` | `tui.status_line` items |
| Vim prompt | `extensions/modal-editor.ts`: motions, visual mode, transcript scrolling, `[` `]` between my messages | built-in vim mode | built-in vim mode |
| `ctrl+h/j/k/l` in lists | `keybindings.json` | `keybindings.json` (`ctrl+j/k`) | built in |
| Reply style | `/adhd` toggle | `ADHD` output style, switch with `/config` | block in `AGENTS.md`, always on |
| Permissions | policy plus a Haiku judge, `permissions/` | built-in auto mode, same deny rules | `approvals_reviewer = "auto_review"` |
| Theme | rendered from the palette | custom theme rendered from the palette | syntax theme rendered from the palette |
| Working indicator with time and tokens, sidebar, completion box, cursor shape | yes | no | no |

Each harness also gets the shared skills in `skills/`.

## Other apps

- **tmux**: themed config plus git, popup and sessionizer scripts.
- **herdr**: tmux-style keys (`ctrl+a` prefix), themed tab bar, git and sessionizer scripts.
- **pi, Claude Code, Codex**: see [Agent harnesses](#agent-harnesses).
  `apps/general/pi/` links the extensions, rules, keybindings and shortcuts
  of its `pi-config` submodule into `~/.pi/agent`; commit pi changes in the
  submodule on `main`, then `dotfiles save` records the new pin;
  `claude/` and `codex/` merge their settings into `~/.claude` and `~/.codex`.
- **Agent skills**: each `skills/<name>/` with a `SKILL.md` is symlinked into
  `~/.claude/skills`, `~/.codex/skills` and `~/.pi/agent/skills`. Add a
  folder, run `dotfiles --sync`. Skills other tools put in those directories
  are left alone, and links to skills deleted from the repo are removed.
- **Raycast** (macOS): `apps/mac/raycast/extension/` is a Raycast extension for
  the `dotfiles` command: search themes and fonts, set wallpapers, random
  theme, toggle auto, maintenance. See its own README for development.

## Notes

- After switching themes on one machine, run `dotfiles --update` on the other.
- Raycast needs Pro, and you have to press ⏎ once in its popup to apply a
  theme.
- Rendered configs are gitignored. Only palettes, templates and
  `.current-theme` are tracked, so a fresh clone has to run `install.sh`.
- `.auto-theme` is tracked so both machines follow the same pair, and
  `install.sh` puts the agent or timer back. The manual-pick pin is local only.
- Auto mode rewrites `.current-theme` twice a day, so the repo shows as
  changed. `--doctor` reports it and `--save` commits it.
