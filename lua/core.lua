-- ═══════════════════════════════════════════════════════════════
--  Autocommands
-- ═══════════════════════════════════════════════════════════════
vim.api.nvim_create_autocmd("TextYankPost", {
  desc = "Highlight when yanking (copying) text",
  callback = function()
    vim.hl.hl_op()
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  pattern = "qf",
  callback = function(args)
    vim.keymap.set("n", "q", "<cmd>close<cr>", {
      buffer = args.buf,
      silent = true,
      desc = "General: Close quickfix window",
    })
  end,
})

-- ═══════════════════════════════════════════════════════════════
--  Quickfix formatter: show only filenames for LSP references
-- ═══════════════════════════════════════════════════════════════
---Return only the filename for LSP references lists; coordinates and
---context are visible in the nvim-bqf preview.
---@param info table
---@return string[]
vim.o.quickfixtextfunc = function(info)
  local list
  if info.quickfix == 1 then
    list = vim.fn.getqflist({ id = info.id, items = 0, title = 1 })
  else
    list = vim.fn.getloclist(info.winid or 0, { id = info.id, items = 0, title = 1 })
  end

  if list.title ~= "References" then
    return {}
  end

  local lines = {}
  local start_idx = info.start_idx or 1
  local end_idx = info.end_idx or #list.items
  for i = start_idx, end_idx do
    local item = list.items[i]
    if item then
      local name = item.bufnr > 0 and vim.api.nvim_buf_get_name(item.bufnr) or item.filename
      table.insert(lines, vim.fn.fnamemodify(name or "", ":t"))
    end
  end
  return lines
end

local BIGFILE_SIZE = 1.5 * 1024 * 1024
local BIGFILE_LINE_LENGTH = 1000
local saved_spell = {}

local function disable_bigfile_features(buf)
  if not vim.b[buf].bigfile then
    vim.b[buf].bigfile = true
    vim.b[buf].minianimate_disable = true
    vim.b[buf].completion = false
    vim.b[buf].matchparen_timeout = 1
    vim.b[buf].matchparen_insert_timeout = 1

    vim.schedule(function()
      if vim.api.nvim_buf_is_valid(buf) then
        vim.treesitter.stop(buf)
        vim.bo[buf].syntax = vim.bo[buf].filetype
      end
    end)

    vim.notify("Big file detected. Heavy features disabled.", vim.log.levels.INFO)
  end

  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if saved_spell[win] == nil then
      saved_spell[win] = vim.wo[win].spell
    end
    vim.wo[win].spell = false
  end
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    vim.lsp.buf_detach_client(buf, client.id)
  end
end

vim.api.nvim_create_autocmd("BufReadPre", {
  desc = "Detect large files before heavy features start",
  callback = function(args)
    local stats = vim.uv.fs_stat(args.file)
    if stats and stats.size > BIGFILE_SIZE then
      disable_bigfile_features(args.buf)
    end
  end,
})

vim.api.nvim_create_autocmd("BufReadPost", {
  desc = "Detect long lines in files",
  callback = function(args)
    if vim.b[args.buf].bigfile then
      return
    end
    local stats = vim.uv.fs_stat(args.file)
    local line_count = vim.api.nvim_buf_line_count(args.buf)
    if stats and line_count > 0 and stats.size / line_count > BIGFILE_LINE_LENGTH then
      disable_bigfile_features(args.buf)
    end
  end,
})

vim.api.nvim_create_autocmd("BufWinEnter", {
  desc = "Keep spell checking disabled in big-file windows",
  callback = function(args)
    if vim.b[args.buf].bigfile then
      disable_bigfile_features(args.buf)
    end
  end,
})

vim.api.nvim_create_autocmd("BufWinLeave", {
  desc = "Restore spell checking after leaving a big file",
  callback = function(args)
    local win = vim.api.nvim_get_current_win()
    if vim.b[args.buf].bigfile and saved_spell[win] ~= nil then
      vim.wo[win].spell = saved_spell[win]
      saved_spell[win] = nil
    end
  end,
})

