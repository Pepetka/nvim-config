local add = vim.pack.add

add({
  "https://github.com/nvim-treesitter/nvim-treesitter",
  "https://github.com/mason-org/mason.nvim",
  "https://github.com/mason-org/mason-lspconfig.nvim",
  "https://github.com/stevearc/conform.nvim",
  "https://github.com/mfussenegger/nvim-lint",
})
require("configs.blink_cmp_patch").add()

vim.cmd.packadd("css-in-js.nvim")
require("configs.css_in_js")
vim.cmd.packadd("stable-folds.nvim")
require("configs.stable_folds")

require("configs.treesitter")
require("configs.mason")
require("configs.lsp")
require("configs.blink_cmp")
require("configs.conform")
require("configs.lint")
