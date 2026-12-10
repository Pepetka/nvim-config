local api = vim.api

local function run()
  local root = vim.fn.tempname()
  vim.fn.mkdir(root .. "/a", "p")
  vim.fn.mkdir(root .. "/b", "p")
  root = assert(vim.uv.fs_realpath(root))

  local function only_client(buf, name, directory)
    local clients = vim.tbl_filter(function(client)
      return client.name == "tsgo" or client.name == "vtsls"
    end, vim.lsp.get_clients({ bufnr = buf }))
    if #clients == 1 and clients[1].name == name and clients[1].config.root_dir == directory then
      return clients[1].id
    end
  end

  local function expect_client(buf, name, directory)
    local id
    assert(
      vim.wait(10000, function()
        id = only_client(buf, name, directory)
        return id ~= nil
      end, 10),
      name .. " did not attach to " .. api.nvim_buf_get_name(buf) .. " at " .. directory
    )
    return id
  end

  local function write_config(path)
    vim.cmd.edit(vim.fn.fnameescape(root .. "/" .. path))
    vim.bo.undofile = false
    api.nvim_buf_set_lines(0, 0, -1, false, { "{}" })
    vim.cmd.write()
  end

  local ok, err = xpcall(function()
    vim.fn.writefile({}, root .. "/bun.lock")
    vim.fn.writefile({ '{"compilerOptions":{"strict":true}}' }, root .. "/tsconfig.json")
    local buffers = {}
    for _, package in ipairs({ "a", "b" }) do
      local dir = root .. "/" .. package
      vim.fn.writefile({ "{}" }, dir .. "/package.json")
      vim.fn.writefile({ "export const value = 1" }, dir .. "/index.ts")
      vim.cmd.edit(vim.fn.fnameescape(dir .. "/index.ts"))
      buffers[package] = api.nvim_get_current_buf()
    end
    local shared = expect_client(buffers.a, "tsgo", root)
    assert(expect_client(buffers.b, "tsgo", root) == shared)

    local ns = api.nvim_create_namespace("workspace diagnostics")
    local diagnostics = {}
    for _, col in ipairs({ 3, 7, 14 }) do
      diagnostics[#diagnostics + 1] = { lnum = 0, col = col, message = "test diagnostic" }
    end
    vim.diagnostic.set(ns, buffers.b, diagnostics)
    api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd.normal("3]d")
    assert(api.nvim_win_get_cursor(0)[2] == 14, "3]d did not reach the third diagnostic")
    vim.cmd.normal("2[d")
    assert(api.nvim_win_get_cursor(0)[2] == 3, "2[d did not move back two diagnostics")
    vim.diagnostic.reset(ns, buffers.b)

    vim.cmd.TsLspSwitch()
    expect_client(buffers.b, "vtsls", root .. "/b")
    assert(only_client(buffers.a, "tsgo", root) == shared, "switching b restarted a")
    vim.cmd.TsLspAuto()
    assert(expect_client(buffers.b, "tsgo", root) == shared, "b did not reuse the original client")

    vim.cmd.TsLspSwitch()
    vim.cmd.TsLspAuto()
    local queued = false
    vim.schedule(function()
      vim.schedule(function()
        queued = true
      end)
    end)
    assert(vim.wait(10000, function()
      if not queued then
        return false
      end
      for _, client in ipairs(vim.lsp.get_clients({ bufnr = buffers.b, _uninitialized = true })) do
        if not client.initialized and not client:is_stopped() then
          return false
        end
      end
      return true
    end, 10))
    assert(only_client(buffers.b, "tsgo", root) == shared, "rapid overrides attached a stale server")

    write_config("b/tsconfig.json")
    local separate = expect_client(buffers.b, "tsgo", root .. "/b")
    assert(separate ~= shared and only_client(buffers.a, "tsgo", root) == shared)
    vim.cmd.write()
    assert(only_client(buffers.b, "tsgo", root .. "/b") == separate, "saving the config restarted b")

    assert(vim.fn.delete(root .. "/b/tsconfig.json") == 0)
    api.nvim_set_current_buf(buffers.b)
    assert(expect_client(buffers.b, "tsgo", root) == shared, "b did not follow the removed config")

    write_config("a/package-lock.json")
    assert(expect_client(buffers.a, "tsgo", root .. "/a") ~= shared, "new lockfile shared the outer workspace")
    assert(only_client(buffers.b, "tsgo", root) == shared)
  end, debug.traceback)

  for _, client in ipairs(vim.lsp.get_clients()) do
    client:stop(true)
  end
  vim.fn.delete(root, "rf")
  if not ok then
    io.stderr:write(err .. "\n")
    vim.cmd("cquit! 1")
  end
  io.stdout:write("TypeScript workspace client reuse and per-package switching passed\n")
  vim.cmd("qa!")
end

if vim.v.vim_did_enter == 1 then
  run()
else
  api.nvim_create_autocmd("VimEnter", { once = true, callback = vim.schedule_wrap(run) })
end
