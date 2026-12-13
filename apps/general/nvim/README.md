# nvim

Neovim 0.12+ and Git. Only Tree-sitter uses `vim.pack`. Other plugins are vendored; setup is ordinary Lua.

```
config/
    init.lua                 load settings, packages, then plugin setup
    nvim-pack-lock.json      pinned nvim-treesitter revision
    pack/vendor/start/       Flash, Snacks and Gitsigns, loaded from disk
    lua/mini/                eight vendored Mini modules (source and license in config/)
    lua/config/              options, keymaps, autocmds, Rex integration
    lua/plugins/             one setup file per area (see below)
    lua/dotfiles/theme.lua   generated palette (gitignored)
templates/theme.lua          rendered by switch-theme → lua/dotfiles/theme.lua
```

## Theming

`switch-theme` renders `templates/theme.lua` into `lua/dotfiles/theme.lua`
(data only, gitignored). `plugins/mini.lua` applies it via mini.base16 and
file-watches it, so a theme switch re-themes running instances — that's why
`app.sh` has no `reload()`.

## Plugins

| file | holds |
|---|---|
| `mini.lua` | all mini.* (ai, surround, icons, pick + extra pickers, clue key hints, statusline, base16 theming + watcher) |
| `treesitter.lua` | nvim-treesitter (`main`), highlighting, parser auto-install |
| `git.lua` | gitsigns |
| `navigation.lua` | Flash jumps |
| `image.lua` | snacks.nvim for inline images |

