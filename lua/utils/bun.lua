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

function M.lint(root, filename, input, fix, callback)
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
  return vim.system(
    args,
    { stdin = input, cwd = root, text = true },
    vim.schedule_wrap(function(result)
      local stdout = result.stdout or ""
      if result.code ~= 0 and (result.code ~= 1 or vim.trim(stdout) == "") then
        local message = vim.trim((result.stderr or "") .. "\n" .. stdout)
        return callback(message ~= "" and message or "bun lint exited with code " .. result.code)
      end
      callback(nil, stdout)
    end)
  )
end

return M
