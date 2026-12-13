-- nvim -u NONE -l apps/general/nvim/tests/lsp_completion.lua (requires installed LuaLS)
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, 'p')
vim.fn.writefile({ '{}' }, dir .. '/.luarc.json')
vim.fn.writefile({ 'local x = string.byte', 'return string' }, dir .. '/sample.lua')
local child = vim.fn.jobstart({ vim.v.progpath, '--embed', '--headless', '-i', 'NONE', '-n', dir .. '/sample.lua' }, { rpc = true })
local function rpc(method, ...) return vim.rpcrequest(child, method, ...) end
local function lua(code) return rpc('nvim_exec_lua', code, {}) end
local function key(input) rpc('nvim_input', input) end
local function wait(label, code)
  assert(vim.wait(10000, function() return lua(code) == true end, 50), label)
end
local function run()
  rpc('nvim_ui_attach', 90, 20, { rgb = true })
  -- Initialize is not the same as indexed: wait for the server to know string.upper.
  wait('LuaLS did not become ready', [[
    local c = vim.lsp.get_clients({bufnr=0, name='lua_ls'})[1]; if not c then return false end
    local r = c:request_sync('textDocument/completion', {textDocument={uri=vim.uri_from_bufnr(0)},position={line=0,character=17}}, 500, 0)
    local list = r and r.result; if type(list) ~= 'table' then return false end
    for _, it in ipairs(list.items or list) do if it.label:match('^upper') then return true end end
  ]])
  key('GA.')
  wait('no server member after dot', [[for _, it in ipairs(vim.fn.complete_info().items) do
    if it.word=='upper' and it.menu=='Function' and vim.tbl_get(it,'user_data','nvim','lsp') then return true end end]])
  key('uppe')
  wait('did not filter member list', [[local m=vim.fn.complete_info({'matches'}).matches; return m[1] and m[1].word=='upper']])
  key('<C-j>'); wait('navigation changed typed text', [[return vim.fn.complete_info().selected>=0 and vim.api.nvim_get_current_line()=='return string.uppe']])
  key('<Tab>'); wait('Tab did not accept', [[return vim.api.nvim_get_current_line()=='return string.upper']])
  key('<Esc>ocollectgar')
  wait('no LSP completion for a plain prefix', [[for _, it in ipairs(vim.fn.complete_info().items) do
    if it.word=='collectgarbage' and vim.tbl_get(it,'user_data','nvim','lsp') then return true end end]])
  key('<Esc>'); rpc('nvim_command', 'enew!'); lua([[vim.api.nvim_buf_set_lines(0,0,-1,false,{'orchidFallback',''})]])
  key('GAorchidF')
  wait('no word fallback without a server', [[for _, it in ipairs(vim.fn.complete_info().items) do
    if it.word=='orchidFallback' and #vim.lsp.get_clients({bufnr=0})==0 then return true end end]])
end
local ok, err = pcall(run)
vim.rpcnotify(child, 'nvim_command', 'qa!'); vim.fn.jobwait({ child }, 3000); vim.fn.delete(dir, 'rf')
assert(ok, err)
print('PASS: native LSP member and prefix completion, navigation, acceptance and word fallback')
