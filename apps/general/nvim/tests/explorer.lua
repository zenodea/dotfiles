-- nvim --headless '+luafile apps/general/nvim/tests/explorer.lua'
local root = vim.fn.tempname()
local dir = root .. '/docs | specs'
local file = dir .. '/hello [world].lua'
local ok, err = pcall(function()
  vim.fn.mkdir(dir .. '/child/deeper', 'p')
  vim.fn.writefile({}, dir .. '/child/deeper/éclair.lua')
  vim.fn.writefile({}, dir .. '/child/nested.lua')
  vim.fn.writefile({ 'return 42' }, file)
  vim.fn.writefile({}, dir .. '/.hidden')
  vim.cmd.cd(root)
  vim.cmd.edit(vim.fn.fnameescape(file))
  local editor = vim.api.nvim_get_current_win()
  require('config.explorer').reveal()
  local sidebar = vim.api.nvim_get_current_win()
  assert(sidebar ~= editor and vim.bo.filetype == 'netrw' and vim.w.netrw_liststyle == 3)
  assert(vim.api.nvim_win_get_width(sidebar) == 40 and vim.wo.cursorline)
  assert(vim.api.nvim_get_current_line():sub(vim.fn.col '.') == 'hello [world].lua', 'reveal at the first filename character')
  assert(vim.fn.search('\\.hidden$', 'nw') == 0, 'dotfiles hidden by default')
  vim.api.nvim_feedkeys('H', 'mx', false)
  assert(vim.fn.search('\\.hidden$', 'nw') > 0, 'toggle hidden files')
  for _, group in ipairs { 'WinBar', 'WinBarNC' } do
    local hl = vim.opt_local.winhighlight:get()[group]
    assert(hl and not vim.api.nvim_get_hl(0, { name = hl, link = false }).bg, 'Files header has a background')
  end
  for _, key in ipairs { '<LeftMouse>', '-' } do
    assert(vim.startswith(vim.fn.maparg(key, 'n'), '<Cmd>'), key .. ' must bypass the command line')
  end
  local prompt_visits = 0
  vim.api.nvim_create_autocmd('CmdlineEnter', { pattern = ':', callback = function() prompt_visits = prompt_visits + 1 end })
  vim.fn.search('child/$', 'w')
  vim.api.nvim_feedkeys('\r', 'mx', false)
  assert(prompt_visits == 0, 'expanding a directory entered the command line')
  assert(vim.fn.search('nested.lua$', 'w') > 0, 'expand directory')
  assert(vim.wait(500, function() return not vim.b.netrw_icons_pending end))
  vim.cmd 'redraw!'
  local row = vim.fn.screenpos(sidebar, vim.fn.line '.', 1).row
  local cells = {}
  for col = 1, vim.api.nvim_win_get_width(sidebar) do cells[col] = vim.fn.screenstring(row, col) end
  local expected = vim.api.nvim_get_current_line():gsub('nested%.lua$', MiniIcons.get('file', 'nested.lua') .. ' nested.lua')
  assert(vim.startswith(table.concat(cells), expected), 'icon must follow the guides and directly precede the nested filename')
  vim.fn.search('deeper/$', 'w')
  vim.api.nvim_feedkeys('\r', 'mx', false)
  local function check_landing(motion, name)
    vim.cmd.normal { motion, bang = true }
    vim.api.nvim_exec_autocmds('CursorMoved', { buffer = 0 }) -- headless test has no input loop
    local col = vim.api.nvim_win_get_cursor(0)[2]
    assert(vim.api.nvim_get_current_line():sub(col + 1) == name, 'cursor should land on ' .. name)
  end
  check_landing('j', 'éclair.lua')
  check_landing('j', 'nested.lua')
  check_landing('k', 'éclair.lua')
  check_landing('k', 'deeper/')
  check_landing('k', 'child/')
  local backspace = vim.api.nvim_replace_termcodes('<BS>', true, false, true)
  vim.api.nvim_feedkeys(backspace, 'mx', false)
  assert(vim.api.nvim_get_current_win() == sidebar and vim.w.netrw_treetop == root, 'Backspace goes up one level in place')
  assert(vim.api.nvim_get_current_line():sub(vim.fn.col '.') == 'docs | specs/', 'select the previous tree root')
  assert(vim.fn.search('éclair.lua$', 'nw') > 0, 'preserve expanded descendants')
  assert(vim.wait(500, function() return not vim.b.netrw_icons_pending end))
  vim.cmd 'normal! gg'
  vim.api.nvim_exec_autocmds('CursorMoved', { buffer = 0 })
  vim.cmd 'redraw!'
  local top = vim.fs.basename(root) .. '/'
  assert(vim.api.nvim_get_current_line() == top, 'cursor skips the hidden parent row')
  local screen, pos = {}, vim.fn.win_screenpos(sidebar)
  for col = pos[2], pos[2] + vim.api.nvim_win_get_width(sidebar) - 1 do
    screen[#screen + 1] = vim.fn.screenstring(pos[1] + 1, col) -- first row below the winbar
  end
  assert(table.concat(screen):find(top, 1, true), 'the root directory, not ../, must be the first visible row')
  assert(vim.fn.maparg('<Esc>', 'n', false, true).buffer == 0, 'Esc keeps the global binding')
  vim.api.nvim_set_current_win(editor)
  require('config.explorer').focus()
  assert(vim.api.nvim_get_current_win() == sidebar, 'focus must reuse the sidebar')
  vim.fn.search('hello \\[world\\].lua$', 'w')
  vim.api.nvim_feedkeys('\r', 'mx', false)
  assert(vim.api.nvim_get_current_win() == editor and vim.api.nvim_buf_get_name(0) == file, 'open in editor')
  assert(prompt_visits == 0, 'opening a file entered the command line')
  vim.cmd.Lexplore()
  assert(#vim.api.nvim_tabpage_list_wins(0) == 1 and vim.wo.statuscolumn == '', 'close without changing editor gutter')
end)
vim.cmd.cd(vim.fn.expand '~')
vim.fn.delete(root, 'rf')
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd 'cquit 1' end
print('PASS: netrw sidebar, reveal, icons, cursor at each depth, dotfiles, focus, open and close')
vim.cmd 'qa!'
