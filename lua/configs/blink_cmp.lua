local blink = require("blink.cmp")
local css_in_js = require("css_in_js")

local function resolve_timeout_ms(_, item)
  local source = type(item.labelDetails) == "table" and item.labelDetails.description
  if item.client_name == "vtsls" and type(source) == "string" and source ~= "" then
    return 0
  end
  return 100
end

blink.setup({
  keymap = {
    preset = "none",
    ["<C-j>"] = { "select_next", "fallback" },
    ["<C-k>"] = { "select_prev", "fallback" },
    ["<CR>"] = { "accept", "fallback" },
    ["<C-e>"] = { "hide", "fallback" },
    ["<C-space>"] = { "show", "show_documentation", "hide_documentation" },
    ["<Tab>"] = { "snippet_forward", "fallback" },
    ["<S-Tab>"] = { "snippet_backward", "fallback" },
  },

  appearance = {
    nerd_font_variant = "mono",
    use_nvim_cmp_as_default = true,
  },

  snippets = {
    preset = "default",
  },

  completion = {
    keyword = { range = "full" },

    accept = {
      ---@diagnostic disable-next-line: assign-type-mismatch -- The pinned patch adds per-item timeouts.
      resolve_timeout_ms = require("configs.blink_cmp_patch").active and resolve_timeout_ms or nil,
      auto_brackets = { enabled = true },
    },

    list = {
      selection = {
        preselect = true,
        auto_insert = true,
      },
    },

    menu = {
      auto_show = true,
      border = "rounded",

      draw = {
        treesitter = { "lsp" },

        columns = {
          { "kind_icon" },
          { "label", gap = 1 },
          { "kind" },
        },

        components = {
          source_name = {
            width = { max = 30 },
            text = function(ctx)
              return "[" .. ctx.source_name .. "]"
            end,
            highlight = "BlinkCmpSource",
          },
        },
      },
    },

    documentation = {
      auto_show = true,
      auto_show_delay_ms = 200,
      window = { border = "rounded" },
    },

    ghost_text = { enabled = false },
  },

  sources = {
    default = { "lazydev", "lsp", "css_in_js", "path", "snippets", "buffer" },
    providers = {
      lsp = {
        async = function(ctx)
          return ctx.mode == "default" and css_in_js.context(ctx.bufnr, ctx.cursor[1] - 1, ctx.cursor[2]) ~= nil
        end,
        transform_items = css_in_js.filter_lsp_items,
      },
      css_in_js = {
        name = "CSS-in-JS",
        module = "css_in_js",
      },
      lazydev = {
        name = "LazyDev",
        module = "lazydev.integrations.blink",
        score_offset = 100,
      },
    },
  },

  signature = {
    enabled = true,
    window = { border = "rounded" },
  },

  cmdline = {
    enabled = true,
    keymap = { preset = "cmdline" },
    sources = function()
      local type = vim.fn.getcmdtype()
      if type == "/" or type == "?" then
        return { "buffer" }
      end
      if type == ":" or type == "@" then
        return { "cmdline", "buffer" }
      end
      return {}
    end,
    completion = {
      list = { selection = { preselect = false, auto_insert = true } },
      menu = {
        auto_show = function(ctx)
          return ctx.mode == "cmdwin"
        end,
      },
      ghost_text = { enabled = true },
    },
  },

  fuzzy = {
    implementation = "prefer_rust_with_warning",
  },
})
