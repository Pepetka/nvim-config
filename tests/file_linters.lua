local api = vim.api
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.cmd.packadd("conform.nvim")
vim.cmd.packadd("nvim-lint")
vim.env.PATH = vim.env.PATH .. ":" .. vim.fn.stdpath("data") .. "/mason/bin"
local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
local root = assert(vim.uv.fs_realpath(tmp))
vim.env.XDG_STATE_HOME = vim.fn.tempname()
vim.env.XDG_CACHE_HOME = root .. "/cache"
vim.env.GOCACHE = root .. "/go-cache"
vim.env.GOLANGCI_LINT_CACHE = root .. "/lint-cache"
vim.o.swapfile = false
require("configs.conform")
require("configs.lint")

local function put(path, lines)
  local filename = root .. "/" .. path
  vim.fn.mkdir(vim.fs.dirname(filename), "p")
  assert(vim.fn.writefile(lines or {}, filename) == 0)
  return filename
end

local function open(path, ft)
  vim.cmd.edit(vim.fn.fnameescape(path))
  vim.bo.filetype = ft
  return api.nvim_get_current_buf()
end

local function messages(buf)
  return vim.tbl_map(function(d)
    return d.message
  end, vim.diagnostic.get(buf))
end

local runs, published = {}, {}
local lint = require("lint")
local try_lint = lint.try_lint
---@diagnostic disable-next-line: duplicate-set-field
lint.try_lint = function(name, opts)
  local buf = api.nvim_get_current_buf()
  runs[buf] = (runs[buf] or 0) + 1
  return try_lint(name, opts)
end
api.nvim_create_autocmd("DiagnosticChanged", {
  callback = function(ev)
    published[ev.buf] = (published[ev.buf] or 0) + 1
  end,
})

local function refreshed(buf, after)
  assert(
    vim.wait(30000, function()
      return (published[buf] or 0) > (after or 0) and #lint.get_running(buf) == 0
    end, 20),
    "no completed lint for " .. api.nvim_buf_get_name(buf)
  )
end

local function edit(buf, lines)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  api.nvim_exec_autocmds("TextChanged", { buffer = buf })
end

local ok, err = xpcall(function()
  put("repo/.git/HEAD")
  local mdconfig = put("repo/.markdownlint.json", { '{"default":false,"MD018":true}' })
  local md = open(put("repo/sub/space name.md", { "#Heading" }), "markdown")
  refreshed(md)
  assert(#messages(md) == 1 and messages(md)[1]:find("MD018"), vim.inspect(messages(md)))
  for _, event in ipairs({ "BufEnter", "InsertLeave", "TextChanged" }) do
    api.nvim_exec_autocmds(event, { buffer = md })
  end
  vim.wait(400, function()
    return false
  end)
  assert(runs[md] == 1, "unchanged Markdown started another process")
  local config = open(mdconfig, "json")
  edit(config, { '{"default":false}' })
  local previous = published[md]
  vim.cmd.write()
  refreshed(md, previous)
  assert(#messages(md) == 0, "saving the config did not refresh the open Markdown file")

  local rules = put("shared/markdown.cjs", { "module.exports = { default: false, MD018: true }" })
  assert(vim.uv.fs_symlink(rules, root .. "/repo/sub/.markdownlint.cjs"))
  local linked = open(put("repo/sub/linked.md", { "#Heading" }), "markdown")
  refreshed(linked)
  assert(#messages(linked) == 1 and messages(linked)[1]:find("MD018"), "nearest symlinked Markdown config was ignored")

  local pyfile = put("repo/sub/example.py", { "answer = 42" })
  local py = open(pyfile, "python")
  refreshed(py)
  previous = published[py]
  edit(py, { "answer = missing" })
  refreshed(py, previous)
  assert(
    vim.diagnostic.get(py)[1].code == "F821" and vim.fn.readfile(pyfile)[1] == "answer = 42",
    "unsaved Ruff diagnostic"
  )
  previous = published[py]
  edit(py, { "answer = 43" })
  refreshed(py, previous)
  assert(#messages(py) == 0, "stale Ruff diagnostic")

  put("repo/.editorconfig", { "root = true", "[*.sh]", "indent_style = space", "indent_size = 4" })
  local shfile = put("repo/sub/space name.sh", { "#!/bin/sh", "if true; then", "echo $foo", "fi" })
  local sh = open(shfile, "sh")
  refreshed(sh)
  assert(#messages(sh) > 0, "ShellCheck did not check the file with spaces")
  edit(sh, { "#!/bin/sh", "if true; then", 'echo "ok"', "fi" })
  api.nvim_exec_autocmds("InsertLeave", { buffer = sh })
  vim.wait(400, function()
    return false
  end)
  assert(runs[sh] == 1, "ShellCheck read the old file on disk after an edit")
  previous = published[sh]
  vim.cmd.write()
  refreshed(sh, previous)
  assert(#messages(sh) == 0 and vim.fn.readfile(shfile)[3] == '    echo "ok"', "ShellCheck/shfmt save")

  local zsh = open(put("repo/test.zsh", { "#!/bin/zsh", "print -rl -- ${(k)parameters}" }), "zsh")
  refreshed(zsh)
  assert(#messages(zsh) == 0, "valid zsh was rejected")
  previous = published[zsh]
  edit(zsh, { "if true; then", "print missing" })
  refreshed(zsh, previous)
  local diagnostic = vim.diagnostic.get(zsh)[1]
  assert(
    diagnostic and diagnostic.source == "zsh" and diagnostic.message:match("parse error"),
    vim.inspect(messages(zsh))
  )

  local module = put("shared/go.mod", { "module example.com/check", "", "go 1.24" })
  put("repo/module/internal/sibling.go", { "package internal", "const sibling = 3" })
  assert(vim.uv.fs_symlink(module, root .. "/repo/module/go.mod"))
  local gofile =
    put("repo/module/internal/main.go", { "package internal", "func Value() int { return sibling + missing }" })
  local go = open(gofile, "go")
  refreshed(go)
  local result = table.concat(messages(go), "\n")
  assert(result:find("undefined: missing", 1, true) and not result:find("undefined: sibling", 1, true), result)
  edit(go, { "package internal", "func Value() int { return sibling }" })
  vim.wait(400, function()
    return false
  end)
  assert(runs[go] == 1, "golangci-lint rechecked an unsaved Go file")
  previous = published[go]
  vim.cmd.write()
  refreshed(go, previous)
  assert(#messages(go) == 0, vim.inspect(messages(go)))
end, debug.traceback)
vim.fn.delete(root, "rf")
assert(ok, err)
print("Go, Markdown, Python and shell formatting and diagnostics passed")
