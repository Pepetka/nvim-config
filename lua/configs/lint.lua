local lint = require("lint")
local bun = require("utils.bun")
local tools = require("utils.js_tools")
local lsp = require("utils.js_lint_lsp")
local files = require("utils.file_linters")

lint.linters_by_ft = {
  go = { "golangcilint" },
  python = { "ruff" },
  markdown = { "markdownlint" },
  sh = { "shellcheck" },
  bash = { "shellcheck" },
  zsh = { "zsh" },
}

vim.lsp.enable({ "oxlint", "eslint" })

local states = {}
local function stop_job(state)
  local job = state.job
  state.job = nil
  if job and not job:is_closing() then
    job:kill(15)
  end
end

local function run(buf, state, disk, force)
  local ft = vim.bo[buf].filetype
  local filename = vim.api.nvim_buf_get_name(buf)
  local eligible = not vim.b[buf].bigfile and vim.bo[buf].buftype == "" and not filename:find("/node_modules/", 1, true)
  local js = eligible and vim.tbl_contains(tools.filetypes, ft)
  local project = js and tools.for_buffer(buf)
  local name = project and tools.linter(project, ft) or eligible and (lint.linters_by_ft[ft] or {})[1]
  local previous = state.name
  if js or previous == "oxlint" or previous == "eslint" then
    for _, server in ipairs({ "oxlint", "eslint" }) do
      lsp.sync(buf, server, project and name == server and project[server] or nil)
    end
  end
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local root = project and project.bun_root or nil
  local changed = previous ~= name or state.filename ~= filename or state.root ~= root
  if changed and previous then
    stop_job(state)
    vim.diagnostic.reset(lint.get_namespace(previous), buf)
  end
  state.name, state.filename, state.root = name, filename, root
  if not name or name == "oxlint" or name == "eslint" then
    return
  end
  local from_disk = name == "golangcilint" or name == "shellcheck"
  if from_disk and (filename == "" or vim.fn.filereadable(filename) == 0) then
    return
  end
  if not force and not changed and not (from_disk and disk or not from_disk and state.tick ~= tick) then
    return
  end
  state.tick = tick
  local function current()
    return states[buf] == state
      and state.name == name
      and state.filename == filename
      and vim.api.nvim_buf_is_loaded(buf)
      and (from_disk or vim.api.nvim_buf_get_changedtick(buf) == tick)
  end
  if name ~= "bun_lint" then
    files.run(buf, name, filename, current)
    return
  end
  stop_job(state)
  local input = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. (vim.bo[buf].eol and "\n" or "")
  local job
  job = bun.lint(root, filename, input, false, function(err, stdout)
    if state.job ~= job or not current() then
      return
    end
    state.job = nil
    local diagnostics = err and { { lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, message = err } }
      or require("lint.linters.eslint").parser(stdout, buf)
    for _, diagnostic in ipairs(diagnostics) do
      diagnostic.source = "bun lint"
    end
    vim.diagnostic.set(lint.get_namespace(name), buf, diagnostics)
  end)
  state.job = job
end

local function schedule(buf, disk, force)
  local state = states[buf] or {}
  states[buf] = state
  state.disk = state.disk or disk
  state.force = state.force or force
  if state.timer and not state.timer:is_closing() then
    state.timer:stop()
    state.timer:close()
  end
  local timer
  timer = vim.defer_fn(function()
    if states[buf] == state and state.timer == timer and vim.api.nvim_buf_is_loaded(buf) then
      local pending_disk, pending_force = state.disk, state.force
      state.timer, state.disk, state.force = nil, nil, nil
      run(buf, state, pending_disk, pending_force)
    end
  end, 250)
  state.timer = timer
end

local group = vim.api.nvim_create_augroup("NvimLint", { clear = true })
vim.api.nvim_create_autocmd(
  { "BufWritePost", "BufReadPost", "BufFilePost", "BufEnter", "FileType", "InsertLeave", "TextChanged" },
  {
    group = group,
    callback = function(args)
      local buf, ft = args.buf, vim.bo[args.buf].filetype
      local disk = args.event == "BufReadPost" or args.event == "BufWritePost"
      local from_disk = ft == "go" or ft == "sh" or ft == "bash"
      if lint.linters_by_ft[ft] or vim.tbl_contains(tools.filetypes, ft) or states[buf] then
        if not from_disk or disk or args.event == "FileType" or args.event == "BufFilePost" then
          schedule(buf, disk)
        end
      end
      if args.event ~= "BufWritePost" then
        return
      end
      local path = vim.api.nvim_buf_get_name(buf)
      local marker = vim.fs.basename(path)
      local kind, target = tools.marker(marker), files.config_linter(marker)
      if kind then
        tools.clear()
      end
      local js_config = kind == "lint"
      if not js_config and not target then
        return
      end
      if js_config then
        lsp.config_written(path)
      end
      local dir = vim.fs.dirname(path)
      for _, other in ipairs(vim.api.nvim_list_bufs()) do
        if other ~= buf and vim.api.nvim_buf_is_loaded(other) then
          local other_ft = vim.bo[other].filetype
          if
            (
              js_config and vim.tbl_contains(tools.filetypes, other_ft)
              or target and vim.tbl_contains(lint.linters_by_ft[other_ft] or {}, target)
            ) and vim.fs.relpath(dir, vim.api.nvim_buf_get_name(other))
          then
            schedule(other, false, true)
          end
        end
      end
    end,
  }
)

vim.api.nvim_create_autocmd("BufWipeout", {
  group = group,
  callback = function(args)
    local state = states[args.buf]
    states[args.buf] = nil
    if state then
      stop_job(state)
      if state.timer and not state.timer:is_closing() then
        state.timer:stop()
        state.timer:close()
      end
    end
  end,
})
