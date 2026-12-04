local function check(first)
  assert(not package.loaded.dap and not package.loaded["dap-view"] and not package.loaded.diffview)
  assert(vim.fn.exists(":DapContinue") == 2 and vim.fn.exists(":DiffviewOpen") == 2)
  assert(vim.fn.maparg("<leader>dv", "n") ~= "" and vim.fn.maparg("<leader>go", "n") ~= "")
  assert(vim.trim(vim.fn.sign_getdefined("DapBreakpoint")[1].text) == "●")

  if first == "commands" then
    vim.cmd.enew()
    vim.cmd.DapToggleBreakpoint()
    assert(next(require("dap.breakpoints").get()) ~= nil)
    assert(#vim.fn.getcompletion("DiffviewOpen --", "cmdline") > 0)
  elseif first == "view" then
    vim.cmd.DapViewOpen()
    assert(vim.iter(vim.api.nvim_list_wins()):any(function(win)
      return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "dap-view"
    end))
    vim.cmd.source(vim.api.nvim_get_runtime_file("lua/plugins/groups/workflow.lua", false)[1])
    assert(require("diffview").open)
  else
    local sections = vim.fn.getcompletion("DapViewShow ", "cmdline")
    assert(vim.deep_equal(sections, { "watches", "scopes", "exceptions", "breakpoints", "threads", "repl", "console" }))
    assert(require("diffview.config").get_config().hooks.view_opened)
  end

  local dap = require("dap")
  assert(dap.adapters.go and dap.adapters["pwa-node"] and dap.providers.configs["dap.launch.json"])
  assert(dap.listeners.before.launch.dapview_config and dap.listeners.on_session["dap-view"])
  assert(require("dap-view.setup").config.winbar.default_section == "scopes")
  local config = require("diffview.config").get_config()
  assert(config.view.default.layout == "diff2_horizontal" and config.hooks.view_opened)
end

local first = ...
if first then
  local ok, err = xpcall(check, debug.traceback, first)
  if not ok then
    io.stderr:write(err, "\n")
    vim.cmd.cquit(1)
  end
  vim.cmd("qa!")
  return
end

local script = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p")
local root = vim.fs.dirname(vim.fs.dirname(script))
for _, entry in ipairs({ "commands", "view", "settings" }) do
  local cmd = ("lua assert(loadfile(%q))(%q)"):format(script, entry)
  local child = vim
    .system({ vim.v.progpath, "--headless", "-u", root .. "/init.lua", "-i", "NONE", "-n", "-c", cmd }, {
      cwd = root,
      text = true,
    })
    :wait(15000)
  assert(child.code == 0, entry .. "\n" .. child.stdout .. child.stderr)
end
print("DAP and Diffview startup passed for commands, views and settings")
