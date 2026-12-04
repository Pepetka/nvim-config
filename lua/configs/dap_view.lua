local dv = require("dap-view")

dv.setup({
  winbar = {
    show = true,
    sections = { "watches", "scopes", "exceptions", "breakpoints", "threads", "repl", "console" },
    default_section = "scopes",
    show_keymap_hints = true,
  },
  windows = {
    size = 0.25,
    position = "below",
    terminal = {
      size = 0.5,
      position = "left",
    },
  },
  virtual_text = {
    enabled = true,
    position = "inline",
  },
  auto_toggle = true,
  follow_tab = false,
  switchbuf = "usetab,uselast",
})
