local api = vim.api
local import = 'import { externalName } from "./dependency";'
local name = "externalName"

if ... == "fixture" then
  local _, case, timeout = ...
  vim.opt.rtp:prepend(vim.fn.getcwd())
  vim.opt.packpath:append(vim.fn.stdpath("data") .. "/site")
  require("configs.blink_cmp_patch").add()
  assert(require("configs.blink_cmp_patch").active, "the pinned Blink patch was not loaded")
  if case == "policy" then
    vim.opt.packpath:prepend(vim.fn.getcwd())
    vim.cmd.packadd("css-in-js.nvim")
    require("configs.blink_cmp")
    local timeout_for = require("blink.cmp.config").completion.accept.resolve_timeout_ms
    assert(type(timeout_for) == "function")
    assert(timeout_for({}, { client_name = "vtsls", labelDetails = { description = "react" } }) == 0)
    assert(timeout_for({}, { client_name = "vtsls", labelDetails = {} }) == 100)
    assert(timeout_for({}, { client_name = "tsgo", labelDetails = { description = "react" } }) == 100)
    return
  end
  local blink = require("blink.cmp")
  local buf = api.nvim_get_current_buf()
  local top = "// original"
  local line = "void externa"
  local bottom = case == "utf16" and "// 🪐after" or "// after"
  api.nvim_buf_set_lines(buf, 0, -1, false, { top, line, bottom })
  api.nvim_win_set_cursor(0, { 2, #line - 1 })
  vim.bo.filetype = "typescript"
  local edit =
    { range = { start = { line = 0, character = 0 }, ["end"] = { line = 0, character = 0 } }, newText = import .. "\n" }
  local callbacks = {}
  local source = {}
  if case == "utf16" then
    local get_client = vim.lsp.get_client_by_id
    vim.lsp.get_client_by_id = function(id)
      if id == 12345 then
        return { offset_encoding = "utf-16" }
      end
      return get_client(id)
    end
  end
  function source.new()
    return source
  end
  function source:get_completions(_, reply)
    local eager = case == "eager" or case == "eager_and_late"
    reply({
      items = {
        {
          label = name,
          kind = 6,
          client_id = case == "utf16" and 12345 or nil,
          additionalTextEdits = eager and { edit } or nil,
        },
      },
      is_incomplete_forward = false,
      is_incomplete_backward = false,
    })
  end
  function source:resolve(item, reply)
    local function respond()
      local copy = vim.deepcopy(item)
      copy.additionalTextEdits = { edit }
      if case == "ready" or case == "typeahead" then
        copy.insertText = "externalNameResolved"
      end
      if case == "after" or case == "utf16" or case == "eager_and_late" then
        local col = case == "utf16" and 5 or 3
        copy.additionalTextEdits[2] = {
          range = { start = { line = 2, character = col }, ["end"] = { line = 2, character = col + 5 } },
          newText = "later",
        }
      end
      reply(copy)
    end
    table.insert(callbacks, respond)
  end
  package.preload.blink_delayed_import_test = function()
    return source
  end
  blink.setup({
    keymap = { preset = "none", ["<CR>"] = { case == "select_first" and "select_and_accept" or "accept", "fallback" } },
    sources = { default = { "test" }, providers = { test = { name = "Test", module = "blink_delayed_import_test" } } },
    completion = {
      list = { selection = { preselect = case ~= "select_first", auto_insert = false } },
      documentation = { auto_show = false },
      accept = { resolve_timeout_ms = timeout, auto_brackets = { enabled = false } },
    },
    fuzzy = { implementation = "lua" },
  })
  _G.accept_test = {
    buf = buf,
    visible = function()
      local selected = blink.get_selected_item()
      if case == "select_first" then
        return blink.is_menu_visible() and blink.get_items()[1].label == name
      end
      return #callbacks > 0 and blink.is_menu_visible() and selected and selected.label == name
    end,
    release = function()
      for _, cb in ipairs(callbacks) do
        cb()
      end
      callbacks = {}
      vim.schedule(function()
        accept_test.drained = true
      end)
    end,
  }
  return
end

local function test(case)
  local child = vim.fn.jobstart(
    { vim.v.progpath, "--embed", "--headless", "-u", "NONE", "-i", "NONE", "-n" },
    { rpc = true }
  )
  local function lua(code, ...)
    return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
  end
  local function input(keys)
    vim.rpcrequest(child, "nvim_input", keys)
  end
  local function until_true(code)
    return vim.wait(2500, function()
      local result = lua(code)
      return result ~= nil and result ~= vim.NIL and result ~= false
    end, 5)
  end
  local function lines()
    return lua("return vim.api.nvim_buf_get_lines(accept_test.buf,0,-1,false)")
  end
  local function release()
    lua("accept_test.drained=false; accept_test.release()")
    assert(until_true("return accept_test.drained"), "source did not deliver its reply")
  end
  local ok, err = xpcall(function()
    local timeout = (case == "timeout" or case == "typing_while_waiting" or case == "leave_while_waiting") and 100 or 0
    lua("assert(loadfile('tests/blink_accept.lua'))('fixture', ...)", case, timeout)
    if case == "policy" then
      return
    end
    input("A")
    assert(until_true("return vim.fn.mode()=='i'"))
    input("l")
    assert(until_true("return accept_test.visible()"), "menu did not open")
    if case == "ready" then
      release()
    end
    input(case == "buffered_keys" and "<CR>()" or "<CR>")
    assert(until_true("return not require('blink.cmp').is_menu_visible()"), "menu still open")
    if case == "typing_while_waiting" then
      input("()")
    end
    if case == "leave_while_waiting" then
      lua("vim.cmd.enew(); vim.api.nvim_buf_set_lines(0,0,-1,false,{'other buffer'})")
    end
    assert(
      until_true(
        "return table.concat(vim.api.nvim_buf_get_lines(accept_test.buf,0,-1,false),'\\n'):find('void externalName',1,true)"
      ),
      "primary edit did not land"
    )
    local expected_line = (case == "typing_while_waiting" or case == "buffered_keys") and "void externalName()"
      or "void externalName"
    if case == "ready" then
      expected_line = "void externalNameResolved"
    end
    if case == "typeahead" or case == "after" then
      input(case == "after" and "<CR>()" or "()")
      assert(until_true("return vim.api.nvim_get_current_line():sub(-2)=='()'"))
      if case == "typeahead" then
        expected_line = expected_line .. "()"
      end
    elseif case == "switch" then
      input("<Esc>")
      assert(until_true("return vim.fn.mode()=='n'"))
      lua("vim.cmd.enew(); vim.api.nvim_buf_set_lines(0,0,-1,false,{'other buffer'})")
    elseif case == "conflict" then
      lua("vim.api.nvim_buf_set_text(accept_test.buf,0,0,0,0,{'// manual',''})")
    elseif case == "utf16" then
      lua("vim.api.nvim_buf_set_text(accept_test.buf,2,0,2,0,{'Ω '})")
    elseif case == "undo" then
      input("<Esc>u")
      assert(
        until_true(
          "return not table.concat(vim.api.nvim_buf_get_lines(accept_test.buf,0,-1,false)):find('void externalName',1,true)"
        )
      )
    elseif case == "wipe" then
      lua(
        "vim.api.nvim_buf_delete(accept_test.buf,{force=true}); vim.api.nvim_buf_set_lines(0,0,-1,false,{'surviving buffer'})"
      )
    end
    local before = case ~= "wipe" and lines() or {}
    release()
    if case == "wipe" then
      assert(
        lua(
          "return not vim.api.nvim_buf_is_valid(accept_test.buf) and vim.api.nvim_get_current_line()=='surviving buffer'"
        )
      )
      return
    end
    local expected = { import, "// original", expected_line, "// after" }
    if case == "after" then
      expected = { import, "// original", expected_line, "()", "// later" }
    end
    if case == "eager_and_late" then
      expected[4] = "// later"
    end
    if case == "utf16" then
      expected[4] = "Ω // 🪐later"
    end
    if case == "undo" or case == "conflict" then
      expected = before
    end
    assert(vim.deep_equal(lines(), expected), "buffer: " .. vim.inspect(lines()))
    if case == "switch" or case == "leave_while_waiting" then
      assert(
        lua(
          "return vim.api.nvim_get_current_line()=='other buffer' and vim.api.nvim_get_current_buf()~=accept_test.buf"
        ),
        "wrong buffer"
      )
    end
  end, debug.traceback)
  vim.rpcnotify(child, "nvim_command", "qa!")
  vim.fn.jobwait({ child }, 2000)
  return ok, err
end

local errors = {}
for _, case in ipairs({
  "policy",
  "ready",
  "timeout",
  "typing_while_waiting",
  "typeahead",
  "buffered_keys",
  "switch",
  "leave_while_waiting",
  "eager",
  "eager_and_late",
  "after",
  "utf16",
  "conflict",
  "undo",
  "wipe",
  "select_first",
}) do
  local ok, err = test(case)
  if not ok then
    table.insert(errors, case .. ": " .. err)
  end
end
assert(#errors == 0, table.concat(errors, "\n"))
print("Blink completion acceptance passed")
