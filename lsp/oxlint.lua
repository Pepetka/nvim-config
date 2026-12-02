local tools = require("utils.js_tools")
local oxlint = require("utils.oxlint")

---@type vim.lsp.Config
return {
  filetypes = tools.filetypes,
  root_dir = function(buf, on_dir)
    local tool = oxlint.tool(buf)
    if tool then
      on_dir(tool.root)
    end
  end,
  cmd = function(dispatchers, config)
    local tool = assert(tools.project(config.root_dir).oxlint, "Oxlint configuration disappeared")
    local cmd = { tool.command, "--lsp" }
    config.cmd = cmd
    config.cmd_env = tool.env
    return vim.lsp.rpc.start(cmd, dispatchers, { cwd = tool.root, env = tool.env })
  end,
  before_init = function(params, config)
    params.initializationOptions =
      { { workspaceUri = vim.uri_from_fname(config.root_dir), options = vim.empty_dict() } }
  end,
  reuse_client = function(client, config)
    return oxlint.matches(client, tools.project(config.root_dir).oxlint)
  end,
  handlers = {
    ["textDocument/publishDiagnostics"] = function(err, result, ctx)
      local buf = result and vim.fn.bufnr(vim.uri_to_fname(result.uri))
      if buf and buf > 0 and vim.lsp.buf_is_attached(buf, ctx.client_id) then
        vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
      end
    end,
  },
}
