local svelte_plugin_path = vim.fn.stdpath("data")
  .. "/mason/packages/svelte-language-server/node_modules/typescript-svelte-plugin"
local project = require("utils.js_project")

local global_plugins = {
  {
    name = "typescript-svelte-plugin",
    location = svelte_plugin_path,
    enableForWorkspaceTypeScriptVersions = true,
  },
}

local function standalone_without_svelte(root)
  if not root or vim.env.NODE_PATH or vim.env.NODE_OPTIONS or vim.fn.isdirectory(root .. "/node_modules") ~= 1 then
    return false
  end
  local manifest = project.read_json(root .. "/package.json")
  if not manifest or manifest.workspaces or manifest.svelte or project.boundary(root) ~= root then
    return false
  end
  for _, section in pairs(manifest) do
    if type(section) == "table" and section.svelte then
      return false
    end
  end
  for name in vim.fs.dir(root) do
    if vim.startswith(name, "svelte.config.") then
      return false
    end
  end
  local tsconfig = root .. "/tsconfig.json"
  local config = project.read_json(vim.uv.fs_stat(tsconfig) and tsconfig or root .. "/jsconfig.json")
  if not config or config.extends or config.references then
    return false
  end
  local plugins = vim.tbl_get(config, "compilerOptions", "plugins") or {}
  if type(plugins) ~= "table" then
    return false
  end
  for _, plugin in ipairs(plugins) do
    if type(plugin) ~= "table" or plugin.name == "typescript-svelte-plugin" then
      return false
    end
  end
  for dir in vim.fs.parents(root .. "/package.json") do
    if
      vim.uv.fs_stat(dir .. "/node_modules/svelte")
      or vim.uv.fs_stat(dir .. "/.pnp.cjs")
      or vim.uv.fs_stat(dir .. "/.pnp.js")
      or vim.uv.fs_stat(dir .. "/pnpm-workspace.yaml")
      or (dir ~= root and vim.uv.fs_stat(dir .. "/package.json"))
    then
      return false
    end
  end
  return true
end

---@type vim.lsp.Config
return {
  cmd = { "vtsls", "--stdio" },
  root_dir = require("utils.ts_lsp").root_dir("vtsls"),
  before_init = function(_, config)
    local tsserver = vim.tbl_get(config.settings, "vtsls", "tsserver")
    if tsserver and tsserver.globalPlugins and standalone_without_svelte(config.root_dir) then
      tsserver.globalPlugins = vim.tbl_filter(function(plugin)
        return plugin.name ~= "typescript-svelte-plugin" or plugin.location ~= svelte_plugin_path
      end, tsserver.globalPlugins)
    end
  end,
  filetypes = {
    "javascript",
    "javascriptreact",
    "typescript",
    "typescriptreact",
  },
  init_options = {
    hostInfo = "neovim",
  },
  settings = {
    typescript = {
      updateImportsOnFileMove = { enabled = "always" },
      suggest = {
        completeFunctionCalls = true,
      },
      inlayHints = {
        parameterNames = { enabled = "literals", suppressWhenArgumentMatchesName = true },
        parameterTypes = { enabled = true },
        variableTypes = { enabled = true, suppressWhenTypeMatchesName = true },
        propertyDeclarationTypes = { enabled = true },
        functionLikeReturnTypes = { enabled = true },
        enumMemberValues = { enabled = true },
      },
      preferences = {
        importModuleSpecifier = "shortest",
        importModuleSpecifierEnding = "auto",
        quoteStyle = "auto",
        includePackageJsonAutoImports = "auto",
      },
    },
    javascript = {
      updateImportsOnFileMove = { enabled = "always" },
      suggest = {
        completeFunctionCalls = true,
      },
      inlayHints = {
        parameterNames = { enabled = "literals", suppressWhenArgumentMatchesName = true },
        parameterTypes = { enabled = true },
        variableTypes = { enabled = true, suppressWhenTypeMatchesName = true },
        propertyDeclarationTypes = { enabled = true },
        functionLikeReturnTypes = { enabled = true },
        enumMemberValues = { enabled = true },
      },
      preferences = {
        importModuleSpecifier = "shortest",
        importModuleSpecifierEnding = "auto",
        quoteStyle = "auto",
        includePackageJsonAutoImports = "auto",
      },
    },
    vtsls = {
      autoUseWorkspaceTsdk = true,
      tsserver = {
        globalPlugins = global_plugins,
      },
      experimental = {
        completion = {
          enableServerSideFuzzyMatch = true,
          entriesLimit = 200,
        },
        maxInlayHintLength = 30,
      },
    },
  },
}
