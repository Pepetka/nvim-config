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
local eslint_flat = config_names("eslint", {})
local eslint_legacy = {
  ".eslintrc",
  ".eslintrc.js",
  ".eslintrc.cjs",
  ".eslintrc.json",
  ".eslintrc.yaml",
  ".eslintrc.yml",
}
local prettier_configs = config_names("prettier", { ".prettierrc" })
for _, ext in ipairs({ "json", "json5", "yaml", "yml", "toml", "js", "cjs", "mjs", "ts", "cts", "mts" }) do
  prettier_configs[#prettier_configs + 1] = ".prettierrc." .. ext
end
local markers = { ["package.json"] = "lint", ["bunfig.toml"] = "lint", [".eslintignore"] = "lint" }
for _, names in ipairs({
  project.lockfiles,
  configs.oxlint,
  vite_configs,
  eslint_flat,
  eslint_legacy,
}) do
  for _, name in ipairs(names) do
    markers[name] = "lint"
  end
end
for _, names in ipairs({ configs.oxfmt, prettier_configs }) do
  for _, name in ipairs(names) do
    markers[name] = "format"
  end
end

function M.marker(name)
  return markers[name]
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
---@field prettier? JsTool
---@field svelte_oxfmt? boolean

---@return JsProjectTools
local function discover(dir)
  local boundary = project.boundary(dir)
  local dirs = project.directories(dir, boundary)
  local result, roots, vite_plus = {}, {}, false
  local eslint_root, flat, prettier_root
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
    if contains_file(entries, eslint_flat) then
      eslint_root, flat = path, true
    elseif contains_file(entries, eslint_legacy) or type(manifest.eslintConfig) == "table" then
      eslint_root, flat = path, false
    end
    if
      contains_file(entries, prettier_configs)
      or type(manifest.prettier) == "table"
      or type(manifest.prettier) == "string"
    then
      prettier_root = path
    end
  end
  for tool, config in pairs(roots) do
    result[tool] = oxc.tool(tool, config.root, boundary, config.vite)
  end
  if eslint_root then
    result.eslint = {
      root = eslint_root,
      command = project.executable("vscode-eslint-language-server", eslint_root, boundary),
      flat = flat,
    }
  end
  if prettier_root then
    result.prettier = { root = prettier_root, command = project.executable("prettierd", dir, boundary) }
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
  end
  return tools.eslint and "eslint" or nil
end

local function svelte_compiler(tool)
  -- Oxfmt loads svelte/compiler relative to its own installation.
  local binary = tool.command ~= "oxfmt" and vim.uv.fs_realpath(tool.command)
  if not binary then
    return false
  end
  for dir in vim.fs.parents(binary) do
    local path = vim.fs.joinpath(dir, "node_modules", "svelte", "package.json")
    local manifest = vim.uv.fs_stat(path) and project.read_json(path)
    if manifest then
      return (tonumber(tostring(manifest.version):match("^%d+") or "") or 0) >= 5
    end
  end
end

function M.formatter(tools, filetype)
  if tools.oxfmt and filetype == "svelte" and tools.svelte_oxfmt == nil then
    tools.svelte_oxfmt = svelte_compiler(tools.oxfmt) or false
  end
  if tools.oxfmt and (filetype ~= "svelte" or tools.svelte_oxfmt) then
    return "oxfmt"
  elseif tools.bun_root and bun.command("fmt") then
    return "bun_fmt"
  elseif tools.prettier and filetype ~= "svelte" then
    return "prettierd"
  end
end

return M
