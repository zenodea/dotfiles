#!/usr/bin/env bash
# install.sh — symlink configs into place, then render the active theme.
#
# Layout:
#   apps/<general|mac|linux>/<name>/config/  → $HOME/.config/<name>
#   home/<general|mac|linux>/<path>          → $HOME/<path>
#   skills/<name>/                           → each agent harness's skills dir
#
# general/ applies everywhere; mac/ and linux/ only on that OS.
#
# Pass --check to report what's linked without changing anything (dotfiles
# --doctor uses this, so the two can't drift).

set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DOTFILES="$DOTFILES_DIR"
# shellcheck source=lib/common.sh
source "$DOTFILES/lib/common.sh"

CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

# Set by --check callers to count results; no-ops otherwise.
type ok   > /dev/null 2>&1 || ok()   { echo "  ✓ $1"; }
type warn > /dev/null 2>&1 || warn() { echo "  ! $1"; }
type bad  > /dev/null 2>&1 || bad()  { echo "  ✗ $1"; }

link() {
    local src="$1" dst="$2"

    if [ "$CHECK" = 1 ]; then
        if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
            ok "$dst"
        elif [ -L "$dst" ]; then
            warn "$dst → $(readlink "$dst") (expected $src)"
        elif [ -e "$dst" ]; then
            warn "$dst exists but is not a symlink"
        else
            bad "$dst missing (run: dotfiles --sync)"
        fi
        return 0
    fi

    mkdir -p "$(dirname "$dst")"
    if [ -L "$dst" ]; then
        rm "$dst"
    elif [ -e "$dst" ]; then
        echo "  backing up: $dst → $dst.bak"
        mv "$dst" "$dst.bak"
    fi
    ln -s "$src" "$dst"
    echo "  linked: $dst"
}

# Where an app's config/ lands. Almost always ~/.config/<name>, but lazygit
# (Go's os.UserConfigDir()) and nushell (Rust's dirs::config_dir()) both use
# ~/Library/Application Support on macOS and never look at ~/.config unless
# XDG_CONFIG_HOME is set. `lazygit --print-config-dir` and
# `nu -c '$nu.config-path'` confirm the path on any machine.
app_dest() {
    if { [ "$1" = "lazygit" ] || [ "$1" = "nushell" ]; } && [ "$PLATFORM" = "mac" ] && [ -z "${XDG_CONFIG_HOME:-}" ]; then
        echo "$HOME/Library/Application Support/$1"
    else
        echo "$HOME/.config/$1"
    fi
}

