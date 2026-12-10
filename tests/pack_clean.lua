assert(not package.loaded["vim.pack"], "Run the package test in a fresh Neovim process")
local root = vim.fn.tempname()
vim.env.XDG_DATA_HOME = root
vim.o.packlockfile = root .. "/lock.json"
local site = vim.fn.stdpath("data") .. "/site"
vim.o.packpath = site
local packages = site .. "/pack/core/opt/"
local spec = { src = vim.uri.from_fname(root .. "/source"), rev = string.rep("0", 40) }
for _, name in ipairs({ "keep", "unused" }) do
  vim.fs.mkdir(packages .. name, { parents = true })
end
assert(vim.fn.writefile({ vim.json.encode({ plugins = { keep = spec, unused = spec } }) }, vim.o.packlockfile) == 0)
vim.pack.add({ { name = "keep", src = spec.src } }, { load = false })
dofile("lua/core.lua")

local delete_plugins = vim.pack.del
---@diagnostic disable-next-line: duplicate-set-field
vim.pack.del = function()
  error("package deletion failed")
end
local ok, err = pcall(vim.cmd.PackClean)
vim.pack.del = delete_plugins
assert(not ok and tostring(err):find("package deletion failed", 1, true), "PackClean swallowed a deletion error")
vim.cmd.PackClean()
assert(not vim.uv.fs_stat(packages .. "unused"), "PackClean kept the inactive package")
vim.cmd.PackClean()
assert(vim.uv.fs_stat(packages .. "keep"), "PackClean removed the active package")
print("PackClean preserves active packages and succeeds when cleanup is complete")
