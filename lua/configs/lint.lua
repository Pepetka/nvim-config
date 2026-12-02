local lint = require("lint")
local tools = require("utils.js_tools")
local oxlint = require("utils.oxlint")

lint.linters_by_ft = {
  go = { "golangcilint" },
  python = { "ruff" },
  markdown = { "markdownlint" },
  sh = { "shellcheck" },
  bash = { "shellcheck" },
  zsh = { "shellcheck" },
}

vim.lsp.enable("oxlint")

local active, jobs = {}, {}
local function select_linter(buf, name)
  local job = jobs[buf]
  jobs[buf] = nil
  if job and not job:is_closing() then
    job:kill(15)
  end
  if active[buf] and active[buf] ~= name then
    vim.diagnostic.reset(lint.get_namespace(active[buf]), buf)
  end
  active[buf] = name
end

local function lint_js(buf, filename, project, name)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local input = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. (vim.bo[buf].eol and "\n" or "")
  local job
  job = tools.run_lint(name, project, filename, input, false, function(err, stdout)
    if jobs[buf] ~= job then
      return
    end
    jobs[buf] = nil
    if not vim.api.nvim_buf_is_loaded(buf) or vim.api.nvim_buf_get_changedtick(buf) ~= tick then
      return
    end
    local definition = name == "bun_lint" and "eslint" or "eslint_d"
    local diagnostics = err and { { lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, message = err } }
      or require("lint.linters." .. definition).parser(stdout, buf)
    for _, diagnostic in ipairs(diagnostics) do
      diagnostic.source = name == "bun_lint" and "bun lint" or name
    end
    vim.diagnostic.set(lint.get_namespace(name), buf, diagnostics)
  end)
  jobs[buf] = job
end

local function run(buf)
  local ft = vim.bo[buf].filetype
  local filename = vim.api.nvim_buf_get_name(buf)
  local eligible = not vim.b[buf].bigfile
    and vim.bo[buf].buftype == ""
    and ft ~= ""
    and not filename:find("/node_modules/", 1, true)
  local js = eligible and vim.tbl_contains(tools.filetypes, ft)
  local project = js and filename ~= "" and tools.for_buffer(buf)
  local name = project and tools.linter(project, ft) or nil
  select_linter(buf, name ~= "oxlint" and name or nil)
  oxlint.sync(buf, name == "oxlint" and oxlint.tool(buf) or nil)
  if name and name ~= "oxlint" then
    lint_js(buf, filename, project, name)
  elseif eligible and not js then
    vim.api.nvim_buf_call(buf, function()
      lint.try_lint()
    end)
  end
end

local generation = {}
local function schedule(buf)
  generation[buf] = (generation[buf] or 0) + 1
  local current = generation[buf]
  vim.defer_fn(function()
    if generation[buf] == current and vim.api.nvim_buf_is_loaded(buf) then
      run(buf)
    end
  end, 250)
end

local group = vim.api.nvim_create_augroup("NvimLint", { clear = true })
vim.api.nvim_create_autocmd(
  { "BufWritePost", "BufReadPost", "BufFilePost", "BufEnter", "FileType", "InsertLeave", "TextChanged" },
  {
    group = group,
    callback = function(args)
      if
        (args.event ~= "BufEnter" and args.event ~= "BufFilePost")
        or vim.tbl_contains(tools.filetypes, vim.bo[args.buf].filetype)
      then
        schedule(args.buf)
      end
      if args.event == "BufWritePost" and tools.is_marker(vim.fs.basename(args.file)) then
        tools.clear()
        local path = vim.api.nvim_buf_get_name(args.buf)
        oxlint.config_written(path)
        local dir = vim.fs.dirname(path)
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          if
            buf ~= args.buf
            and vim.api.nvim_buf_is_loaded(buf)
            and vim.tbl_contains(tools.filetypes, vim.bo[buf].filetype)
            and vim.fs.relpath(dir, vim.api.nvim_buf_get_name(buf))
          then
            schedule(buf)
          end
        end
      end
    end,
  }
)

vim.api.nvim_create_autocmd("BufWipeout", {
  group = group,
  callback = function(args)
    generation[args.buf] = nil
    select_linter(args.buf, nil)
  end,
})
