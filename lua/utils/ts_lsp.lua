local M = {}
local project = require("utils.js_project")

local lockfiles = project.lockfiles
local root_markers = vim.list_extend({ "package.json", "tsconfig.json", "jsconfig.json" }, lockfiles)
root_markers[#root_markers + 1] = ".git"
local overrides = {}
local project_cache = {}
local CACHE_MS = 30 * 1000

local function project_dirs(root)
  return project.directories(root, project.boundary(root) or root)
end

function M.root(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  return name ~= "" and vim.fs.root(name, { root_markers }) or nil
end

local function range_server(spec)
  if type(spec) ~= "string" then
    return
  end
  local choice
  for _, alternative in ipairs(vim.split(spec:match("^npm:.+@(.+)$") or spec, "||", { plain = true })) do
    local range
    alternative = vim.trim(alternative):gsub("([<>~=^]+)%s+", "%1"):gsub("^(%S+)%s+%-%s+(%S+)$", ">=%1 <=%2")
    for token in alternative:gmatch("%S+") do
      local part = token:match("^[<>~=^]*v?[%dxX*][%w.*+%-]*$") and vim.version.range(token)
      if not part then
        return
      end
      if range then
        part = vim.version.intersect(range, part)
      end
      if not part then
        return
      end
      range = part
    end
    if not range then
      return
    end
    local side
    if range.from.major >= 6 then
      side = "tsgo"
    elseif range.to and (vim.version.le(range.to, "6.0.0-0") or vim.version.eq(range.to, "6.0.0")) then
      side = "vtsls"
    end
    if not side or (choice and choice ~= side) then
      return
    end
    choice = side
  end
  return choice
end

local function declared_server(dir)
  local manifest = project.read_json(vim.fs.joinpath(dir, "package.json"))
  if manifest then
    for _, section in ipairs({ "devDependencies", "dependencies", "optionalDependencies", "peerDependencies" }) do
      local dependencies = manifest[section]
      if type(dependencies) == "table" and dependencies.typescript then
        return range_server(dependencies.typescript)
      end
    end
  end
end

local function linked_typescript(tsc)
  local resolved_tsc = vim.uv.fs_realpath(tsc)
  local compiler = resolved_tsc
    and project.read_json(vim.fs.joinpath(vim.fs.dirname(vim.fs.dirname(resolved_tsc)), "package.json"))
  if compiler and (compiler.name == "typescript" or compiler.name == "@typescript/typescript6") then
    return compiler
  end
end

local function inspect_local(root)
  local server, command
  for _, dir in ipairs(project_dirs(root)) do
    local tsc = vim.fs.joinpath(dir, "node_modules", ".bin", "tsc")
    local installed = project.read_json(vim.fs.joinpath(dir, "node_modules", "typescript", "package.json"))
    local linked = linked_typescript(tsc)
    server = server
      or (installed and range_server(installed.version))
      or (linked and range_server(linked.version))
      or declared_server(dir)

    if not command then
      local compiler = linked or installed
      local compiler_version = compiler and type(compiler.version) == "string" and vim.version.parse(compiler.version)
      local tsgo = vim.fs.joinpath(dir, "node_modules", ".bin", "tsgo")
      -- The TypeScript 6 tsc is still the JavaScript compiler.
      if
        compiler
        and compiler.name == "typescript"
        and compiler_version
        and compiler_version.major >= 7
        and vim.fn.executable(tsc) == 1
      then
        command = tsc
      elseif vim.fn.executable(tsgo) == 1 then
        command = tsgo
      end
    end

    if server and command then
      break
    end
  end
  return server or "tsgo", command
end

local function available_command(local_command)
  local command = local_command
  if not command then
    local mason_bin = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin")
    for _, name in ipairs({ "tsc", "tsgo" }) do
      local path = vim.fs.joinpath(mason_bin, name)
      if vim.fn.executable(path) == 1 then
        command = path
        break
      end
    end
  end
  if not command and vim.fn.executable("tsgo") == 1 then
    command = "tsgo"
  end
  return command and { command, "--lsp", "--stdio" } or nil
end

local function inspect_project(root)
  local cached = project_cache[root]
  if cached then
    return cached
  end
  local automatic, local_command = inspect_local(root)
  cached = {
    command = available_command(local_command),
    automatic = automatic,
    checked_at = vim.uv.now(),
  }
  project_cache[root] = cached
  return cached
end

function M.native_command(root)
  return inspect_project(root).command
end

function M.selected(root)
  local project = inspect_project(root)
  if overrides[root] then
    if overrides[root] == "tsgo" and not project.command then
      return "vtsls"
    end
    return overrides[root]
  end
  return project.automatic
end

function M.root_dir(server)
  return function(bufnr, on_dir)
    local root = M.root(bufnr)
    if not root or M.selected(root) ~= server then
      return
    end
    if server == "tsgo" and not M.native_command(root) then
      vim.notify_once(
        "Native TypeScript is unavailable for " .. root .. ". Install tsc with :MasonInstall tsc.",
        vim.log.levels.WARN
      )
      return
    end
    on_dir(root)
  end
end

local function restart_project_clients(root, old_server)
  for _, client in ipairs(vim.lsp.get_clients({ name = old_server })) do
    if client.config.root_dir == root then
      client:stop(true)
    end
  end
  vim.lsp.enable({ "vtsls", "tsgo" })
end

local function refresh_project(root, force)
  local old = project_cache[root]
  if not old or (not force and vim.uv.now() - old.checked_at < CACHE_MS) then
    return
  end

  local old_server = M.selected(root)
  project_cache[root] = nil
  local new_server = M.selected(root)
  local new_command = M.native_command(root)
  if old_server ~= new_server or (new_server == "tsgo" and not vim.deep_equal(old.command, new_command)) then
    restart_project_clients(root, old_server)
  end
end

function M.refresh_all()
  local roots = vim.tbl_keys(project_cache)
  for _, root in ipairs(roots) do
    refresh_project(root, true)
  end
end

vim.api.nvim_create_autocmd("BufEnter", {
  group = vim.api.nvim_create_augroup("TsLspProjectCache", { clear = true }),
  callback = function(args)
    local root = M.root(args.buf)
    if root then
      refresh_project(root, false)
    end
  end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
  group = "TsLspProjectCache",
  pattern = vim.list_extend({ "package.json" }, lockfiles),
  callback = function(args)
    local dir = vim.fs.dirname(vim.api.nvim_buf_get_name(args.buf))
    for root in pairs(project_cache) do
      if vim.tbl_contains(project_dirs(root), dir) then
        refresh_project(root, true)
      end
    end
  end,
})

function M.switch()
  local root = M.root(0)
  if not root then
    vim.notify("No TypeScript project found for this buffer", vim.log.levels.WARN)
    return
  end

  local current = M.selected(root)
  local next_server = current == "vtsls" and "tsgo" or "vtsls"
  if next_server == "tsgo" and not M.native_command(root) then
    vim.notify("Native TypeScript server is unavailable in this project", vim.log.levels.WARN)
    return
  end

  overrides[root] = next_server
  restart_project_clients(root, current)
  vim.notify("TypeScript LSP for " .. root .. ": " .. next_server .. " (manual)", vim.log.levels.INFO)
end

function M.auto()
  local root = M.root(0)
  if not root then
    vim.notify("No TypeScript project found for this buffer", vim.log.levels.WARN)
    return
  end

  local current = M.selected(root)
  local old_command = M.native_command(root)
  overrides[root] = nil
  project_cache[root] = nil
  local selected = M.selected(root)
  if current ~= selected or (selected == "tsgo" and not vim.deep_equal(old_command, M.native_command(root))) then
    restart_project_clients(root, current)
  end
  vim.notify("TypeScript LSP for " .. root .. ": " .. selected .. " (auto)", vim.log.levels.INFO)
end

function M.info()
  local root = M.root(0)
  if not root then
    vim.notify("No TypeScript project found for this buffer", vim.log.levels.WARN)
    return
  end
  local command = M.native_command(root)
  vim.notify(
    string.format(
      "TypeScript LSP: %s (%s)\nProject: %s\nNative command: %s",
      M.selected(root),
      overrides[root] and "manual" or "auto",
      root,
      command and command[1] or "unavailable"
    ),
    vim.log.levels.INFO
  )
end

return M
