-- Run with a configured Neovim: nvim --headless '+luafile apps/general/nvim/tests/pack.lua'
local ok, err = pcall(function()
  local active = {}
  for _, p in ipairs(vim.pack.get(nil, { info = false })) do
    if p.active then active[p.spec.name] = true end
  end
  local lock = vim.json.decode(table.concat(vim.fn.readfile(vim.fn.stdpath 'config' .. '/nvim-pack-lock.json'), '\n'))
  assert(vim.deep_equal(vim.fn.sort(vim.tbl_keys(active)), vim.fn.sort(vim.tbl_keys(lock.plugins))), 'lockfile must contain only active plugins')
  assert(vim.deep_equal(active, { ['nvim-treesitter'] = true }), 'only Tree-sitter should use vim.pack')
  local config = vim.fn.stdpath 'config'
  for _, name in ipairs { 'ai', 'base16', 'clue', 'extra', 'icons', 'pick', 'statusline', 'surround' } do
    local file = debug.getinfo(require('mini.' .. name).setup, 'S').source:sub(2)
    assert(vim.uv.fs_realpath(file) == vim.uv.fs_realpath(config .. '/lua/mini/' .. name .. '.lua'), 'not vendored: ' .. name)
  end
  for _, name in ipairs { 'flash', 'snacks', 'gitsigns' } do
    local file = debug.getinfo(require(name).setup, 'S').source:sub(2)
    local vendor = vim.uv.fs_realpath(config .. '/pack/vendor/start/' .. name .. '.nvim')
    assert(vendor and vim.startswith(vim.uv.fs_realpath(file), vendor .. '/'), 'not vendored: ' .. name)
  end
  assert(vim.fn.exists ':TmuxNavigateLeft' == 0, 'tmux navigator must not be loaded')
  assert(MiniPick and MiniStatusline and vim.fn.maparg('<leader>ff', 'n') ~= '')
  assert(vim.fn.exists ':Lexplore' == 2 and vim.fn.exists ':Mason' == 0)
  assert(vim.v.errmsg == '', vim.v.errmsg)
  print('PASS: only Tree-sitter managed; Flash, Snacks, Gitsigns and Mini loaded locally')
end)
if not ok then
  io.stderr:write(tostring(err) .. '\n')
  vim.cmd 'cquit 1'
end
vim.cmd 'qa!'
