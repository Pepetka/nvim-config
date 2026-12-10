local config = require("utils.js_lint_lsp").config("eslint", "--stdio")
config.settings = {
  validate = "on",
  -- Neovim pulls diagnostics on edits. Compute save-time fixes even before the first pull.
  run = "onSave",
  format = false,
  quiet = false,
  onIgnoredFiles = "off",
  experimental = vim.empty_dict(),
  codeActionOnSave = { enable = true, mode = "all" },
  codeAction = {
    disableRuleComment = { enable = true, location = "separateLine" },
    showDocumentation = { enable = true },
  },
  problems = { shortenToSingleLine = false },
  rulesCustomizations = {},
  nodePath = "",
}
config.before_init = function(_, client_config)
  local root = client_config.root_dir
  client_config.settings.useFlatConfig = require("utils.js_tools").project(root).eslint.flat
  client_config.settings.workspaceFolder = { uri = vim.uri.from_fname(root), name = vim.fs.basename(root) }
  client_config.settings.workingDirectory = { directory = root }
end
config.handlers["eslint/confirmESLintExecution"] = function()
  return 4
end
config.handlers["eslint/noLibrary"] = function(_, params)
  vim.notify_once("ESLint could not load the project library for " .. params.source.uri, vim.log.levels.WARN)
  return vim.NIL
end
config.handlers["eslint/noConfig"] = function()
  return vim.NIL
end
config.handlers["eslint/probeFailed"] = config.handlers["eslint/noConfig"]
return config
