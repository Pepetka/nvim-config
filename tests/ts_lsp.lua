vim.opt.rtp:prepend(vim.fn.getcwd())
local root = vim.fn.tempname()
vim.fn.mkdir(root, "p")
local ts = require("utils.ts_lsp")

local function put(path, content)
  path = root .. "/" .. path
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  assert(vim.fn.writefile({ content or "" }, path) == 0)
  return path
end

local function selected(dir)
  local buf = vim.fn.bufadd(put(dir .. "/src/index.ts"))
  local project = assert(ts.root(buf))
  return ts.selected(project), buf
end

local ok, err = xpcall(function()
  for i, case in ipairs({
    { "^5.9.1", "vtsls" },
    { ">=5.0.0 <6.0.0", "vtsls" },
    { ">=5 <6.0.0-0", "vtsls" },
    { "< 6", "vtsls" },
    { "^4.9 || ~5.8", "vtsls" },
    { "4.9 - 5.9", "vtsls" },
    { "npm:typescript@>=5 <6", "vtsls" },
    { "npm:@typescript/typescript6@^6.0.1", "tsgo" },
    { "^5 || ^6", "tsgo" },
    { ">=6 <5", "tsgo" },
    { "latest", "tsgo" },
  }) do
    local dir = "range/" .. i
    put(dir .. "/package.json", vim.json.encode({ peerDependencies = { typescript = case[1] } }))
    assert(selected(dir) == case[2], case[1])
  end
  put("workspace/.git/HEAD")
  put("workspace/package.json", '{"devDependencies":{"typescript":"5.9.1"}}')
  put("workspace/packages/shared/package.json", "{}")
  assert(selected("workspace/packages/shared") == "vtsls", "inherited workspace TypeScript")
  put("workspace/independent/bun.lock")
  put("workspace/independent/package.json", "{}")
  assert(selected("workspace/independent") == "tsgo", "nearer lockfile than Git")
  put("locks/pnpm-lock.yaml")
  put("locks/package.json", '{"devDependencies":{"typescript":"5.9.1"}}')
  put("locks/app/yarn.lock")
  put("locks/app/package.json", "{}")
  assert(selected("locks/app") == "tsgo", "nearer lockfile of a different kind")
  put("installed/package.json", '{"devDependencies":{"typescript":"^6"}}')
  put("installed/node_modules/typescript/package.json", '{"name":"typescript","version":"5.9.2"}')
  assert(selected("installed") == "vtsls", "installed TypeScript wins")

  vim.env.XDG_DATA_HOME = root .. "/data"
  vim.env.PATH = root .. "/bin"
  put("missing/package.json", "{}")
  local choice, buf = selected("missing")
  assert(choice == "tsgo")
  local messages = {}
  vim.notify = function(message)
    messages[#messages + 1] = message
  end
  for _ = 1, 2 do
    ts.root_dir("tsgo")(buf, function()
      error("started unavailable native server")
    end)
  end
  assert(#messages == 1 and messages[1]:find("tsc"), "one actionable missing compiler warning per project")
end, debug.traceback)
vim.fn.delete(root, "rf")
assert(ok, err)
print("TypeScript LSP selection passed")
