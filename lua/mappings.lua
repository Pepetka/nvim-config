local map = vim.keymap.set
local map_opts = require("utils.map_opts")

-- ═══════════════════════════════════════════════════════════════
--  Leader keys
-- ═══════════════════════════════════════════════════════════════
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- ═══════════════════════════════════════════════════════════════
--  General
-- ═══════════════════════════════════════════════════════════════
map({ "n", "v" }, ";", ":", map_opts("General: Enter command mode", { silent = false }))

-- ═══════════════════════════════════════════════════════════════
--  Text editing
-- ═══════════════════════════════════════════════════════════════
map("x", "<leader>P", [=["_dP]=], map_opts("Edit: Paste over selection without losing yanked text"))
map({ "n", "v" }, "<leader>D", [=["_d]=], map_opts("Edit: Delete without yanking"))
map({ "n", "v" }, "<leader>C", [=["_c]=], map_opts("Edit: Change without yanking"))

map("n", "<leader>/", "gcc", map_opts("Edit: Toggle comment line", { remap = true }))
map("v", "<leader>/", "gc", map_opts("Edit: Toggle comment selection", { remap = true }))

map("v", "J", ":m '>+1<CR>gv=gv", map_opts("Edit: Move selection down"))
map("v", "K", ":m '<-2<CR>gv=gv", map_opts("Edit: Move selection up"))

map("v", "<", "<gv", map_opts("Edit: Unindent and keep selection"))
map("v", ">", ">gv", map_opts("Edit: Indent and keep selection"))

map("n", "gp", "printf('`[%s`]', getregtype()[0])", map_opts("Edit: Reselect last pasted area", { expr = true }))
map("n", "YY", "<cmd>%y+<CR>", map_opts("Edit: Copy whole file to system clipboard"))

-- ═══════════════════════════════════════════════════════════════
--  Navigation
-- ═══════════════════════════════════════════════════════════════
map("n", "<C-d>", "<C-d>zz", map_opts("Navigate: Scroll down and center cursor"))
map("n", "<C-u>", "<C-u>zz", map_opts("Navigate: Scroll up and center cursor"))

map("n", "n", "nzzzv", map_opts("Navigate: Next search result and center"))
map("n", "N", "Nzzzv", map_opts("Navigate: Previous search result and center"))

-- ═══════════════════════════════════════════════════════════════
--  Search
-- ═══════════════════════════════════════════════════════════════
map("n", "<ESC>", "<cmd>nohl<cr>", map_opts("Navigate: Clear search highlighting"))
map("n", "<leader>rr", ":%s/<C-r><C-w>//g<Left><Left>", map_opts("Navigate: Replace word under cursor"))

-- ═══════════════════════════════════════════════════════════════
--  Buffer
-- ═══════════════════════════════════════════════════════════════
map("n", "<leader>w", "<cmd>wa<cr>", map_opts("Buffer: Save all buffers"))

-- ═══════════════════════════════════════════════════════════════
--  Config / Meta
-- ═══════════════════════════════════════════════════════════════
map("n", "<leader>re", "<cmd>restart<cr>", map_opts("General: Restart Neovim"))
map("n", "<leader>rs", "<cmd>source %<cr>", map_opts("General: Source current file"))
map("n", "<leader>lT", "<cmd>TsLspSwitch<cr>", map_opts("LSP: Switch TypeScript server for project"))
map("n", "<leader>lA", "<cmd>TsLspAuto<cr>", map_opts("LSP: Restore automatic TypeScript server"))
map("n", "<leader>lI", "<cmd>TsLspInfo<cr>", map_opts("LSP: Show TypeScript server choice"))

map("n", "<leader>go", "<cmd>DiffviewOpen<cr>", map_opts("Git: Open diffview"))

local function dap_map(key, action, desc)
  map("n", "<leader>d" .. key, action, map_opts("DAP: " .. desc, { noremap = false }))
end

dap_map("b", "<cmd>DapToggleBreakpoint<cr>", "Toggle breakpoint")
dap_map("B", function()
  require("dap").set_breakpoint(vim.fn.input("Breakpoint condition: "))
end, "Conditional breakpoint")
dap_map("c", "<cmd>DapContinue<cr>", "Continue / start debugging")
dap_map("C", function()
  require("dap").run_to_cursor()
end, "Run to cursor")
dap_map("o", "<cmd>DapStepOver<cr>", "Step over")
dap_map("i", "<cmd>DapStepInto<cr>", "Step into")
dap_map("O", "<cmd>DapStepOut<cr>", "Step out")
dap_map("l", function()
  require("dap").run_last()
end, "Run last configuration")
dap_map("t", "<cmd>DapTerminate<cr>", "Terminate session")
dap_map("r", "<cmd>DapToggleRepl<cr>", "Toggle REPL")
dap_map("v", "<cmd>DapViewToggle<cr>", "Toggle dap-view")
dap_map("w", "<cmd>DapViewWatch<cr>", "Add watch expression")

-- ═══════════════════════════════════════════════════════════════
--  Toggle options
-- ═══════════════════════════════════════════════════════════════
-- Set a window-local option in all existing windows and as the default for new ones.
---@param name string window-local option name
---@param value boolean|integer
local function set_win_option_global(name, value)
  vim.go[name] = value
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative == "" then -- skip floating windows
      vim.wo[win][name] = value
    end
  end
end

---@param name string window-local option name
---@param label string option label for the notification
local function toggle_win_option(name, label)
  local enabled = not vim.wo[name]
  set_win_option_global(name, enabled)
  vim.notify(label .. " " .. (enabled and "enabled" or "disabled"), vim.log.levels.INFO)
end

map("n", "<leader>un", function()
  toggle_win_option("number", "Line numbers")
end, map_opts("Toggle: Line numbers"))
map("n", "<leader>ur", function()
  toggle_win_option("relativenumber", "Relative numbers")
end, map_opts("Toggle: Relative numbers"))
map("n", "<leader>us", function()
  toggle_win_option("spell", "Spell check")
end, map_opts("Toggle: Spell check"))
map("n", "<leader>ui", function()
  local enabled = not vim.lsp.inlay_hint.is_enabled()
  vim.lsp.inlay_hint.enable(enabled)
  vim.notify("Inlay hints " .. (enabled and "enabled" or "disabled"), vim.log.levels.INFO)
end, map_opts("LSP: Toggle inlay hints"))

map("n", "<leader>uc", function()
  local enabled = vim.go.conceallevel == 0
  set_win_option_global("conceallevel", enabled and 2 or 0)
  vim.notify("Conceal " .. (enabled and "enabled" or "disabled"), vim.log.levels.INFO)
end, map_opts("Toggle: Conceal markup and JSON quotes"))

local function toggle_wrap()
  local enabled = not vim.wo.wrap
  set_win_option_global("wrap", enabled)
  vim.opt.linebreak = true
  if enabled then
    map("n", "j", "gj", map_opts("Navigate: Move down by visual line"))
    map("n", "k", "gk", map_opts("Navigate: Move up by visual line"))
  else
    pcall(vim.keymap.del, "n", "j")
    pcall(vim.keymap.del, "n", "k")
  end
  vim.notify("Wrap " .. (enabled and "enabled" or "disabled"), vim.log.levels.INFO)
end

map("n", "<leader>uw", toggle_wrap, map_opts("Toggle: Word wrap"))

map("n", "j", "gj", map_opts("Navigate: Move down by visual line"))
map("n", "k", "gk", map_opts("Navigate: Move up by visual line"))

-- ═══════════════════════════════════════════════════════════════
--  Folds
-- ═══════════════════════════════════════════════════════════════
map("n", "<leader>z", "za", map_opts("Navigate: Toggle fold under cursor"))
map("n", "<leader>Z", "zA", map_opts("Navigate: Toggle fold recursively"))
map("n", "<leader>zo", "zR", map_opts("Navigate: Open all folds"))
map("n", "<leader>zc", "zM", map_opts("Navigate: Close all folds"))

-- ═══════════════════════════════════════════════════════════════
--  Insert mode cursor movement
-- ═══════════════════════════════════════════════════════════════
map("i", "<C-b>", "<ESC>^i", map_opts("Edit: Move to beginning of line"))
map("i", "<C-e>", "<End>", map_opts("Edit: Move to end of line"))
map("i", "<C-h>", "<Left>", map_opts("Edit: Move left"))
map("i", "<C-l>", "<Right>", map_opts("Edit: Move right"))

-- ═══════════════════════════════════════════════════════════════
--  External
-- ═══════════════════════════════════════════════════════════════
map("n", "gx", function()
  vim.ui.open(vim.fn.expand("<cfile>"))
end, map_opts("General: Open URL or file under cursor"))