vim.api.nvim_create_autocmd("LspAttach", {
  desc = "Detach LSP clients that attach to big files",
  callback = function(args)
    if vim.b[args.buf].bigfile then
      vim.schedule(function()
        if vim.api.nvim_buf_is_valid(args.buf) then
          vim.lsp.buf_detach_client(args.buf, args.data.client_id)
        end
      end)
    end
  end,
})

vim.api.nvim_create_autocmd("BufWritePre", {
  desc = "Create missing parent directories before saving",
  pattern = "*",
  group = vim.api.nvim_create_augroup("auto_create_dir", { clear = true }),
  callback = function(ctx)
    local dir = vim.fn.fnamemodify(ctx.file, ":p:h")
    if vim.fn.isdirectory(dir) == 0 then
      vim.fn.mkdir(dir, "p")
    end
  end,
})

local autoread_group = vim.api.nvim_create_augroup("AutoreadMissingFiles", { clear = true })
local missing_files = {}

-- The native watcher stops when the file is deleted and resumes on the next read or write.
vim.api.nvim_create_autocmd("FileChangedShellPost", {
  group = autoread_group,
  callback = function(ev)
    local path = vim.api.nvim_buf_get_name(ev.buf)
    if not vim.uv.fs_stat(path) then
      missing_files[ev.buf] = path
    end
  end,
})
vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "BufFilePost", "BufUnload" }, {
  group = autoread_group,
  callback = function(ev)
    missing_files[ev.buf] = nil
  end,
})
vim.api.nvim_create_autocmd({ "CursorHold", "FocusGained" }, {
  group = autoread_group,
  nested = true,
  callback = function()
    for buf, path in pairs(missing_files) do
      if not vim.api.nvim_buf_is_loaded(buf) or vim.api.nvim_buf_get_name(buf) ~= path then
        missing_files[buf] = nil
      elseif vim.nonnil(vim.bo[buf].autoread, vim.go.autoread) and vim.uv.fs_stat(path) then
        vim.cmd.checktime(buf)
      end
    end
  end,
})

vim.api.nvim_create_autocmd("VimResized", {
  desc = "Resize windows equally when terminal is resized",
  group = vim.api.nvim_create_augroup("win_autoresize", { clear = true }),
  command = "wincmd =",
})

vim.api.nvim_create_autocmd("BufEnter", {
  desc = "Quit nvim if only one special window is left",
  pattern = "*",
  group = vim.api.nvim_create_augroup("auto_close_win", { clear = true }),
  callback = function()
    local quit_filetypes = { "qf", "NvimTree" }
    local wins = vim.api.nvim_tabpage_list_wins(0)

    if #wins ~= 1 then
      return
    end

    local buf = vim.api.nvim_win_get_buf(wins[1])
    local ft = vim.api.nvim_get_option_value("filetype", { buf = buf })

    if vim.tbl_contains(quit_filetypes, ft) then
      vim.cmd("qall")
    end
  end,
})

vim.api.nvim_create_user_command(
  "PackClean",
  [[
  try
    packdel ++all
  catch /^Vim(packdel):E5809:/
    echomsg "No unused plugins to clean"
  endtry
]],
  { desc = "Remove unused vim.pack plugins" }
)
vim.api.nvim_create_user_command("PackUpdate", "packupdate<bang> <args>", {
  desc = "Update vim.pack plugins",
  nargs = "*",
  bang = true,
})

-- ═══════════════════════════════════════════════════════════════
--  TypeScript LSP commands
-- ═══════════════════════════════════════════════════════════════
vim.api.nvim_create_user_command("TsLspSwitch", function()
  require("utils.ts_lsp").switch()
end, { desc = "Switch TypeScript LSP for the current project" })

vim.api.nvim_create_user_command("TsLspAuto", function()
  require("utils.ts_lsp").auto()
end, { desc = "Restore automatic TypeScript LSP selection for the current project" })

vim.api.nvim_create_user_command("TsLspInfo", function()
  require("utils.ts_lsp").info()
end, { desc = "Show the TypeScript LSP choice for the current project" })