`config/` is the [nvim-config submodule](https://github.com/zenodea/nvim-config). Mini, Flash, Snacks and Gitsigns ship with the config; see the submodule README for their upstream revisions and update instructions. There’s no preset or debugger setup. Language servers use Neovim’s built-in client. Commit and push editor changes in the submodule first, then record the updated pin in dotfiles. `app.sh` and the theme template stay in dotfiles.

The editor uses Neovim’s experimental `ui2` for the command line and messages. Try `:` and `:messages`. To compare with the standard UI for the current session, run `:lua require('vim._core.ui2').enable({ enable = false })`.

### Managing plugins

- **List active `vim.pack` plugins (Tree-sitter only):** `:lua vim.print(vim.iter(vim.pack.get(nil, {info=false})):filter(function(p) return p.active end):map(function(p) return p.spec.name end):totable())`
- **Update Tree-sitter:** `:lua vim.pack.update()`; review the proposed changes, `:write` to apply or `:quit` to cancel, then restart Neovim. Commit the updated lockfile.
- **Restore tracked versions on an existing install:** `:lua vim.pack.update(nil, {target='lockfile'})`, review, `:write`, restart.
- **Upgrading another machine:** before starting Neovim, move the old `mini.nvim`, `flash.nvim`, `snacks.nvim`, `gitsigns.nvim`, and `vim-tmux-navigator` directories (if present) out of `site/pack/core/opt/`. Otherwise `vim.pack` puts them back in the lockfile. If Git cannot initialize the submodule because the old `config/` is not empty, back up the leftover directory first, then rerun `./install.sh` to check out the config and render the palette.

Packages live in `stdpath('data')/site/pack/core/opt/`. The old `stdpath('data')/lazy/` directory is not used.

**File browsing:** netrw is the bundled file explorer. `Space e` toggles a 40-column left sidebar, `Space o` focuses it, and `Space E` reveals the current file in its folder. The tree uses your existing `mini.icons` colors and glyphs; the icons are display-only. `:Explore` still opens in the current window.

Inside the tree, `Enter` expands a directory or opens a file. `Backspace` shows the parent in the same sidebar, with the previous folder selected and still expanded; there’s no visible `../` row. `H` toggles dotfiles. File actions are **netrw's**: `%` creates a file, `d` creates a directory, `R` renames, and `D` deletes. Git and diagnostic badges are not shown in the tree.

## Rex integration

`config/rex.lua` and `config/rex_edit.lua` use the installed `rex` and `nvim`
CLIs. Nothing else is installed and no background bridge service runs.

### Navigation

`Ctrl-h/j/k/l` moves between Neovim windows, then into a Rex pane at an edge.
Outside Neovim these keys navigate Rex panes; a nested tmux retains its keys.
Embedded Neovim terminals leave terminal-input mode before moving. Navigation
stops at the outside edge instead of wrapping. Existing `Ctrl-a` pane shortcuts
and herdr navigation remain available. Inside tmux these keys move between Neovim splits only; use tmux’s own bindings to change panes.

### Send context to Pi

| Key (normal or visual mode) | Action |
| --- | --- |
| `Space a s` | Paste the current line / selected lines and their file/range into Pi |
| `Space a c` | Ask for a question/comment, then paste it with that code |
| `Space a r` | Paste just the file/range reference |

Equivalent commands: `:[range]RexSend [question]`, `:[range]RexAsk`, and
`:[range]RexRef`. Visual selections send whole lines, including unsaved text
(marked as such). A sole Pi in the same Rex tab is preferred; otherwise a sole
Pi in the session is used, or a picker asks. Targets are checked again before
sending; stale processes, open permission/question prompts, and programs that
do not support bracketed paste are refused. Terminal control bytes are stripped.

**Nothing is submitted automatically.** The Pi pane takes focus so you can
check the message and press Enter yourself. There is no persistent review store
or automatic agent editing.

### Open in the existing editor

```sh
rex-edit file.lua
rex-edit +42 -- 'file with spaces.lua'
e +42 file.lua                       # shortcut in a new zsh shell
```

A Neovim started in Rex registers its existing Unix socket in a user-private
`stdpath('state')/rex-edit/` directory. The opener considers only live editors
in the same Rex server/session and project, prefers the same tab, and asks if
several still match. Registration is removed on normal exit; dead sockets are
ignored. Run the command on the machine where the editor and files live.
Nested tmux editors are not registered: several tmux panes share one Rex block,
so registering them would choose the last editor arbitrarily.

The opener preserves unsaved buffers and avoids replacing fixed/floating
panels. With no matching editor, it starts a normal blocking Neovim. `$EDITOR`
and blocking commit-message editing are deliberately unchanged.

`e` in a Rex Lazygit popup uses the same opener. The popup is minimized, not
killed; `Ctrl-a Shift-l` restores that same Lazygit.

After installing/syncing these dotfiles, reload Rex with `rex config reload`.
Start a new Neovim for socket registration and a new shell for the `e` shortcut.

### Tests

From the repository root:

```sh
nvim --headless '+luafile apps/general/nvim/tests/pack.lua'
nvim --headless '+luafile apps/general/nvim/tests/completion.lua'
nvim -u NONE -l apps/general/nvim/tests/lsp_completion.lua  # uses the installed Lua language server
nvim --headless '+luafile apps/general/nvim/tests/explorer.lua'
nvim --headless -u NONE -l apps/general/nvim/tests/rex.lua
python3 apps/general/nvim/tests/integration.py
```

The Python test uses the standard library and a disposable Rex server,
Neovim instances, a fake Pi, and the installed Lazygit. It never uses the user's
running sessions or sends messages to a real agent.

## Treesitter

Parsers build with the `tree-sitter` CLI (`tree-sitter-cli` package) and a C
compiler. With the CLI installed, startup requests the parsers listed in
`plugins/treesitter.lua` and checks for parser updates once per plugin revision.
Opening another supported filetype installs its parser on demand. Without the CLI, nvim warns once per session and highlights only what
is already installed.

## Completion

Open a Lua file and type `string.` to see its members. `config/lsp.lua` starts an installed server for matching filetypes only; it checks `stdpath('data')/mason/bin` and then `PATH`. It doesn’t run Mason or download servers. Use `:checkhealth vim.lsp` to see what’s attached. The Lua server also knows `vim.api` when editing this Neovim config.

Typing a prefix still suggests words from open buffers, even without a server. LSP results use the server’s labels; buffer words use Tree-sitter labels or `Text`. The menu shows up to five rows, using the active theme. `Ctrl-J` / `Ctrl-K` browse without inserting. `Tab` accepts the selection, or the first result if none is selected. `Ctrl-E` dismisses. Outside the menu, `Tab` indents or jumps to the next snippet stop.

## Conventions

- Keep all mini.nvim setup in `plugins/mini.lua`.
- `<C-d>`/`<C-u>` recenter instantly; `zt`, `zz` and `zb` are native motions.
