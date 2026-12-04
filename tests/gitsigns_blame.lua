local api = vim.api
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.opt.packpath:prepend(root)
vim.opt.packpath:append(vim.fn.stdpath("data") .. "/site")
vim.cmd.packadd("tab-buffers.nvim")
vim.cmd.packadd("gitsigns.nvim")
vim.g.mapleader = " "
require("configs.tab_buffers")
require("configs.gitsigns")

local repo = vim.fn.tempname()
vim.fn.mkdir(repo, "p")
local function git(...)
  local cmd = { "git", "-C", repo, "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null" }
  vim.list_extend(cmd, { "-c", "user.name=test", "-c", "user.email=test@example.invalid", ... })
  local result = vim.system(cmd, { text = true }):wait()
  assert(result.code == 0, result.stderr)
end

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "mx", false)
end

local ok, err = xpcall(function()
  git("init", "-q")
  vim.fn.writefile({ "tracked" }, repo .. "/tracked.txt")
  git("add", "tracked.txt")
  git("commit", "-qm", "fixture")
  vim.cmd.edit(vim.fn.fnameescape(repo .. "/tracked.txt"))
  local file, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
  assert(
    vim.wait(5000, function()
      return vim.fn.maparg("]h", "n", false, true).buffer == 1
    end),
    "Gitsigns did not attach"
  )
  vim.cmd("Gitsigns blame")
  assert(
    vim.wait(5000, function()
      return vim.bo.filetype == "gitsigns-blame"
    end),
    "blame did not open"
  )
  press("e")
  assert(
    vim.wait(5000, function()
      return vim.bo.filetype == "git"
    end),
    "blame e did not open the commit"
  )
  local commit = api.nvim_get_current_buf()
  assert(api.nvim_get_current_win() == win and vim.bo.buftype == "nofile")
  vim.cmd("tab split")
  press("<leader>x")
  assert(api.nvim_get_current_win() == win and api.nvim_get_current_buf() == commit, "close removed the shared commit")
  press("<leader>x")
  assert(api.nvim_get_current_win() == win and api.nvim_get_current_buf() == file, "close did not restore the file")
  assert(not api.nvim_buf_is_valid(commit), "hidden commit survived close")
  assert(vim.deep_equal(require("tab_buffers").buffers(), { file }))
end, debug.traceback)
require("gitsigns").detach_all()
vim.fn.delete(repo, "rf")
assert(ok, err)
print("Gitsigns blame e and <leader>x passed")
