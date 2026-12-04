local api = vim.api
local group = api.nvim_create_augroup("VtslsPendingDefinition", { clear = true })
local project_files = setmetatable({}, { __mode = "k" })
local pending

local local_lookup_delay_ms = 100
local lexical_kinds = { parameter = true, ["local var"] = true, ["local function"] = true, const = true, let = true }

local function cancel()
  if pending then
    pending = nil
    api.nvim_clear_autocmds({ group = group })
  end
end

return function()
  local buf = api.nvim_get_current_buf()
  local client = vim.lsp.get_clients({ bufnr = buf, name = "vtsls" })[1]
  if not client then
    cancel()
    return vim.lsp.buf.definition()
  end
  local file = api.nvim_buf_get_name(buf)
  local files = project_files[client]
  if
    not next(client.progress.pending) and (vim.b[buf].vtsls_definition_ready == client.id or (files and files[file]))
  then
    cancel()
    return vim.lsp.buf.definition()
  end

  local win = api.nvim_get_current_win()
  local cursor = api.nvim_win_get_cursor(win)
  local tick = api.nvim_buf_get_changedtick(buf)
  local origin = { client.id, buf, win, cursor, tick }
  if vim.deep_equal(pending, origin) then
    return
  end
  cancel()
  pending = origin
  api.nvim_create_autocmd({ "CursorMoved", "BufLeave", "WinLeave", "InsertEnter" }, {
    group = group,
    buffer = buf,
    callback = function(event)
      if event.event ~= "CursorMoved" or not vim.deep_equal(api.nvim_win_get_cursor(0), cursor) then
        cancel()
      end
    end,
  })

  local function jump()
    if pending ~= origin then
      return
    end
    cancel()
    if
      api.nvim_get_current_win() == win
      and api.nvim_get_current_buf() == buf
      and api.nvim_buf_get_changedtick(buf) == tick
      and vim.deep_equal(api.nvim_win_get_cursor(win), cursor)
      and api.nvim_get_mode().mode == "n"
      and client.attached_buffers[buf]
      and not client:is_stopped()
    then
      vim.lsp.buf.definition()
    end
  end

  local function request(command, args, callback)
    return client:request("workspace/executeCommand", {
      command = "typescript.tsserverRequest",
      arguments = { command, args },
    }, callback, buf)
  end

  local pos = vim.lsp.util.make_position_params(win, "utf-16").position
  local collect_files = not files
  if collect_files then
    files = {}
    project_files[client] = files
  end
  local sent = request("projectInfo", { file = file, needFileNameList = collect_files }, function(_, result)
    if type(result) == "table" and result.success and client.attached_buffers[buf] and api.nvim_buf_is_valid(buf) then
      vim.b[buf].vtsls_definition_ready = client.id
      if collect_files and type(result.body) == "table" and type(result.body.fileNames) == "table" then
        for _, path in ipairs(result.body.fileNames) do
          if not path:find("/node_modules/", 1, true) then
            files[path] = true
          end
        end
      end
    end
    jump()
  end)
  if not sent then
    return jump()
  end

  -- Ask the syntax server about local bindings only while the semantic request is still pending.
  vim.defer_fn(function()
    if pending == origin then
      request("quickinfo", { file = file, line = pos.line + 1, offset = pos.character + 1 }, function(_, result)
        if type(result) == "table" and type(result.body) == "table" and lexical_kinds[result.body.kind] then
          jump()
        end
      end)
    end
  end, local_lookup_delay_ms)
end
