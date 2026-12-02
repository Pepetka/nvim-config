local tools = require("utils.js_tools")
local M = {}

function M.tool(buf)
  if
    vim.b[buf].bigfile
    or vim.bo[buf].buftype ~= ""
    or vim.api.nvim_buf_get_name(buf):find("/node_modules/", 1, true)
  then
    return
  end
  local tool = tools.for_buffer(buf).oxlint
  if tool and vim.fn.executable(tool.command) == 0 then
    vim.notify_once("Oxlint executable not found: " .. tool.command, vim.log.levels.WARN)
    return
  end
  return tool
end

function M.matches(client, tool)
  return tool ~= nil
    and client.name == "oxlint"
    and not client:is_stopped()
    and client.config.root_dir == tool.root
    and type(client.config.cmd) == "table"
    and client.config.cmd[1] == tool.command
    and vim.deep_equal(client.config.cmd_env, tool.env)
end

---@return vim.lsp.Client?
function M.sync(buf, tool)
  local current
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf, name = "oxlint", _uninitialized = true })) do
    if M.matches(client, tool) then
      current = client
    else
      vim.lsp.buf_detach_client(buf, client.id)
      if not next(client.attached_buffers) then
        client:stop()
      end
    end
  end
  if current or not tool or not vim.lsp.is_enabled("oxlint") then
    return current
  end
  local config = vim.tbl_extend("force", vim.lsp.config.oxlint, { root_dir = tool.root })
  local id = vim.lsp.start(config, { bufnr = buf, reuse_client = config.reuse_client })
  return id and vim.lsp.get_client_by_id(id)
end

function M.config_written(path)
  for _, client in ipairs(vim.lsp.get_clients({ name = "oxlint" })) do
    if
      not vim.tbl_get(client.capabilities, "workspace", "didChangeWatchedFiles", "dynamicRegistration")
      and vim.fs.relpath(client.config.root_dir, path)
    then
      client:notify("workspace/didChangeWatchedFiles", {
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

---@type conform.FormatterConfigOverride
M.fixer = {
  inherit = false,
  condition = function(_, ctx)
    return vim.lsp.is_enabled("oxlint") and M.tool(ctx.buf) ~= nil
  end,
  format = function(_, ctx, lines, callback)
    local buf = ctx.buf
    local client = M.sync(buf, M.tool(buf))
    if not client then
      return callback(nil, lines)
    end
    if not vim.deep_equal(lines, vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
      return callback(nil, lines)
    end
    local tick = vim.api.nvim_buf_get_changedtick(buf)
    local doc = { uri = vim.uri_from_bufnr(buf) }
    local function unchanged()
      return vim.api.nvim_buf_is_loaded(buf) and tick == vim.api.nvim_buf_get_changedtick(buf)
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
        callback("Oxlint request failed: " .. method)
      end
    end

    local function fix(diagnostics)
      request("textDocument/codeAction", {
        textDocument = doc,
        range = {
          start = { line = 0, character = 0 },
          ["end"] = { line = #lines - 1, character = vim.str_utfindex(lines[#lines], client.offset_encoding) },
        },
        context = { only = { "source.fixAll.oxc" }, diagnostics = diagnostics },
      }, function(actions)
        for _, action in ipairs(actions or {}) do
          local edit = action.kind == "source.fixAll.oxc" and action.edit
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

    local deadline = vim.uv.now() + 2500
    local function analyze()
      if not unchanged() then
        return callback(nil, lines)
      elseif client:is_stopped() or (not client.initialized and vim.uv.now() >= deadline) then
        return callback("Oxlint did not initialize")
      elseif not client.initialized then
        vim.defer_fn(analyze, 20)
      elseif client:supports_method("textDocument/diagnostic", buf) then
        -- Oxlint builds its fix list when it analyzes this version of the document.
        request("textDocument/diagnostic", { textDocument = doc }, function(report)
          if report and report.items and #report.items == 0 then
            return callback(nil, lines)
          end
          fix(report and report.items or {})
        end)
      else
        fix({})
      end
    end
    analyze()
  end,
}

return M
