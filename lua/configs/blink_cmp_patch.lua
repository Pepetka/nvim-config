local M = { active = false }
local revision = "78336bc89ee5365633bcf754d93df01678b5c08f"
local patch_path = "patches/blink.cmp-1.10.2/late-autoimports.patch"

local function checkout_revision(root)
  local head = root .. "/.git/HEAD"
  if vim.fn.filereadable(head) == 1 then
    local value = vim.fn.readfile(head, "", 1)[1]
    if value and not vim.startswith(value, "ref:") then
      return value
    end
  end
  local result = vim.system({ "git", "-C", root, "rev-parse", "HEAD" }, { text = true }):wait()
  assert(result.code == 0, result.stderr)
  return vim.trim(result.stdout)
end

local function build(root, cache, files, patch)
  vim.fn.mkdir(vim.fs.dirname(cache), "p")
  local temporary = assert(vim.uv.fs_mkdtemp(cache .. ".XXXXXX"))
  local ok, err = pcall(function()
    for _, file in ipairs(files) do
      local source, destination = root .. "/" .. file, temporary .. "/" .. file
      vim.fn.mkdir(vim.fs.dirname(destination), "p")
      if vim.uv.fs_stat(source) then
        assert(vim.uv.fs_copyfile(source, destination))
      end
    end
    local result = vim
      .system({
        "git",
        "--git-dir=" .. root .. "/.git",
        "--work-tree=" .. temporary,
        "apply",
        "--include=lua/*",
        "-",
      }, { cwd = temporary, stdin = patch, text = true })
      :wait()
    assert(result.code == 0, result.stderr)
    -- A concurrent first launch may already have published the same complete directory.
    local published, reason = vim.uv.fs_rename(temporary, cache)
    assert(published or vim.uv.fs_stat(cache), reason)
  end)
  if vim.uv.fs_stat(temporary) then
    vim.fn.delete(temporary, "rf")
  end
  assert(ok, err)
end

local function activate(root)
  assert(checkout_revision(root) == revision, "installed Blink revision differs from the patch base")
  local path = assert(vim.api.nvim_get_runtime_file(patch_path, false)[1], "missing " .. patch_path)
  local patch = table.concat(vim.fn.readfile(path, "b"), "\n")
  local files = {}
  for file in ("\n" .. patch):gmatch("\ndiff %-%-git a/(lua/%S+) b/") do
    files[#files + 1] = file
  end
  assert(#files > 0, "no Lua modules in " .. patch_path)
  local cache = vim.fn.stdpath("cache") .. "/blink-autoimports/" .. vim.fn.sha256(revision .. "\n" .. patch)
  if not vim.uv.fs_stat(cache) then
    build(root, cache, files, patch)
  end

  local loaders = {}
  for _, file in ipairs(files) do
    local module = file:sub(5, -5):gsub("/init$", ""):gsub("/", ".")
    assert(not package.loaded[module], module .. " was loaded before the patch")
    loaders[module] = assert(loadfile(cache .. "/" .. file))
  end
  for module, loader in pairs(loaders) do
    package.preload[module] = loader
  end
end

function M.add()
  vim.pack.add({ { src = "https://github.com/saghen/blink.cmp", version = revision } }, {
    load = function(plugin)
      local ok, err = pcall(activate, plugin.path)
      M.active = ok
      if not ok then
        vim.notify("Blink auto-import patch disabled: " .. tostring(err), vim.log.levels.WARN)
      end
      vim.cmd.packadd({ plugin.spec.name, bang = vim.v.vim_did_init == 0 })
    end,
  })
end

return M
