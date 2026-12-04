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

  put("native/bun.lock")
  put("native/tsconfig.json", "{}")
  local function native_binary(path)
    assert(vim.fn.setfperm(put(path .. "/node_modules/.bin/tsgo", "#!/bin/sh"), "rwxr-xr-x") == 1)
  end
  native_binary("native")
  local function expect_workspace(package, workspace)
    put(package .. "/package.json", "{}")
    local name, buf = selected(package)
    assert(ts.root(buf) == vim.uv.fs_realpath(root .. "/" .. package), "unexpected package root: " .. ts.root(buf))
    local actual
    ts.root_dir(name)(buf, function(dir)
      actual = dir
    end)
    assert(actual == vim.uv.fs_realpath(root .. "/" .. workspace), package .. " used " .. tostring(actual))
  end
  expect_workspace("native/a", "native")
  expect_workspace("native/b", "native")
  put("native/b/jsconfig.json", "{}")
  expect_workspace("native/b", "native/b")
  native_binary("native/custom")
  expect_workspace("native/custom", "native/custom")
  put("native/independent/yarn.lock")
  native_binary("native/independent")
  expect_workspace("native/independent/app", "native/independent/app")
  expect_workspace("native/node_modules/dependency", "native/node_modules/dependency")

  vim.env.NODE_PATH, vim.env.NODE_OPTIONS = nil, nil
  local vtsls = dofile("lsp/vtsls.lua")
  local function has_svelte_plugin()
    local config = { root_dir = vim.uv.fs_realpath(root .. "/web"), settings = vim.deepcopy(vtsls.settings) }
    local tsserver = assert(vim.tbl_get(config.settings, "vtsls", "tsserver"))
    table.insert(tsserver.globalPlugins, { name = "another-plugin" })
    vtsls.before_init({}, config)
    assert(tsserver.globalPlugins[#tsserver.globalPlugins].name == "another-plugin")
    return tsserver.globalPlugins[1].name == "typescript-svelte-plugin"
  end
  put("web/yarn.lock")
  put("web/node_modules/.keep")
  put("web/tsconfig.json", '{"compilerOptions":{"plugins":[{"name":"next"}]}}')
  put("web/package.json", "{}")
  assert(not has_svelte_plugin(), "plain standalone project loaded the Svelte plugin")
  put("web/package.json", '{"peerDependencies":{"svelte":"^5"}}')
  assert(has_svelte_plugin(), "declared Svelte dependency")
  put("web/package.json", '{"workspaces":["packages/*"]}')
  assert(has_svelte_plugin(), "a workspace can contain Svelte packages")
  put("web/package.json", "{}")
  for _, config in ipairs({
    '{"extends":"./base.json"}',
    '{"references":[{"path":"../ui"}]}',
    '{"compilerOptions":{"plugins":[{"name":"typescript-svelte-plugin","assumeIsSvelteProject":true}]}}',
    "{ /* JSONC */ }",
  }) do
    put("web/tsconfig.json", config)
    assert(has_svelte_plugin(), "project-specific Svelte detection: " .. config)
  end
  put("web/tsconfig.json", "{}")
  put("web/svelte.config.mjs")
  assert(has_svelte_plugin(), "Svelte config")
  assert(vim.fn.delete(root .. "/web/svelte.config.mjs") == 0)
  put("web/.pnp.cjs")
  assert(has_svelte_plugin(), "Plug'n'Play resolver")
  assert(vim.fn.delete(root .. "/web/.pnp.cjs") == 0)
  put("node_modules/svelte/package.json", "{}")
  assert(has_svelte_plugin(), "Svelte module resolved from an ancestor")
  assert(vim.fn.delete(root .. "/node_modules/svelte", "rf") == 0)
  put("web/node_modules/svelte/package.json", "{}")
  assert(has_svelte_plugin(), "installed transitive Svelte dependency")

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
