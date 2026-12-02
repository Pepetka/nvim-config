local project = require("utils.js_project")
local M = {}

local function find_in(dirs, relative)
  for _, dir in ipairs(dirs) do
    local path = vim.fs.joinpath(dir, relative)
    if vim.fn.filereadable(path) == 1 then
      return path
    end
  end
end

---@class JsTool
---@field root string
---@field command string
---@field env? table<string,string>
---@field flat? boolean

---@return JsTool
function M.tool(name, root, boundary, vite_plus)
  if not vite_plus then
    return { root = root, command = project.executable(name, root, boundary) }
  end
  local modules = vim.tbl_map(function(dir)
    return vim.fs.joinpath(dir, "node_modules")
  end, project.directories(root, boundary))
  local package_json = find_in(modules, "vite-plus/package.json")
  local manifest = package_json and project.read_json(package_json)
  if package_json then
    local pkg = vim.fs.dirname(vim.uv.fs_realpath(package_json) or package_json)
    -- pnpm links the package's dependencies beside its real directory.
    table.insert(modules, 1, vim.fs.dirname(pkg))
    table.insert(modules, 1, vim.fs.joinpath(pkg, "node_modules"))
  end
  local bin = name .. "/bin/" .. name
  local env = { VP_VERSION = manifest and manifest.version or "1", VP_RESOLVING_CONFIG_METADATA = "1" }
  if name == "oxlint" then
    env.OXLINT_TSGOLINT_PATH = find_in(modules, "tsrs/bin/tsrs-lint")
      or find_in(modules, "oxlint-tsgolint/bin/tsgolint")
      or find_in(modules, "oxlint-tsgolint/bin/tsgolint.js")
  end
  return { root = root, command = find_in(modules, bin) or vim.fs.joinpath(root, "node_modules", bin), env = env }
end

return M
