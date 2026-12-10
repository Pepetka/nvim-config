if vim.v.vim_did_enter == 0 then
  vim.api.nvim_create_autocmd("VimEnter", {
    once = true,
    callback = function()
      vim.schedule(function()
        dofile("tests/native_config.lua")
      end)
    end,
  })
  return
end

local path = vim.fn.tempname() .. ".txt"
local ok, err = xpcall(function()
  assert(vim.v.errmsg == "", vim.v.errmsg)
  for _, command in ipairs({ "packupdate", "packdel" }) do
    assert(vim.fn.exists(":" .. command) == 2, "Missing native command: " .. command)
  end
  for _, command in ipairs({ "PackUpdate", "PackClean" }) do
    assert(vim.fn.exists(":" .. command) == 2, "Missing package command alias: " .. command)
  end

  vim.cmd("set eventignore+=FocusGained,CursorHold")
  vim.fn.writefile({ "original" }, path)
  vim.cmd.edit(path)
  local buf = vim.api.nvim_get_current_buf()
  local item = { bufnr = buf, lnum = 1, col = 1, text = "match context" }
  vim.fn.setqflist({}, " ", { title = "References", items = { item } })
  vim.cmd.copen()
  assert(vim.api.nvim_get_current_line() == vim.fs.basename(path), "References did not render the filename")
  vim.cmd.cclose()
  vim.fn.setloclist(0, {}, " ", { title = "Search", items = { item } })
  vim.cmd.lopen()
  assert(vim.api.nvim_get_current_line():find(item.text, 1, true), "Location list lost the match text")
  vim.cmd.lclose()

  local url = "https://example.org/reference"
  local opened
  local ns = vim.api.nvim_create_namespace("native_config")
  vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, { end_col = 8, hl_group = "Underlined", url = url })
  local open = vim.ui.open
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.open = function(target)
    opened = target
    return nil, nil
  end
  vim.cmd.normal("gx")
  vim.ui.open = open
  assert(opened == url, "gx opened the text instead of its link target")

  local function expect_line(line)
    return vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == line
  end

  vim.wait(500)
  vim.fn.writefile({ "external edit" }, path)
  assert(
    vim.wait(3000, function()
      return expect_line("external edit")
    end, 10),
    "External write did not reload the unmodified buffer"
  )

  vim.wait(500)
  vim.fn.writefile({ "atomic replacement" }, path .. ".next")
  assert(vim.uv.fs_rename(path .. ".next", path))
  assert(
    vim.wait(3000, function()
      return expect_line("atomic replacement")
    end, 10),
    "Replacing the file did not reload the unmodified buffer"
  )

  local deleted = false
  vim.api.nvim_create_autocmd("FileChangedShellPost", {
    buf = buf,
    callback = function()
      deleted = vim.uv.fs_stat(path) == nil
    end,
  })
  vim.cmd.enew()
  vim.wait(500)
  assert(vim.uv.fs_unlink(path))
  assert(
    vim.wait(3000, function()
      return deleted
    end, 10),
    "Deletion of the open file was not detected"
  )
  vim.fn.writefile({ "recreated" }, path)
  vim.cmd.set("eventignore-=CursorHold")
  vim.api.nvim_exec_autocmds("CursorHold", {})
  assert(
    vim.wait(3000, function()
      return expect_line("recreated")
    end, 10),
    "Recreating the file did not reload its hidden buffer"
  )
  vim.cmd.set("eventignore+=CursorHold")

  local reason
  vim.api.nvim_create_autocmd("FileChangedShell", {
    buf = buf,
    callback = function()
      reason = vim.v.fcs_reason
    end,
  })
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "unsaved edit" })
  vim.wait(500)
  vim.fn.writefile({ "conflicting external edit" }, path)
  assert(
    vim.wait(3000, function()
      return reason ~= nil
    end, 10),
    "External write was not detected for a modified buffer"
  )
  assert(reason == "conflict" and expect_line("unsaved edit") and vim.bo[buf].modified, "Unsaved edit was lost")

  vim.cmd.edit(vim.fs.dirname(path))
  assert(vim.bo.filetype == "directory", "Directory opened outside the native browser")

  vim.cmd.enew()
  local lines = { "before", "  f(first) + f(second)  ", "after" }
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  for _, case in ipairs({
    { "yil", "f(first) + f(second)" },
    { "yal", table.concat(lines, "\n") .. "\n" },
    { "yiL)", "first" },
    { "yaL)", "(first)" },
  }) do
    vim.fn.search("second", "cw")
    vim.cmd.normal('"z' .. case[1] .. vim.keycode("<Esc>"))
    assert(vim.fn.getreg("z") == case[2], case[1] .. " selected the wrong text")
  end
end, debug.traceback)
vim.fn.delete(path .. ".next")
vim.fn.delete(path)
if not ok then
  io.stderr:write(err .. "\n")
  vim.cmd.cquit()
end
io.stdout:write("Native config checks passed\n")
vim.cmd("qa!")
