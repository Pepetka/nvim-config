local lint = require("lint")
local M = {}

local markdown_configs = {
  ".markdownlint.jsonc",
  ".markdownlint.json",
  ".markdownlint.yaml",
  ".markdownlint.yml",
  ".markdownlint.cjs",
  ".markdownlint.js",
  ".markdownlint.toml",
  ".markdownlintrc",
}
local go_configs = { "go.mod", "go.work" }

function M.config_linter(name)
  if vim.tbl_contains(markdown_configs, name) then
    return "markdownlint"
  elseif vim.tbl_contains(go_configs, name) or name:match("^%.golangci%.") then
    return "golangcilint"
  elseif name == "ruff.toml" or name == ".ruff.toml" or name == "pyproject.toml" then
    return "ruff"
  elseif name == ".shellcheckrc" or name == "shellcheckrc" then
    return "shellcheck"
  end
end

local function nearest(dir, names)
  local stop = vim.fs.root(dir, ".git")
  return vim.fs.find(
    names,
    { path = dir, upward = true, stop = stop and vim.fs.dirname(stop), type = "file", follow = true }
  )[1]
end

lint.linters.zsh = {
  cmd = "zsh",
  args = { "-fn" },
  stdin = true,
  ignore_exitcode = true,
  stream = "stderr",
  parser = function(output, buf)
    local diagnostics = {}
    for line in output:gmatch("[^\n]+") do
      local row, message = line:match("^zsh:(%d+): (.*)")
      table.insert(diagnostics, {
        lnum = math.min(vim.api.nvim_buf_line_count(buf) - 1, math.max(0, (tonumber(row) or 1) - 1)),
        col = 0,
        message = message or line:gsub("^zsh: ", ""),
        source = "zsh",
        severity = vim.diagnostic.severity.ERROR,
      })
    end
    return diagnostics
  end,
}

function M.run(buf, name, filename, current)
  vim.api.nvim_buf_call(buf, function()
    lint.try_lint(name, {
      wrap_linter = function(linter)
        local dir = filename ~= "" and vim.fs.dirname(filename) or vim.fn.getcwd()
        local cwd = dir
        if name == "golangcilint" then
          local module = nearest(dir, go_configs)
          cwd = module and vim.fs.dirname(module) or dir
          linter.args[#linter.args] = module and dir or filename
        elseif name == "markdownlint" then
          local config = nearest(dir, markdown_configs)
          if config then
            cwd = vim.fs.dirname(config)
            if config:match("%.c?js$") or config:match("%.toml$") then
              vim.list_extend(linter.args, { "--config", config })
            end
          end
        elseif name == "shellcheck" then
          linter.stdin = false
          linter.append_fname = false
          linter.args[#linter.args] = filename
        end
        -- nvim-lint's cwd option temporarily changes the editor's directory in BufWritePre.
        if cwd ~= vim.fn.getcwd() then
          linter.args = vim.list_extend({ "-C", cwd, linter.cmd }, linter.args)
          linter.cmd = "env"
        end
        local parse = linter.parser
        linter.parser = function(output)
          return current() and parse(output, buf, cwd) or {}
        end
        return linter
      end,
    })
  end)
end

return M
