local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(root .. "/pack/local/opt/css-in-js.nvim")
vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")
vim.opt.packpath:append(vim.fn.stdpath("data") .. "/site")
vim.cmd.packadd("nvim-treesitter")
require("configs.blink_cmp_patch").add()
require("configs.blink_cmp")

local sources = require("blink.cmp.sources.lib")
local context = require("blink.cmp.completion.trigger.context")
local tree = require("blink.cmp.sources.lib.tree")
local lsp = sources.get_provider_by_id("lsp")
local css = sources.get_provider_by_id("css_in_js")
local line = "const host = styled.div`color: ${theme.color};`;"
vim.bo.filetype = "typescriptreact"
vim.api.nvim_buf_set_lines(0, 0, -1, false, { line })

---@type fun(response: blink.cmp.CompletionResponse)?
local reply_lsp
lsp.module.get_completions = function(_, _, callback)
  reply_lsp = callback
  return function()
    if reply_lsp == callback then
      reply_lsp = nil
    end
  end
end

local id = 0
local function complete(word, css_items)
  id = id + 1
  local col = assert(line:find(word, 1, true))
  vim.api.nvim_win_set_cursor(0, { 1, col })
  local ctx = context.new({
    id = id,
    providers = { "lsp", "css_in_js" },
    initial_trigger_kind = "manual",
    trigger_kind = "manual",
  })
  css.module.get_completions = function(_, _, callback)
    callback({ items = css_items, is_incomplete_forward = true, is_incomplete_backward = true })
    return function() end
  end
  reply_lsp = nil
  local visible
  tree.new(ctx):get_completions(ctx, function(items)
    visible = items
  end)
  local first = visible
  assert(reply_lsp)({ items = { { label = "hostItem" } }, is_incomplete_forward = true, is_incomplete_backward = true })
  assert(visible and visible.lsp[1].label == "hostItem", "missing late host completion")
  return first
end

local first = complete("color:", { { label = "color" } })
assert(first and first.css_in_js[1].label == "color", "CSS completion waited for the host LSP")
complete("color:", {})
assert(complete("theme", {}) == nil, "interpolation should wait for the host LSP")
assert(complete("host", {}) == nil, "TypeScript should wait for the host LSP")
print("Blink CSS and TypeScript completion routing passed")
