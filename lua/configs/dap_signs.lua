require("utils.theme_highlights").register("dap", function(c)
  return {
    DapBreakpoint = { fg = c.error },
    DapBreakpointCondition = { fg = c.alert },
    DapBreakpointRejected = { fg = c.warning },
    DapLogPoint = { fg = c.info },
    DapStopped = { fg = c.accent },
    DapStoppedLine = { bg = c.bg_visual },
  }
end)

vim.fn.sign_define("DapBreakpoint", { text = "●", texthl = "DapBreakpoint" })
vim.fn.sign_define("DapBreakpointCondition", { text = "◆", texthl = "DapBreakpointCondition" })
vim.fn.sign_define("DapLogPoint", { text = "◉", texthl = "DapLogPoint" })
vim.fn.sign_define("DapStopped", { text = "▶", texthl = "DapStopped", linehl = "DapStoppedLine" })
vim.fn.sign_define("DapBreakpointRejected", { text = "✕", texthl = "DapBreakpointRejected" })
