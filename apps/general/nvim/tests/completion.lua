-- nvim --headless '+luafile apps/general/nvim/tests/completion.lua'
local function check()
  vim.cmd 'setfiletype lua'
  vim.api.nvim_buf_set_lines(0, 0, -1, false, {
    'local function orchidBuild() end', 'local orchidCount = 1', '-- orchidNotes', '',
    '-- extraOne extraTwo extraThree extraFour extraFive extraSix extraSeven',
  })
  vim.treesitter.start(0, 'lua')
  vim.treesitter.get_parser(0, 'lua'):parse()
  local words = require('config.completion').words
  local labels = {}
  for _, item in ipairs(words(0, 'orchid').words) do
    labels[item.word] = item.menu
    local icon, hl = MiniIcons.get('lsp', item.menu:lower())
    assert(item.kind == icon and item.kind_hlgroup == hl)
  end
  assert(vim.deep_equal(labels, { orchidBuild = 'Function', orchidCount = 'Variable', orchidNotes = 'Text' }), vim.inspect(labels))
  local candidates = vim.split('extraOne extraTwo extraThree extraFour extraFive extraSix extraSeven', ' ', { plain = true })
  local top = vim.list_slice(vim.fn.matchfuzzy(candidates, 'extra'), 1, 5)
  assert(vim.deep_equal(vim.tbl_map(function(i) return i.word end, words(0, 'extra').words), top))
  assert(vim.o.autocomplete and vim.o.pumheight == 5 and vim.o.pumborder == 'rounded')
end
local ok, err = pcall(check)
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd 'cquit 1' end
print('PASS: five native completions with function, variable, and plain text labels')
vim.cmd 'qa!'
