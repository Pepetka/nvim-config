local conform = require("conform")
local map = vim.keymap.set
local map_opts = require("utils.map_opts")
local bun = require("utils.bun")
local tools = require("utils.js_tools")
local lint_lsp = require("utils.js_lint_lsp")

local function js_formatters(bufnr)
  local project = tools.for_buffer(bufnr)
  local ft = vim.bo[bufnr].filetype
  local formatter = tools.formatter(project, ft)
  local formatters = { formatter, lsp_format = "never" }
  local lint = tools.linter(project, ft)
  if lint then
    table.insert(formatters, 1, lint == "bun_lint" and "bun_lint_fix" or lint)
  end
  if ft == "svelte" and not formatter then
    formatters.lsp_format, formatters.name = "last", "svelte"
  end
  if lint == "eslint" then
    formatters.timeout_ms = 5000
  elseif lint == "oxlint" or formatter == "prettierd" or ft == "svelte" then
    formatters.timeout_ms = 3000
  end
  return formatters
end

local function prettier_formatter(bufnr)
  local name = tools.formatter(tools.for_buffer(bufnr))
  return { name, lsp_format = "never", timeout_ms = name == "prettierd" and 3000 or nil }
end

local function bun_formatter(bufnr)
  local project = tools.for_buffer(bufnr)
  local root = project.bun_root
  local command = root and bun.command("fmt")
  if command then
    local args = { "fmt", "--no-script", "--stdin-filepath", "$FILENAME" }
    if not project.prettier and not project.oxfmt then
      args[#args + 1] = "--no-config"
    end
    return {
      command = command,
      args = args,
      cwd = function()
        return root
      end,
    }
  end
end

local function bun_lint_fixer(bufnr)
  local project = tools.for_buffer(bufnr)
  if project.bun_root and bun.command("lint") then
    return {
      format = function(_, ctx, lines, callback)
        local eol = vim.bo[ctx.buf].eol
        local input = table.concat(lines, "\n") .. (eol and "\n" or "")
        bun.lint(project.bun_root, ctx.filename, input, true, function(err, stdout)
          if err then
            return callback(err)
          end
          local ok, report = pcall(vim.json.decode, stdout)
          if not ok or type(report) ~= "table" then
            return callback("Could not read bun lint JSON output")
          end
          local output = type(report[1]) == "table" and report[1].output
          if type(output) == "string" then
            return callback(nil, vim.split(eol and output:gsub("\n$", "") or output, "\n", { plain = true }))
          end
          return callback(nil, lines)
        end)
      end,
    }
  end
end

local function project_formatter(name)
  return function(bufnr)
    local tool = tools.for_buffer(bufnr)[name]
    if tool then
      return {
        command = tool.command,
        env = tool.env,
        cwd = function()
          return tool.root
        end,
      }
    end
  end
end

local formatters_by_ft = {
  lua = { "stylua" },
  go = { "goimports", "gofumpt" },
  gomod = { "trim_whitespace", lsp_format = "prefer", name = "gopls" },
  gowork = { "trim_whitespace", lsp_format = "prefer", name = "gopls" },
  python = { "ruff_format", "black", stop_after_first = true, timeout_ms = 2000 },
  css = prettier_formatter,
  scss = prettier_formatter,
  html = prettier_formatter,
  json = function(bufnr)
    local formatters = prettier_formatter(bufnr)
    if not formatters[1] or formatters[1] == "prettierd" then
      table.insert(formatters, 1, "jq")
      formatters.stop_after_first = true
    end
    return formatters
  end,
  jsonc = prettier_formatter,
  yaml = prettier_formatter,
  markdown = prettier_formatter,
  toml = function(bufnr)
    local project = tools.for_buffer(bufnr)
    local formatter = project.bun_root and tools.formatter(project)
    return { (formatter == "oxfmt" or formatter == "bun_fmt") and formatter or "trim_whitespace" }
  end,
  sh = { "shfmt" },
  bash = { "shfmt" },
  zsh = { "shfmt" },
  ["_"] = { "trim_whitespace" },
}
for _, ft in ipairs(tools.filetypes) do
  formatters_by_ft[ft] = js_formatters
end

local function await_lsp_formatter(buf, name)
  if not vim.lsp.is_enabled(name) then
    return
  end
  local filter = { name = name, bufnr = buf, _uninitialized = true }
  local client = vim.lsp.get_clients(filter)[1]
  if not client then
    -- FileType may have scheduled the native client start immediately before :write.
    vim.wait(50, function()
      client = vim.lsp.get_clients(filter)[1]
      return client ~= nil
    end, 5)
  end
  if client and not client.initialized then
    vim.wait(3000, function()
      return client.initialized or client:is_stopped()
    end, 10)
  end
end

conform.setup({
  formatters_by_ft = formatters_by_ft,

  default_format_opts = {
    lsp_format = "fallback",
    timeout_ms = 500,
  },

  format_on_save = function(bufnr)
    if vim.b[bufnr].bigfile then
      return
    end
    if vim.bo[bufnr].filetype == "sql" then
      return
    end
    if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
      return
    end
    local ft = vim.bo[bufnr].filetype
    if ft == "svelte" and not tools.formatter(tools.for_buffer(bufnr), ft) then
      await_lsp_formatter(bufnr, "svelte")
    elseif ft == "gomod" or ft == "gowork" then
      await_lsp_formatter(bufnr, "gopls")
    end
    return {}
  end,

  formatters = {
    oxlint = lint_lsp.fixer("oxlint"),
    eslint = lint_lsp.fixer("eslint"),
    oxfmt = project_formatter("oxfmt"),
    prettierd = project_formatter("prettier"),
    bun_fmt = bun_formatter,
    bun_lint_fix = bun_lint_fixer,
  },

  notify_on_error = true,
  notify_no_formatters = false,
})

vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"

map({ "n", "v" }, "<leader>lf", function()
  conform.format({ async = true })
end, map_opts("Edit: Format buffer"))

vim.api.nvim_create_user_command("FormatDisable", function(opts)
  if opts.bang then
    vim.b.disable_autoformat = true
  else
    vim.g.disable_autoformat = true
  end
  vim.notify("Autoformat disabled" .. (opts.bang and " (buffer)" or " (global)"), vim.log.levels.WARN)
end, { desc = "Disable autoformat-on-save", bang = true })

vim.api.nvim_create_user_command("FormatEnable", function(opts)
  if opts.bang then
    vim.b.disable_autoformat = false
  else
    vim.g.disable_autoformat = false
  end
  vim.notify("Autoformat enabled" .. (opts.bang and " (buffer)" or " (global)"), vim.log.levels.INFO)
end, { desc = "Re-enable autoformat-on-save", bang = true })

vim.api.nvim_create_user_command("FormatStatus", function()
  local bufnr = vim.api.nvim_get_current_buf()
  local reason
  if vim.b[bufnr].bigfile then
    reason = "big file"
  elseif vim.bo[bufnr].filetype == "sql" then
    reason = "SQL buffer"
  elseif vim.g.disable_autoformat then
    reason = "disabled globally"
  elseif vim.b[bufnr].disable_autoformat then
    reason = "disabled for this buffer"
  end

  local configured = {}
  for _, name in ipairs(conform.list_formatters_for_buffer(bufnr)) do
    local info = conform.get_formatter_info(name, bufnr)
    configured[#configured + 1] = name
      .. (info.available and "" or " (unavailable: " .. (info.available_msg or "unknown") .. ")")
  end
  local active, lsp = conform.list_formatters_to_run(bufnr)
  local names = vim.tbl_map(function(info)
    return info.name
  end, active)
  if lsp then
    names[#names + 1] = "LSP"
  end

  vim.notify(
    string.format(
      "Autoformat: %s\nConfigured: %s\nAvailable for this buffer: %s",
      reason or "enabled",
      #configured > 0 and table.concat(configured, ", ") or "none",
      #names > 0 and table.concat(names, ", ") or "none"
    ),
    vim.log.levels.INFO
  )
end, { desc = "Show formatting status for the current buffer" })

map("n", "<leader>lF", "<cmd>FormatStatus<cr>", map_opts("Edit: Show formatting status"))
