local M = {}

M.lockfiles = { "bun.lock", "bun.lockb", "npm-shrinkwrap.json", "package-lock.json", "pnpm-lock.yaml", "yarn.lock" }
local boundaries = vim.list_extend({ ".git" }, M.lockfiles)

function M.boundary(dir)
  return vim.fs.root(dir, { boundaries })
end

function M.directories(dir, boundary)
  local dirs = { dir }
  while dir ~= boundary do
    local parent = vim.fs.dirname(dir)
    if not parent or parent == dir then
      break
    end
    dirs[#dirs + 1] = parent
    dir = parent
  end
  return dirs
end

function M.read_json(path)
  local ok, lines = pcall(vim.fn.readfile, path)
  if ok then
    local decoded, manifest = pcall(vim.json.decode, table.concat(lines, "\n"))
    return decoded and type(manifest) == "table" and manifest or nil
  end
end

function M.executable(name, root, boundary)
  for _, dir in ipairs(M.directories(root, boundary)) do
    local path = vim.fs.joinpath(dir, "node_modules", ".bin", name)
    if vim.fn.executable(path) == 1 then
      return path
    end
  end
  return name
end

return M
