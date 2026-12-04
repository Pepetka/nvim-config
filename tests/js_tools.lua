local host = vim.fn.getcwd()
local root = vim.fn.tempname()
vim.fn.mkdir(root, "p")
root = assert(vim.uv.fs_realpath(root))
vim.env.XDG_STATE_HOME = vim.fn.tempname()
vim.env.XDG_CACHE_HOME = vim.fn.tempname()
vim.opt.rtp:prepend(host)
vim.cmd.packadd("conform.nvim")
vim.cmd.packadd("nvim-lint")
vim.env.PATH = vim.env.PATH .. ":" .. vim.fn.stdpath("data") .. "/mason/bin"
vim.o.swapfile = false
vim.lsp.config("*", { capabilities = { workspace = { didChangeWatchedFiles = { dynamicRegistration = false } } } })
require("configs.conform")
require("configs.lint")
local conform = require("conform")
local api = vim.api

local function put(path, ...)
  local name = root .. "/" .. path
  vim.fn.mkdir(vim.fs.dirname(name), "p")
  assert(vim.fn.writefile({ ... }, name) == 0)
  return name
end

local function open(name, ft)
  vim.cmd.edit(vim.fn.fnameescape(name))
  vim.bo.filetype = ft or "typescript"
  return api.nvim_get_current_buf()
end

local function change(buf, ...)
  api.nvim_buf_set_lines(buf, 0, -1, false, { ... })
  api.nvim_exec_autocmds("TextChanged", { buffer = buf })
end

local function expect(test, message)
  assert(vim.wait(6000, test, 20), message)
end

local function has_message(buf, pattern)
  for _, diagnostic in ipairs(vim.diagnostic.get(buf)) do
    if diagnostic.message:lower():find(pattern) then
      return true
    end
  end
  return false
end

