# Neovim — the palette renders as data (lua/dotfiles/theme.lua) and the
# mini plugin spec (lua/plugins/mini.lua) watches that file, so a running
# instance re-themes itself. Nothing to poke from out here, hence no reload().

render() {
  if [[ ! -f "$APP_DIR/config/init.lua" ]]; then
    skip 'Neovim config not checked out (run: dotfiles --sync)'
    return
  fi
  generate theme.lua config/lua/dotfiles/theme.lua
}
