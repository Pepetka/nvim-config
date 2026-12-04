local M = {}
local diagnostic = "textDocument/diagnostic"
local batch_delay_ms = 10
local errors = vim.lsp.protocol.ErrorCodes
local saves = setmetatable({}, { __mode = "k" })
local clients = setmetatable({}, { __mode = "k" })

vim.api.nvim_create_autocmd({ "BufWritePost", "FileWritePost", "FileChangedShellPost" }, {
  group = vim.api.nvim_create_augroup("OxlintDiagnosticRequests", { clear = true }),
  callback = function(ev)
    for _, state in pairs(clients) do
      if vim.fs.relpath(state.root, ev.match) then
        state.invalidate()
      end
    end
  end,
})

function M.start(cmd, dispatchers, opts)
  local state = { revision = 0, root = require("utils.js_project").boundary(opts.cwd) or opts.cwd }
  local queued, active
  local subscribers, next_id = {}, 0

  function state.invalidate()
    state.revision = state.revision + 1
    active = nil
  end

  local function finish(batch, err, result)
    if batch.finished then
      return
    end
    batch.finished = true
    if batch == active then
      active = nil
    end
    for id, sub in pairs(batch.members) do
      batch.members[id] = nil
      local response = next(batch.members) and vim.deepcopy(result) or result
      vim.schedule(function()
        if not subscribers[id] then
          return
        end
        subscribers[id] = nil
        if sub.replied then
          sub.replied(id)
        end
        sub.handler(err, response, id)
      end)
    end
  end

  local server_request, on_exit = dispatchers.server_request, dispatchers.on_exit
  dispatchers.server_request = function(name, ...)
    if name == "workspace/diagnostic/refresh" then
      state.invalidate()
    end
    return server_request(name, ...)
  end
  dispatchers.on_exit = function(...)
    queued = nil
    state.invalidate()
    for _, sub in pairs(subscribers) do
      finish(sub.batch, { code = errors.InternalError, message = "Oxlint exited during diagnostics" })
    end
    return on_exit(...)
  end

  local wire = vim.lsp.rpc.start(cmd, dispatchers, opts)
  local rpc = { is_closing = wire.is_closing, terminate = wire.terminate }
  clients[rpc] = state
  local notify, request = wire.notify, wire.request

  local function flush()
    local batch = queued
    queued = nil
    if not batch or not next(batch.members) then
      return
    end
    if batch.saving then
      active = batch
    end
    local sent, id = request(diagnostic, batch.params, function(err, result)
      finish(batch, err, result)
    end, function()
      -- A cancellation acknowledgement has no result callback in Neovim's RPC client.
      vim.schedule(function()
        if next(batch.members) then
          finish(batch, { code = errors.RequestCancelled, message = "Oxlint diagnostic request cancelled" })
        end
      end)
    end)
    batch.id = id
    if not sent then
      finish(batch, { code = errors.InternalError, message = "Oxlint diagnostic request failed" })
    end
  end

  rpc.request = function(name, params, handler, replied)
    if name ~= diagnostic or params.partialResultToken or params.workDoneToken then
      flush()
      return request(name, params, handler, replied)
    end
    if rpc.is_closing() then
      return false
    end
    local saving = saves[params]
    local batch = not saving and active or nil
    if not batch or not vim.deep_equal(batch.params, params) then
      if not queued or not vim.deep_equal(queued.params, params) then
        flush()
        queued = { params = params, members = {} }
        if not saving then
          local pending = queued
          vim.defer_fn(function()
            if queued == pending then
              flush()
            end
          end, batch_delay_ms)
        end
      end
      batch = queued
    end
    -- Logical IDs keep each Neovim caller independently cancellable; wire IDs are positive.
    next_id = next_id - 1
    local id = next_id
    local sub = { batch = batch, handler = handler, replied = replied, saving = saving }
    subscribers[id], batch.members[id] = sub, sub
    if saving then
      batch.saving = true
      flush()
    end
    return true, id
  end

  rpc.notify = function(name, params)
    if name == "$/cancelRequest" and type(params.id) == "number" and params.id < 0 then
      local id = params.id
      local sub = subscribers[id]
      -- An automatic diagnostic refresh may cancel the UI pull while Conform still needs the reply.
      if sub and not sub.saving then
        local batch = sub.batch
        subscribers[id], batch.members[id] = nil, nil
        if sub.replied then
          vim.schedule(function()
            sub.replied(id)
          end)
        end
        if batch.id and not batch.finished and not next(batch.members) then
          return notify(name, { id = batch.id })
        end
      end
      return true
    end
    if vim.startswith(name, "textDocument/did") or vim.startswith(name, "workspace/did") then
      flush()
      state.invalidate()
    end
    return notify(name, params)
  end
  return rpc
end

--- A save always starts a fresh wire request. Native pulls can share that analysis.
---@param client vim.lsp.Client
---@param buf integer
---@param callback fun(err?: string, report?: lsp.DocumentDiagnosticReport, current?: fun(): boolean)
function M.pull(client, buf, callback)
  local provider = client.server_capabilities.diagnosticProvider
  local params = {
    textDocument = { uri = vim.uri_from_bufnr(buf) },
    identifier = type(provider) == "table" and provider.identifier or nil,
  }
  local state = clients[client.rpc]
  local revision, versions = nil, {}
  local function current()
    if state and state.revision ~= revision then
      return false
    end
    for peer, version in pairs(versions) do
      if vim.lsp.util.buf_versions[peer] ~= version then
        return false
      end
    end
    return true
  end
  saves[params] = true
  -- With no explicit bufnr Neovim flushes pending changes in peer buffers as well.
  local sent = vim.api.nvim_buf_call(buf, function()
    return client:request(diagnostic, params, function(err, result)
      callback(err and err.message, result, current)
    end)
  end)
  saves[params] = nil
  revision = state and state.revision
  for peer in pairs(client.attached_buffers) do
    versions[peer] = vim.lsp.util.buf_versions[peer]
  end
  if not sent then
    callback("Oxlint diagnostic request failed")
  end
end

return M