# apps/<platform>/<name>/config → ~/.config/<name>
# An app with no config/ is either wholly generated (ghostty, fuzzel
# render straight to ~/.config) or has nothing to link.
link_apps() {
    local dir="$1" app name
    [ -d "$DOTFILES_DIR/apps/$dir" ] || return 0
    for app in "$DOTFILES_DIR/apps/$dir"/*/; do
        [ -d "$app/config" ] || continue
        name="$(basename "$app")"
        link "${app%/}/config" "$(app_dest "$name")"
    done
}

# home/<platform>/<path> → ~/<path>   (the tree mirrors $HOME exactly)
link_home() {
    local dir="$DOTFILES_DIR/home/$1" entry
    [ -d "$dir" ] || return 0
    for entry in "$dir"/* "$dir"/.[!.]*; do
        [ -e "$entry" ] || continue
        link "$entry" "$HOME/$(basename "$entry")"
    done
}

# skills/<name>/ → the skills dir of every harness (Claude Code, Codex, pi).
# All three read the same SKILL.md format, so one copy serves them all. Each
# skill is linked on its own because those dirs also hold skills that other
# tools install. A dir without a SKILL.md is skipped.
skill_dests() {
    echo "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
    echo "${CODEX_HOME:-$HOME/.codex}/skills"
    echo "${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/skills"
}

link_skills() {
    local src="$DOTFILES_DIR/skills" dest skill entry
    [ -d "$src" ] || return 0

    while IFS= read -r dest; do
        for skill in "$src"/*/; do
            [ -f "$skill/SKILL.md" ] || continue
            link "${skill%/}" "$dest/$(basename "$skill")"
        done

        # A skill deleted from the repo leaves a dangling link behind.
        for entry in "$dest"/*; do
            [ -L "$entry" ] && [ ! -e "$entry" ] || continue
            case "$(readlink "$entry")" in "$src"/*) ;; *) continue ;; esac
            if [ "$CHECK" = 1 ]; then
                warn "$entry is stale (run: dotfiles --sync)"
            else
                rm "$entry"
                echo "  removed stale: $entry"
            fi
        done
    done < <(skill_dests)
}

# Easy Effects reads presets from ~/.local/share/easyeffects, not ~/.config, and
# its ~/.config/easyeffects/db is runtime state that changes every launch. So
# only the presets are tracked, linked one file at a time.
link_easyeffects_presets() {
    local src="$DOTFILES_DIR/apps/linux/easyeffects" kind preset
    for kind in output input; do
        for preset in "$src/$kind"/*.json; do
            [ -e "$preset" ] || continue
            link "$preset" "$HOME/.local/share/easyeffects/$kind/$(basename "$preset")"
        done
    done
}

link_all() {
    link_apps general
    link_apps "$PLATFORM"
    link_home general
    link_home "$PLATFORM"
    link_skills
    [ "$PLATFORM" = "linux" ] && link_easyeffects_presets
    link "$DOTFILES_DIR/bin/dotfiles" "$HOME/.local/bin/dotfiles"
    link "$DOTFILES_DIR/bin/rex-edit" "$HOME/.local/bin/rex-edit"
}

# --check is a library call from `dotfiles --doctor`; it prints and returns.
if [ "$CHECK" = 1 ]; then
    link_all
    return 0 2> /dev/null || exit 0
fi

# A plain clone has no editor config yet. Fetch it before creating links
# or rendering the machine-local palette into the submodule checkout.
if [ ! -f "$DOTFILES/apps/general/nvim/config/init.lua" ]; then
    git -C "$DOTFILES" submodule update --init -- apps/general/nvim/config
fi

link_all

# wallpapers/ is a submodule (github.com/zenodea/wallpapers). A plain `git
# clone` leaves it empty, so check it out before the theme renders — otherwise
# every theme's wallpaper silently resolves to nothing.
if [ -f "$DOTFILES/.gitmodules" ] && [ -z "$(ls -A "$DOTFILES/wallpapers" 2> /dev/null)" ]; then
    echo "==> Fetching wallpapers..."
    git -C "$DOTFILES" submodule update --init wallpapers
fi

# Same for pi's config (github.com/zenodea/pi-config): without it pi has no
# extensions, and Claude Code and Codex have no reply rules to render.
if [ -f "$DOTFILES/.gitmodules" ] && [ -z "$(ls -A "$DOTFILES/apps/general/pi/pi-config" 2> /dev/null)" ]; then
    echo "==> Fetching pi-config..."
    git -C "$DOTFILES" submodule update --init apps/general/pi/pi-config
fi

# The themed configs are gitignored — they're rendered from templates/ — so a
# fresh clone has none until a theme is applied. Do that now.
THEME="$(cat "$DOTFILES_DIR/.current-theme" 2>/dev/null || true)"
if [ -z "$THEME" ]; then
    THEME="$(basename "$(ls "$DOTFILES_DIR"/themes/*.sh | head -1)" .sh)"
fi
"$DOTFILES_DIR/bin/switch-theme" "$THEME"

# .auto-theme is tracked, so a fresh clone with auto mode on still needs the
# launchd agent / systemd timer put back before anything honours it.
if auto_enabled; then
    echo "==> Auto light/dark is on — reinstalling the scheduler"
    "$DOTFILES_DIR/bin/dotfiles" --auto on || warn "auto mode could not be restored"
fi

echo "Done."