local ok, err = xpcall(function()
  local help = vim.system({ "bun", "--help" }, { text = true, env = { NO_COLOR = "1", FORCE_COLOR = "0" } }):wait()
  assert(help.code == 0 and help.stdout:match("\n[ \t]+fmt[ \t]"), "Bun with fmt is required")
  local native_lint = help.stdout:match("\n[ \t]+lint[ \t]") ~= nil
  put("repo/.git/HEAD")
  put("outer/.prettierrc", "{}")
  put("outer/.eslintrc.json", "{}")
  put("outer/plain/.git/HEAD")
  put("outer/plain/package.json", '{"devDependencies":{"eslint":"10","prettier":"3"}}')
  local plain = put("outer/plain/src/index.js", "let value={x:1}")
  local plain_buf = open(plain, "javascript")
  assert(vim.tbl_isempty(conform.list_formatters_for_buffer(plain_buf)), "tools leaked into nested Git project")
  vim.cmd.write()
  assert(vim.fn.readfile(plain)[1] == "let value={x:1}", "unconfigured source changed on save")
  put("outer/plain/src/package.json", '{"prettier":{}}')
  require("utils.js_tools").clear()
  assert(vim.deep_equal(conform.list_formatters_for_buffer(plain_buf), { "prettierd" }), "package.json prettier")
  local svelte = open(put("outer/plain/src/App.svelte", "<p>Hello</p>"), "svelte")
  assert(vim.tbl_isempty(conform.list_formatters_for_buffer(svelte)), "Svelte requires a capable formatter")
  put("repo/package.json", '{"devDependencies":{"vite-plus":"1"}}')
  put("repo/vite.config.ts", "export default {}")
  put("repo/child/.git/HEAD")
  put("repo/child/bun.lock")
  put("repo/child/package.json", '{"name":"child"}')
  local eslint_config = put(
    "repo/child/eslint.config.cjs",
    "module.exports = [{ignores:['**/ignored.ts']},{files:['**/*.ts'],rules:{'prefer-const':'error'}}]"
  )
  local pkg = vim.env.ESLINT_TEST_PACKAGE
  if not native_lint and pkg then
    vim.fn.mkdir(root .. "/repo/child/node_modules", "p")
    assert(vim.uv.fs_symlink(pkg, root .. "/repo/child/node_modules/eslint", { dir = true }))
  end
  local name = put("repo/child/src/index.ts", "let value=1; console.log(value);")
  local buf = open(name)
  local expected_lint = native_lint and "bun_lint_fix" or "eslint"
  local formatters = conform.list_formatters_for_buffer(buf)
  assert(vim.deep_equal(formatters, { expected_lint, "bun_fmt" }), vim.inspect(formatters))
  if not native_lint and pkg then
    vim.cmd.write()
    assert(vim.fn.readfile(name)[1] == "const value = 1;", "first save must apply ESLint fixes before Bun formatting")
    change(buf, "let next=2; console.log(next);")
    expect(function()
      return has_message(buf, "never reassigned")
    end, "project ESLint diagnostics")
    vim.cmd.write()
    assert(vim.fn.readfile(name)[1] == "const next = 2;", "project ESLint fix followed by Bun formatting")
    local ignored = put("repo/child/src/ignored.ts", "let untouched=1; console.log(untouched);")
    open(ignored)
    vim.cmd.write()
    assert(vim.fn.readfile(ignored)[1] == "let untouched = 1;", "ESLint fixed an ignored path")
    local second = open(put("repo/child/src/second.ts", "let left=1; console.log(left);"))
    expect(function()
      return has_message(second, "never reassigned")
    end, "ESLint diagnostics in a second buffer")
    local clients = vim.lsp.get_clients({ name = "eslint", bufnr = second })
    assert(#clients == 1 and clients[1].attached_buffers[buf], "one ESLint client per root")
    change(second, "let first=1;", "", "let last=2;", "", "console.log(first,last);")
    local done, format_error
    conform.format({ async = true, bufnr = second, range = { start = { 1, 0 }, ["end"] = { 1, 12 } } }, function(e)
      done, format_error = true, e
    end)
    expect(function()
      return done
    end, "ESLint async range timed out")
    local lines = api.nvim_buf_get_lines(second, 0, -1, false)
    assert(not format_error and lines[1] == "const first = 1;" and lines[3] == "let last=2;", vim.inspect(lines))
    local config = open(eslint_config, "javascript")
    change(config, "module.exports = [{files:['**/*.ts'],rules:{'prefer-const':'off'}}]")
    vim.cmd.write()
    expect(function()
      return not has_message(second, "never reassigned")
    end, "ESLint config written while a buffer is open")
  elseif not native_lint then
    print("Set ESLINT_TEST_PACKAGE to run the ESLint LSP integration")
  end

  put("bare/bun.lock")
  local bare = open(put("bare/index.ts", "export {}"))
  local bare_tools = native_lint and { "bun_lint_fix", "bun_fmt" } or { "bun_fmt" }
  assert(vim.deep_equal(conform.list_formatters_for_buffer(bare), bare_tools), "Bun without ESLint")
  local bare_svelte = open(put("bare/App.svelte", "<p>Hello</p>"), "svelte")
  assert(vim.deep_equal(conform.list_formatters_for_buffer(bare_svelte), { "bun_fmt" }), "bare Bun Svelte")
  put("mixed/bun.lock")
  put("mixed/.oxfmtrc.json", "{}")
  local mixed = open(put("mixed/index.ts", "export {}"))
  local mixed_tools = native_lint and { "bun_lint_fix", "oxfmt" } or { "oxfmt" }
  assert(vim.deep_equal(conform.list_formatters_for_buffer(mixed), mixed_tools), "Oxfmt only overrides formatting")

  put("workspace/yarn.lock")
  put("workspace/package.json", '{"workspaces":["packages/*"],"devDependencies":{"vite-plus":"1"}}')
  put("workspace/packages/app/package.json", '{"name":"app"}')
  put(
    "workspace/packages/app/vite.config.ts",
    [[import {defineConfig} from "vite-plus";]],
    [[export default defineConfig({lint:{rules:{"prefer-const":"error"}},fmt:{singleQuote:true,semi:false}});]]
  )
  local modules = vim.env.VITE_PLUS_NODE_MODULES
  if modules then
    vim.fn.mkdir(root .. "/workspace/node_modules", "p")
    for _, pkg in ipairs({ "vite", "vite-plus", "oxlint", "oxfmt", "tsrs" }) do
      assert(vim.uv.fs_symlink(modules .. "/" .. pkg, root .. "/workspace/node_modules/" .. pkg, { dir = true }))
    end
  end
  local workspace_buf = open(put("workspace/packages/app/src/a.json", "{}"), "json")
  assert(vim.tbl_contains(conform.list_formatters_for_buffer(workspace_buf), "oxfmt"), "workspace Vite+ dependency")
  local info = conform.get_formatter_info("oxfmt", workspace_buf)
  assert(info.cwd == root .. "/workspace/packages/app", vim.inspect(info))
  if modules then
    local source = put("workspace/packages/app/src/cold.ts", [[let value="vite"; export {value};]])
    open(source)
    vim.cmd.write()
    assert(vim.fn.readfile(source)[1] == "const value = 'vite'", "first Vite+ save must fix and format")
  end

  local ignored = put("standalone/src/keep.ts", "let value = 2; export { value };")
  put("standalone/.git/HEAD")
  local binary = vim.fn.exepath("oxlint")
  assert(binary ~= "", "Oxlint is required")
  local gate = root .. "/standalone/ready"
  local launcher = put(
    "standalone/node_modules/.bin/oxlint",
    "#!/bin/sh",
    "while [ ! -f " .. vim.fn.shellescape(gate) .. " ]; do sleep 0.02; done",
    "exec " .. vim.fn.shellescape(binary) .. ' "$@"'
  )
  assert(vim.uv.fs_chmod(launcher, 493))
  local rules = put("standalone/.oxlintrc.json", '{"ignorePatterns":["src/keep.ts"],"rules":{"prefer-const":"error"}}')
  put("standalone/.oxfmtrc.json", '{"ignorePatterns":["src/keep.ts"],"semi":false}')
  local main = put("standalone/src/main.ts", "export const value = 2")
  local start_rpc = vim.lsp.rpc.start
  local observed, version, pulls = nil, nil, 0
  rawset(vim.lsp.rpc, "start", function(cmd, ...)
    local rpc = start_rpc(cmd, ...)
    if cmd[1] == launcher then
      local send = rpc.request
      rawset(rpc, "request", function(method, params, ...)
        if
          observed
          and method == "textDocument/diagnostic"
          and params.textDocument.uri == vim.uri_from_bufnr(observed)
          and vim.lsp.util.buf_versions[observed] == version
        then
          pulls = pulls + 1
        end
        return send(method, params, ...)
      end)
    end
    return rpc
  end)
  open(ignored)
  local completed, startup_error
  conform.format({ async = true }, function(err)
    completed, startup_error = true, err
  end)
  put("standalone/ready")
  expect(function()
    return completed
  end, "cold async format timed out")
  rawset(vim.lsp.rpc, "start", start_rpc)
  assert(not startup_error, tostring(startup_error))
  vim.cmd.write()
  assert(vim.fn.readfile(ignored)[1] == "let value = 2; export { value };", "fix applied to ignored filename")
  local regular = open(main)
  change(regular, "let value = 2; export { value };")
  expect(function()
    return has_message(regular, "never reassigned")
  end, "unsaved Oxlint diagnostics")
  local oxlint = assert(vim.lsp.get_clients({ bufnr = regular, name = "oxlint" })[1])
  local method, doc = "textDocument/diagnostic", { textDocument = { uri = vim.uri_from_bufnr(regular) } }
  observed, version = regular, vim.lsp.util.buf_versions[regular]
  assert(oxlint:request(method, doc, nil, regular))
  vim.cmd.write()
  observed = nil
  assert(pulls == 1, "expected one fresh Oxlint analysis, got " .. pulls)
  assert(vim.fn.readfile(main)[1]:match("^const value = 2$"), "safe fix before Oxfmt on save")
  expect(function()
    return not has_message(regular, "never reassigned")
  end, "stale Oxlint diagnostic after save")

  local shared = require("utils.oxlint_diagnostics")
  local cancelled_reply, completed_save = false, false
  local _, pending = oxlint:request(method, doc, function()
    cancelled_reply = true
  end, regular)
  shared.pull(oxlint, regular, function(err, report)
    completed_save = not err and report and #report.items == 0
  end)
  assert(oxlint:cancel_request(assert(pending)))
  expect(function()
    return completed_save
  end, "cancelling the UI pull also cancelled the save")
  assert(not cancelled_reply, "delivered cancelled UI diagnostics")

  local discarded = false
  shared.pull(oxlint, regular, function(err, _, current)
    discarded = not err and current and not current()
  end)
  change(regular, "export const other = 3")
  expect(function()
    return discarded
  end, "an old response was accepted after a new edit")

  change(regular, "let first = 1", "", "let second = 2", "", "export { first, second }")
  vim.cmd("FormatDisable!")
  vim.cmd.write()
  assert(vim.fn.readfile(main)[1] == "let first = 1", "buffer-local format disable")
  vim.cmd("FormatEnable!")
  local done, format_error
  conform.format({ async = true, bufnr = regular, range = { start = { 1, 0 }, ["end"] = { 1, 13 } } }, function(err)
    done, format_error = true, err
  end)
  expect(function()
    return done
  end, "async range format timed out")
  assert(not format_error, tostring(format_error))
  local lines = api.nvim_buf_get_lines(regular, 0, -1, false)
  assert(lines[1] == "const first = 1" and lines[3] == "let second = 2", vim.inspect(lines))
  assert(vim.fn.readfile(main)[1] == "let first = 1", "manual format wrote to disk")
  expect(function()
    return has_message(regular, "never reassigned")
  end, "remaining fix outside the selection")
  local config_buf = vim.fn.bufadd(rules)
  vim.fn.bufload(config_buf)
  api.nvim_buf_set_lines(config_buf, 0, -1, false, { '{"rules":{"prefer-const":"off"}}' })
  api.nvim_buf_call(config_buf, function()
    vim.cmd.write()
  end)
  expect(function()
    return not has_message(regular, "never reassigned")
  end, "config change in an open workspace")
  vim.cmd.write()

  local typed_modules = vim.env.OXLINT_TEST_NODE_MODULES
  if typed_modules then
    put("typed/package.json", '{"type":"module"}')
    put("typed/tsconfig.json", '{"compilerOptions":{"strict":true,"types":[]},"include":["*.ts"]}')
    put(
      "typed/.oxlintrc.json",
      '{"options":{"typeAware":true},"plugins":["typescript"],',
      '"rules":{"typescript/no-unnecessary-type-assertion":"error"}}'
    )
    assert(vim.uv.fs_symlink(typed_modules, root .. "/typed/node_modules", { dir = true }))
    local dependency = put("typed/types.ts", "export declare const value: string;")
    local assertion = "export const text = value as string;"
    local source = put("typed/index.ts", [[import { value } from "./types";]], assertion)
    local typed = open(source)
    expect(function()
      return has_message(typed, "assertion is unnecessary")
    end, "type-aware Oxlint diagnostics")
    assert(vim.fn.writefile({ "export declare const value: string | number;" }, dependency) == 0)
    vim.cmd.write()
    assert(vim.fn.readfile(source)[2] == assertion, "applied a stale fix after an external write")

    local peer = vim.fn.bufadd(dependency)
    vim.fn.bufload(peer)
    vim.b[peer].disable_autoformat = true
    change(peer, "export declare const value: string;")
    api.nvim_buf_call(peer, function()
      vim.cmd.write()
    end)
    vim.cmd.write()
    assert(vim.fn.readfile(source)[2] == "export const text = value;", "missed a new fix after the dependency changed")
  end

  if native_lint then
    assert(vim.uv.fs_unlink(eslint_config))
    put("repo/child/bunfig.toml", "[lint.rules]", 'no-debugger = "error"', 'prefer-const = "error"')
    local marker = put("repo/child/.oxlintrc.json", '{"rules":{"no-debugger":"error"}}')
    buf = open(name)
    change(buf, "debugger;")
    expect(function()
      return has_message(buf, "debugger") and #vim.lsp.get_clients({ bufnr = buf, name = "oxlint" }) == 1
    end, "standalone Oxlint overrides Bun lint")
    assert(vim.uv.fs_unlink(marker))
    change(buf, "debugger;")
    expect(function()
      local diagnostics = vim.diagnostic.get(buf)
      return #diagnostics == 1 and diagnostics[1].source == "bun lint"
    end, "a tool switch left duplicate diagnostics")
    change(buf, "let value=1; console.log(value);")
    vim.cmd.write()
    assert(vim.fn.readfile(name)[1] == "const value = 1;", "Bun fix and format on save")
    put("repo/child/bunfig.toml", "[lint.rules]", 'unknown-review-rule = "error"')
    change(buf, "debugger;")
    expect(function()
      return has_message(buf, "unknown%-review%-rule")
    end, "Bun configuration error was lost")
  end
end, debug.traceback)
for _, client in ipairs(vim.lsp.get_clients()) do
  client:stop(true)
end
vim.fn.delete(root, "rf")
assert(ok, err)
print("JavaScript tool selection, diagnostics and formatting passed")
