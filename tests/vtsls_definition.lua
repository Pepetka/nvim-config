vim.opt.rtp:prepend(vim.fn.getcwd())
local api = vim.api
local definition = require("utils.ts_definition")
local jumps, requests = {}, {}
local client = { id = 1, attached_buffers = {}, progress = { pending = {} } }
local available = true
local get_clients, native_definition = vim.lsp.get_clients, vim.lsp.buf.definition

function client:request(method, params, reply, buf)
  assert(method == "workspace/executeCommand" and params.command == "typescript.tsserverRequest")
  local command, args = unpack(params.arguments)
  assert(args.file == api.nvim_buf_get_name(buf))
  requests[#requests + 1] = { command = command, args = args, reply = reply }
  return available
end

function client:is_stopped()
  return false
end

vim.lsp.get_clients = function(filter)
  if not filter or filter.name ~= "vtsls" then
    return get_clients(filter)
  end
  return client.attached_buffers[filter.bufnr] and { client } or {}
end
rawset(vim.lsp.buf, "definition", function()
  jumps[#jumps + 1] = { api.nvim_get_current_buf(), api.nvim_win_get_cursor(0) }
end)

local function open()
  local buf = api.nvim_create_buf(true, true)
  api.nvim_buf_set_name(buf, vim.fn.tempname() .. ".ts")
  api.nvim_set_current_buf(buf)
  api.nvim_buf_set_lines(buf, 0, -1, false, { "/*😀*/ value" })
  api.nvim_win_set_cursor(0, { 1, 9 })
  client.attached_buffers[buf] = true
  return buf
end

local function start(slow)
  local count = #requests
  definition()
  if slow then
    assert(
      vim.wait(1000, function()
        return #requests == count + 2
      end, 5),
      "a slow project did not try the syntax server"
    )
  end
  local replies = {}
  for i = count + 1, #requests do
    replies[requests[i].command] = requests[i].reply
  end
  return replies
end

local first = open()
local included = open()
api.nvim_set_current_buf(first)
local pending = start(true)
assert(requests[1].args.needFileNameList, "the first request should discover files in the loaded project")
assert(requests[2].args.line == 1 and requests[2].args.offset == 8, "tsserver requires one-based UTF-16 offsets")
definition()
assert(#requests == 2, "repeated gd duplicated a pending request")
pending.quickinfo(nil, { body = { kind = "alias" } })
assert(#jumps == 0, "gd followed the syntax server to an import")
pending.projectInfo(nil, { success = true, body = { fileNames = { api.nvim_buf_get_name(included) } } })
assert(#jumps == 1 and jumps[1][1] == first)
definition()
assert(#jumps == 2 and #requests == 2, "warm navigation queried projectInfo again")

local second = open()
pending = start(true)
assert(requests[3].args.needFileNameList == false, "an unknown file requested the entire project again")
pending.quickinfo(nil, { body = { kind = "let" } })
assert(#jumps == 3, "a local binding waited for the project")
pending.projectInfo(nil, { success = true })
assert(#jumps == 3, "semantic readiness repeated a local jump")

client.id = 2
pending = start()
api.nvim_win_set_cursor(0, { 1, 0 })
local newer = start(true)
pending.projectInfo(nil, { success = true })
newer.quickinfo(nil, vim.NIL)
assert(#jumps == 3, "an older navigation won over a new one")
newer.projectInfo(nil, { success = true })
assert(#jumps == 4 and jumps[4][2][2] == 0)

for _, leave in ipairs({
  function()
    api.nvim_win_set_cursor(0, { 1, 0 })
  end,
  function()
    api.nvim_buf_set_lines(0, 0, -1, false, { "/*😀*/ other" })
  end,
  function()
    api.nvim_set_current_buf(second)
  end,
  function()
    local original = api.nvim_get_current_buf()
    api.nvim_set_current_buf(second)
    api.nvim_set_current_buf(original)
  end,
}) do
  open()
  pending = start()
  leave()
  pending.projectInfo(nil, { success = true })
  assert(#jumps == 4, "a delayed request moved the cursor after navigation or editing")
end

local last = open()
pending = start()
pending.projectInfo({ message = "unsupported command" }, nil)
assert(#jumps == 5, "a server error suppressed native navigation")
available = false
definition()
assert(#jumps == 6, "a rejected request suppressed native navigation")
client.attached_buffers[last] = nil
local count = #requests
definition()
assert(#jumps == 7 and #requests == count, "other servers must use native navigation directly")
client.attached_buffers[first] = true
client.id = 1
available = true
api.nvim_set_current_buf(first)
client.progress.pending.reload = "Initializing"
pending = start()
assert(#jumps == 7 and pending.projectInfo, "gd skipped a project reload on the same client")
pending.projectInfo(nil, { success = true })
assert(#jumps == 8)
client.progress.pending.reload = nil
api.nvim_set_current_buf(included)
count = #requests
definition()
assert(#jumps == 9 and #requests == count, "another file in the loaded graph repeated a readiness check")
vim.lsp.get_clients, vim.lsp.buf.definition = get_clients, native_definition
print("Cold vtsls definition, fast local bindings and navigation cancellation passed")
