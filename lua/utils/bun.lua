local M = {}

local supported = {}

function M.command(tool)
  local exe = vim.fn.exepath("bun")
  if exe == "" then
    return
  end

  local binary = vim.uv.fs_realpath(exe) or exe
  if not supported[binary] then
    local result = vim
      .system({ exe, "--help" }, { text = true, env = { NO_COLOR = "1", FORCE_COLOR = "0" } })
      :wait(1000)
    if result.code ~= 0 then
      return
    end
    local help = result.stdout or ""
    supported[binary] = {
      fmt = help:match("\n[ \t]+fmt[ \t]") ~= nil,
      lint = help:match("\n[ \t]+lint[ \t]") ~= nil,
    }
  end
  return supported[binary][tool] and exe or nil
end

function M.lint_args(filename, fix)
  local args = {
    M.command("lint"),
    "lint",
    "--no-script",
    "--flavor",
    "eslint",
    "--stdin",
    "--stdin-filename",
    filename,
    "--format",
    "json",
    "--no-warn-ignored",
  }
  if fix then
    args[#args + 1] = "--fix-dry-run"
  end
  return args
end

return M
