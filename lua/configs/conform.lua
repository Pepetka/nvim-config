local conform = require("conform")
local map = vim.keymap.set
local map_opts = require("utils.map_opts")
local bun = require("utils.bun")
local tools = require("utils.js_tools")

local function js_formatters(bufnr)
  local project = tools.for_buffer(bufnr)
  local formatters = { tools.formatter(project) or "prettierd" }
  local lint = tools.linter(project, vim.bo[bufnr].filetype)
  if lint then
    table.insert(formatters, 1, lint == "bun_lint" and "bun_lint_fix" or lint)
    if lint == "oxlint" then
      formatters.timeout_ms = 3000
    end
  end
  return formatters
end

local function prettier_formatter(bufnr)
  return { tools.formatter(tools.for_buffer(bufnr)) or "prettierd" }
end

local function bun_formatter(bufnr)
  local root = tools.for_buffer(bufnr).bun_root
  local command = root and bun.command("fmt")
  if command then
    return {
      command = command,
      args = { "fmt", "--no-script", "--stdin-filepath", "$FILENAME" },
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
        tools.run_lint("bun_lint", project, ctx.filename, input, true, function(err, stdout)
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
  python = { "ruff_format", "black", stop_after_first = true },
  css = prettier_formatter,
  scss = prettier_formatter,
  html = prettier_formatter,
  json = function(bufnr)
    local tool = tools.formatter(tools.for_buffer(bufnr))
    return tool and { tool } or { "jq", "prettierd", stop_after_first = true }
  end,
  jsonc = prettier_formatter,
  yaml = prettier_formatter,
  markdown = prettier_formatter,
  toml = function(bufnr)
    local project = tools.for_buffer(bufnr)
    return { project.bun_root and tools.formatter(project) or "trim_whitespace" }
  end,
  sh = { "shfmt" },
  bash = { "shfmt" },
  zsh = { "shfmt" },
  ["_"] = { "trim_whitespace" },
}
for _, ft in ipairs(tools.filetypes) do
  formatters_by_ft[ft] = js_formatters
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
    return { lsp_format = "fallback" }
  end,

  formatters = {
    oxlint = require("utils.oxlint").fixer,
    oxfmt = project_formatter("oxfmt"),
    eslint_d = project_formatter("eslint"),
    bun_fmt = bun_formatter,
    bun_lint_fix = bun_lint_fixer,
    shfmt = {
      prepend_args = { "-i", "2" },
    },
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
