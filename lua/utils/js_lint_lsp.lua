local tools = require("utils.js_tools")
local M = {}

local kinds = { oxlint = "source.fixAll.oxc", eslint = "source.fixAll.eslint" }

local function selected(buf, name)
  if
    vim.b[buf].bigfile
    or vim.bo[buf].buftype ~= ""
    or vim.api.nvim_buf_get_name(buf):find("/node_modules/", 1, true)
  then
    return
  end
  local project = tools.for_buffer(buf)
  local tool = tools.linter(project, vim.bo[buf].filetype) == name and project[name]
  if tool and vim.fn.executable(tool.command) == 0 then
    vim.notify_once(name .. " executable not found: " .. tool.command, vim.log.levels.WARN)
    return
  end
  return tool
end

local function matches(client, name, tool)
  return tool
    and client.name == name
    and not client:is_stopped()
    and client.config.root_dir == tool.root
    and type(client.config.cmd) == "table"
    and client.config.cmd[1] == tool.command
    and vim.deep_equal(client.config.cmd_env, tool.env)
    and (name ~= "eslint" or client.settings.useFlatConfig == tool.flat)
end

---@return vim.lsp.Client?
function M.sync(buf, name, tool)
  local current
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf, name = name, _uninitialized = true })) do
    if matches(client, name, tool) then
      current = client
    else
      vim.lsp.buf_detach_client(buf, client.id)
      if not next(client.attached_buffers) then
        client:stop()
      end
    end
  end
  if current or not tool or not vim.lsp.is_enabled(name) or vim.fn.executable(tool.command) == 0 then
    return current
  end
  local config = vim.deepcopy(assert(vim.lsp.config[name]))
  config.root_dir = tool.root
  local id = vim.lsp.start(config, { bufnr = buf, reuse_client = config.reuse_client })
  return id and vim.lsp.get_client_by_id(id)
end

function M.config(name, flag, start_rpc)
  return {
    filetypes = tools.filetypes,
    root_dir = function(buf, on_dir)
      local tool = selected(buf, name)
      if tool then
        on_dir(tool.root)
      end
    end,
    cmd = function(dispatchers, config)
      local tool = assert(tools.project(config.root_dir)[name])
      local cmd = { tool.command, flag }
      config.cmd, config.cmd_env = cmd, tool.env
      return (start_rpc or vim.lsp.rpc.start)(cmd, dispatchers, { cwd = tool.root, env = tool.env })
    end,
    reuse_client = function(client, config)
      return matches(client, name, tools.project(config.root_dir)[name])
    end,
    handlers = {
      ["textDocument/publishDiagnostics"] = function(err, result, ctx)
        local buf = result and vim.fn.bufnr(vim.uri_to_fname(result.uri))
        if buf and buf > 0 and vim.lsp.buf_is_attached(buf, ctx.client_id) then
          vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
        end
      end,
    },
  }
end

function M.config_written(path)
  local method = "workspace/didChangeWatchedFiles"
  for _, client in ipairs(vim.lsp.get_clients()) do
    local root = client.config.root_dir
    local watches = client.name == "oxlint"
      and vim.tbl_get(client.capabilities, "workspace", "didChangeWatchedFiles", "dynamicRegistration")
    if
      kinds[client.name]
      and root
      and not watches
      and (vim.fs.relpath(root, path) or vim.fs.relpath(vim.fs.dirname(path), root))
    then
      client:notify(method, {
        changes = { { uri = vim.uri_from_fname(path), type = vim.lsp.protocol.FileChangeType.Changed } },
      })
    end
  end
end

local function fixed_lines(edits, lines, buf, encoding)
  local scratch = vim.api.nvim_create_buf(false, true)
  local ok, result = pcall(function()
    vim.bo[scratch].eol = vim.bo[buf].eol
    vim.bo[scratch].fixeol = vim.bo[buf].fixeol
    vim.api.nvim_buf_set_lines(scratch, 0, -1, false, lines)
    vim.lsp.util.apply_text_edits(edits, scratch, encoding)
    return vim.api.nvim_buf_get_lines(scratch, 0, -1, false)
  end)
  vim.api.nvim_buf_delete(scratch, { force = true })
  if ok then
    return nil, result
  end
  return tostring(result)
end

---@return conform.FormatterConfigOverride
function M.fixer(name)
  return {
    inherit = false,
    condition = function(_, ctx)
      return vim.lsp.is_enabled(name) and not not selected(ctx.buf, name)
    end,
    format = function(_, ctx, lines, callback)
      local buf = ctx.buf
      local client = M.sync(buf, name, selected(buf, name))
      if not client then
        return callback(nil, lines)
      end
      if not vim.deep_equal(lines, vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
        return callback(nil, lines)
      end
      local tick = vim.api.nvim_buf_get_changedtick(buf)
      local doc = { uri = vim.uri_from_bufnr(buf) }
      local function unchanged()
        return vim.api.nvim_buf_is_loaded(buf)
          and tick == vim.api.nvim_buf_get_changedtick(buf)
          and vim.uri_from_bufnr(buf) == doc.uri
      end

      local function request(method, params, handle)
        local sent = client:request(method, params, function(err, result)
          if err then
            return callback(err.message)
          end
          if not unchanged() then
            return callback(nil, lines)
          end
          return handle(result)
        end, buf)
        if not sent then
          callback(name .. " request failed: " .. method)
        end
      end

      local deadline = vim.uv.now() + (name == "eslint" and 4500 or 2500)
      local analyze
      local function retry()
        if vim.uv.now() >= deadline then
          return callback("Oxlint diagnostics changed while formatting")
        end
        return analyze()
      end
      local function fix(diagnostics, current)
        request("textDocument/codeAction", {
          textDocument = doc,
          range = {
            start = { line = 0, character = 0 },
            ["end"] = { line = #lines - 1, character = vim.str_utfindex(lines[#lines], client.offset_encoding) },
          },
          context = { only = { kinds[name] }, diagnostics = diagnostics },
        }, function(actions)
          if current and not current() then
            return retry()
          end
          for _, action in ipairs(actions or {}) do
            local edit = action.kind == kinds[name] and action.edit
            local edits = edit and edit.changes and edit.changes[doc.uri]
            for _, change in ipairs(edit and edit.documentChanges or {}) do
              if change.textDocument and change.textDocument.uri == doc.uri then
                edits = change.edits
              end
            end
            if edits and #edits > 0 then
              return callback(fixed_lines(edits, lines, buf, client.offset_encoding))
            end
          end
          return callback(nil, lines)
        end)
      end

      function analyze()
        if not unchanged() then
          return callback(nil, lines)
        elseif client:is_stopped() or (not client.initialized and vim.uv.now() >= deadline) then
          return callback(name .. " did not initialize")
        elseif not client.initialized then
          vim.defer_fn(analyze, 20)
        elseif name == "oxlint" and client:supports_method("textDocument/diagnostic", buf) then
          require("utils.oxlint_diagnostics").pull(client, buf, function(err, report, current)
            if err then
              return callback(err)
            elseif not unchanged() or not report then
              return callback(nil, lines)
            elseif current and not current() then
              return retry()
            elseif report.items and #report.items == 0 then
              return callback(nil, lines)
            end
            fix(report.items or {}, current)
          end)
        else
          fix({})
        end
      end
      analyze()
    end,
  }
end

return M
