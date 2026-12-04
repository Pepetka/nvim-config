local config = require("utils.js_lint_lsp").config("oxlint", "--lsp", require("utils.oxlint_diagnostics").start)
config.before_init = function(params, client_config)
  params.initializationOptions = {
    { workspaceUri = vim.uri_from_fname(client_config.root_dir), options = vim.empty_dict() },
  }
end
return config
