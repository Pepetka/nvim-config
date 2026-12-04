local add = vim.pack.add

add({
  "https://github.com/nvim-tree/nvim-tree.lua",
  "https://github.com/ibhagwan/fzf-lua",
  "https://codeberg.org/andyg/leap.nvim",
  "https://github.com/christoomey/vim-tmux-navigator",
  "https://github.com/lewis6991/gitsigns.nvim",
  "https://github.com/dlyongemallo/diffview-plus.nvim",
  "https://github.com/akinsho/toggleterm.nvim",
  "https://github.com/folke/trouble.nvim",
  "https://github.com/rachartier/tiny-inline-diagnostic.nvim",
  "https://github.com/kevinhwang91/nvim-bqf",
  "https://github.com/folke/todo-comments.nvim",
  "https://github.com/max397574/better-escape.nvim",
  "https://github.com/nvim-mini/mini.ai",
  "https://github.com/nvim-mini/mini.pairs",
  "https://github.com/kylechui/nvim-surround",
  "https://github.com/windwp/nvim-ts-autotag",
  "https://github.com/folke/ts-comments.nvim",
  "https://github.com/nvim-mini/mini.cursorword",
  "https://github.com/mfussenegger/nvim-dap",
  { src = "https://github.com/igorlfs/nvim-dap-view", version = vim.version.range("1.*") },
})

vim.cmd.packadd("tab-buffers.nvim")
require("configs.tab_buffers")

require("configs.tree")
require("configs.fzf_lua")
require("configs.leap")
require("configs.gitsigns")
require("configs.toggleterm")
require("configs.trouble")
require("configs.tiny_inline_diagnostic")
require("configs.bqf")
require("configs.todo_comments")
require("configs.better_escape")
require("configs.pairs")
require("configs.surround")
require("configs.autotag")
require("configs.ts_comments")
require("configs.cursorword")
require("configs.ai")

require("configs.dap_signs")

local function configure_on_require(names, configs)
  local function configure()
    for _, config in ipairs(configs) do
      if not package.loaded[config] then
        require(config)
      end
    end
  end

  for _, name in ipairs(names) do
    if package.loaded[name] or package.preload[name] then
      configure()
      return
    end
  end

  local function load(requested)
    for _, name in ipairs(names) do
      package.preload[name] = nil
    end
    -- LuaJIT marks the requested module as loading before calling its preloader.
    package.loaded[requested] = nil
    configure()
    return require(requested)
  end

  for _, name in ipairs(names) do
    package.preload[name] = load
  end
end

-- Session restoration and command completion can request the settings module first.
configure_on_require({ "diffview", "diffview.config" }, { "configs.diffview" })
configure_on_require({ "dap", "dap-view", "dap-view.setup" }, { "configs.dap", "configs.dap_view" })
