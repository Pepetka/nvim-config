local bun = require("utils.bun")
local oxc = require("utils.oxc_config")
local project = require("utils.js_project")
local M = {}

M.filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "svelte" }
local function config_names(prefix, names)
  for _, ext in ipairs({ "js", "ts", "mjs", "mts", "cjs", "cts" }) do
    names[#names + 1] = prefix .. ".config." .. ext
  end
  return names
end

local configs = {
  oxlint = config_names("oxlint", { ".oxlintrc.json", ".oxlintrc.jsonc" }),
  oxfmt = config_names("oxfmt", { ".oxfmtrc.json", ".oxfmtrc.jsonc" }),
}
local vite_configs = config_names("vite", {})
local eslint_configs = config_names("eslint", {
  ".eslintrc",
  ".eslintrc.js",
  ".eslintrc.cjs",
  ".eslintrc.json",
  ".eslintrc.yaml",
  ".eslintrc.yml",
})
local markers = { ["package.json"] = true, ["bunfig.toml"] = true }
for _, names in ipairs({ project.lockfiles, configs.oxlint, configs.oxfmt, vite_configs, eslint_configs }) do
  for _, name in ipairs(names) do
    markers[name] = true
  end
end

function M.is_marker(name)
  return markers[name] == true
end

local function contains_file(entries, names)
  for _, name in ipairs(names) do
    if entries[name] then
      return true
    end
  end
  return false
end

local function declares(manifest, name)
  for _, key in ipairs({ "devDependencies", "dependencies" }) do
    if type(manifest[key]) == "table" and type(manifest[key][name]) == "string" then
      return true
    end
  end
  return false
end

---@class JsProjectTools
---@field oxlint? JsTool
---@field oxfmt? JsTool
---@field bun_root? string
---@field eslint? JsTool

---@return JsProjectTools
local function discover(dir)
  local boundary = project.boundary(dir)
  local dirs = project.directories(dir, boundary)
  local result, roots, vite_plus = {}, {}, false
  local eslint_root
  for i = #dirs, 1, -1 do
    local path = dirs[i]
    local entries = {}
    for name, kind in vim.fs.dir(path) do
      if markers[name] and (kind == "file" or kind == "link") then
        entries[name] = true
      end
    end
    local manifest = entries["package.json"] and project.read_json(path .. "/package.json") or {}
    vite_plus = vite_plus or declares(manifest, "vite-plus")
    local vite = vite_plus and contains_file(entries, vite_configs)
    for tool, markers in pairs(configs) do
      if contains_file(entries, markers) then
        roots[tool] = { root = path, vite = false }
      elseif vite then
        roots[tool] = { root = path, vite = true }
      end
    end
    local manager = type(manifest.packageManager) == "string" and manifest.packageManager:match("^([^@]+)@")
    if manager then
      result.bun_root = manager == "bun" and path or nil
    elseif entries["bunfig.toml"] or entries["bun.lock"] or entries["bun.lockb"] then
      result.bun_root = path
    end
    if contains_file(entries, eslint_configs) or manifest.eslintConfig or declares(manifest, "eslint") then
      eslint_root = path
    end
  end
  for tool, config in pairs(roots) do
    result[tool] = oxc.tool(tool, config.root, boundary, config.vite)
  end
  if eslint_root then
    result.eslint = { root = eslint_root, command = project.executable("eslint_d", eslint_root, boundary) }
  end
  return result
end

-- Conform requests the same selection several times within a single event.
local cache = {}
function M.clear()
  cache = {}
end

function M.project(dir)
  if not cache[dir] then
    if not next(cache) then
      vim.schedule(M.clear)
    end
    cache[dir] = discover(dir)
  end
  return cache[dir]
end

---@return JsProjectTools
function M.for_buffer(buf)
  local filename = vim.api.nvim_buf_get_name(buf)
  return filename ~= "" and M.project(vim.fs.dirname(filename)) or {}
end

function M.linter(tools, filetype)
  if tools.oxlint then
    return "oxlint"
  end
  if tools.bun_root and filetype ~= "svelte" then
    if bun.command("lint") then
      return "bun_lint"
    end
    if not tools.eslint then
      return
    end
  end
  return "eslint_d"
end

function M.formatter(tools)
  if tools.oxfmt then
    return "oxfmt"
  elseif tools.bun_root and bun.command("fmt") then
    return "bun_fmt"
  end
end

function M.run_lint(name, tools, filename, input, fix, callback)
  local args, cwd, label
  if name == "bun_lint" then
    args, cwd, label = bun.lint_args(filename, fix), tools.bun_root, "bun lint"
  else
    local eslint = tools.eslint
    cwd = eslint and eslint.root or vim.fn.getcwd()
    local command = eslint and eslint.command or project.executable("eslint_d", cwd, cwd)
    args, label = { command, "--format", "json", "--stdin", "--stdin-filename", filename }, "eslint_d"
  end
  if not args[1] or vim.fn.executable(args[1]) == 0 then
    callback(label .. " executable not found")
    return
  end
  return vim.system(
    args,
    { stdin = input, cwd = cwd, text = true },
    vim.schedule_wrap(function(result)
      local stdout = result.stdout or ""
      if result.code ~= 0 and (result.code ~= 1 or vim.trim(stdout) == "") then
        local message = vim.trim((result.stderr or "") .. "\n" .. stdout)
        return callback(message ~= "" and message or label .. " exited with code " .. result.code)
      end
      return callback(nil, stdout)
    end)
  )
end

return M
