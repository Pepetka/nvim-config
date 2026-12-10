# Project Overview

Personal Neovim configuration (Lua, Neovim 0.13+, `vim.pack`). Targets the live config directory at `~/.config/nvim`.

## Technology Stack

- **Plugin manager:** `vim.pack` with lockfile `nvim-pack-lock.json`
- **LSP:** native `vim.lsp.config` + `mason.nvim` + `mason-lspconfig.nvim`
- **Completion:** `blink.cmp` (sources: `lazydev`, `lsp`, `css_in_js`, `path`, `snippets`, `buffer`)
- **Fuzzy finder:** `fzf-lua`
- **File tree:** `nvim-tree.lua`
- **Status/tab line:** `lualine.nvim` / local `tab-buffers.nvim` tabline
- **Dashboard:** local `dashboard.nvim` (typed blocks, pure core, native rendering and theme lifecycle)
- **Colorscheme:** `tokyonight.nvim` (transparent, follows the dotfiles theme engine via `${XDG_CONFIG_HOME:-~/.config}/theme/mode`; supports auto/dark/light policy upstream; terminal buffers inherit host ANSI colors)
- **Formatter:** `conform.nvim` with Oxc, Bun, ESLint fixes and project-configured `prettierd`
- **Linting:** native Oxlint and ESLint LSP, Bun buffer diagnostics, and `nvim-lint` for other languages
- **DAP:** `nvim-dap` + `nvim-dap-view` for JS/TS via `js-debug-adapter` and Go via `delve`
- **Extras:** `leap.nvim`, `vim-tmux-navigator`, `nvim-bqf`, `todo-comments.nvim`, `mini.ai`, `mini.cursorword`
- **Scrollbar:** `nvim-scrollbar` v2 on `main`, native search, screen-line geometry, no minimap

## Load Order

`init.lua` loads: `options` → `mappings` → `core` → `plugins`.

Plugin groups in `lua/plugins/init.lua` load in order: `shared` → `core` → `workflow` → `ui` → `extras`.

DAP and Diffview register their commands and mappings at startup. Their first use loads the host settings,
including when command completion or session restoration requests those settings first.

## Key Files

- `init.lua` — entry point
- `lua/options.lua` — editor options and globals
- `lua/mappings.lua` — global leader maps (`<leader>` = space, `<localleader>` = `\`)
- `lua/core.lua` — autocommands and user commands
  (`:PackClean`, `:PackUpdate`, `:TsLspSwitch`, `:TsLspAuto`, `:TsLspInfo`)
- `lua/plugins/groups/*.lua` — plugin specs
- `lua/configs/*.lua` — per-plugin setup
- `lsp/*.lua` — server configs loaded by `vim.lsp.config` in `lua/configs/lsp.lua`
- `lua/utils/js_tools.lua` — shared per-project lint and formatter selection
- `lua/utils/oxc_config.lua` / `lua/utils/js_lint_lsp.lua` — Oxc executables, JS lint servers and buffer fixes
- `lua/configs/snacks_image.lua` — temporary fixes for private `snacks.image` lifecycle bugs
- `lua/configs/theme.lua` — TokyoNight setup and system mode synchronization
- `lua/utils/colors.lua` — explicit active palette snapshot and semantic color aliases
- `lua/utils/theme_highlights.lua` — personal highlight definitions and ordered UI refreshes
- `lua/utils/editor_highlights.lua` — editor transparency and shared popup highlights
- `pack/local/opt/` — self-contained local plugins, loaded with native `packadd`
- `pack/local/opt/package-info.nvim/` — package.json dependency information, Node helper and tests
- `lua/configs/package_info.lua` — package-info setup
- `pack/local/opt/tab-buffers.nvim/` — tab-local buffer ownership, safe closure, native tabline, fzf/Diffview integrations and tests
- `lua/configs/tab_buffers.lua` — tab-buffers setup and buffer mappings
- `lua/configs/tabline.lua` — optional native tab-buffers panel setup
- `pack/local/opt/css-in-js.nvim/` — CSS template completion/hover, extraction, injection queries and tests
- `lua/configs/css_in_js.lua` — CSS-in-JS filter and styled parser revision
- `pack/local/opt/stable-folds.nvim/` — synchronous fold boundaries, stable closed state and tests
- `lua/configs/stable_folds.lua` — folding setup and personal fold options
- `pack/local/opt/cheatsheet.nvim/` — interactive keymap browser and tests
- `lua/configs/cheatsheet.lua` — personal keymap groups and opening mapping
- `pack/local/opt/dashboard.nvim/` — startup screen, text/action/custom blocks and tests
- `lua/configs/dashboard.lua` / `lua/utils/dashboard.lua` — personal dashboard content, seasonal rules and palette
- `nvim-pack-lock.json` — pinned plugin revisions
- `stylua.toml` — formatter config (120 cols, 2 spaces, Unix endings, AutoPreferDouble)

## Build and Test Commands

No build step. Package-info has focused Node and headless Neovim tests
(see `pack/local/opt/package-info.nvim/README.md`). When editing the config:

- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/theme.lua` — theme/watcher/ANSI regression tests
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/js_tools.lua` — project discovery,
  diagnostics, save-time fixes and range formatting. Requires Bun with `fmt`, Oxlint, Oxfmt and the installed
  plugins. To exercise ESLint on Bun without native lint, set `ESLINT_TEST_PACKAGE` to an installed ESLint 9+
  package directory and install Mason's `eslint-lsp`. Set `VITE_PLUS_NODE_MODULES` to a Vite+
  installation's `node_modules` directory to exercise its real binaries. Set `OXLINT_TEST_NODE_MODULES` to a
  project's `node_modules` containing Oxlint and oxlint-tsgolint to test safe fixes after a dependency type changes.
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/file_linters.lua` — Go package diagnostics,
  Markdown configuration, unsaved Ruff diagnostics, shell syntax and EditorConfig, including duplicate process checks
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/ts_lsp.lua` — TypeScript version ranges,
  project boundaries, vtsls Svelte plugin selection and missing compiler handling
- `NVIM_LOG_FILE=/dev/null nvim --headless -u ./init.lua -i NONE -n -c 'lua dofile("tests/ts_lsp_workspace.lua")'` —
  shared native TypeScript clients, package overrides and new compiler configs with Mason's `tsc` and `vtsls`
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/vtsls_definition.lua` — cold definition
  requests, local bindings and navigation cancellation
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/blink_css.lua` — completion order inside
  styled templates and TypeScript fallback with a pending LSP request
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/blink_accept.lua` — vtsls auto-import
  timing, delayed edits, continued typing, buffer switches and undo on the pinned Blink release
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/dashboard.lua` — dashboard layout snapshots and seasonal content
- `NVIM_LOG_FILE=/dev/null nvim --headless -u ./init.lua -i NONE -n -c 'lua dofile("tests/theme_ui.lua")'` — full theme integration
- `NVIM_LOG_FILE=/dev/null nvim --headless -u ./init.lua -i NONE -n -c 'lua dofile("tests/scrollbar.lua")'` — native scrollbar search, Git marks, diagnostics, splits, folds, fold-column clicks and themes
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/theme_startup.lua` — first dashboard frame, theme changes, resize and reopen with a real RPC UI
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/lualine.lua` — statusline position/progress, search count,
  recording, splits, floats, per-event renders and progress with `tsgo`, `vtsls` and Oxlint in a real RPC UI
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/lualine_startup.lua` — native TUI startup without a black band
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/workflow_startup.lua` — first use of DAP and Diffview from commands, completion and Lua
- `NVIM_LOG_FILE=/dev/null nvim --headless -u ./init.lua -i NONE -n -c 'lua dofile("tests/native_config.lua")'` — native file watching, package commands, link targets and quickfix rendering
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/pack_clean.lua` — repeatable cleanup of inactive packages in an isolated package directory
- `NVIM_LOG_FILE=/dev/null nvim --clean --headless -i NONE -n -l tests/gitsigns_blame.lua` — open a commit from blame with `e` and close it with `<leader>x`
- `NVIM_LOG_FILE=/dev/null nvim --headless -u NONE -i NONE -n -l tests/image.lua` — image buffers, fzf previews and
  Kitty placements in a native TUI; requires ImageMagick and fzf
- `stylua --check .` — verify formatting
- `stylua .` — apply formatting
- `:source %` (`<leader>rs`) — reload current file
- `:restart` (`<leader>re`) — restart Neovim
- `:lsp enable <config>` enables a server configuration. `:lsp stop` and `:lsp restart` act on clients attached to the current buffer.
- `:TsLspSwitch` (`<leader>lT`) — override the TS server for the current project; `:TsLspAuto` (`<leader>lA`) restores automatic selection
- `:PackClean` (`:packdel ++all`) — remove inactive `vim.pack` plugins
- `:PackUpdate[!] [plugins...]` (`:packupdate[!] [plugins...]`) — update plugins
- `:PackageInfo`, `:PackageInfoRefresh[!]`, `:PackageInfoToggle`, `:PackageInfoStatus` — dependency information

Package-info requires Node >=22.18 and npm to bootstrap its isolated helper under `stdpath("data")/package-info`.
It uses the project's npm, Yarn 1–4, or pnpm >=7 without installing a manager or modifying project dependencies.
Registry checks share a persistent Node helper with native manager configuration, parallel HTTP requests,
and a private metadata cache; custom Yarn network hooks use the manager CLI for compatibility.

## Code Style

- Indent with 2 spaces, no tabs.
- Line width: 120 columns.
- Prefer double quotes (`AutoPreferDouble`).
- Use snake_case for modules under `lua/configs/` and `lua/utils/`.
- Name LSP configs after the server.
- Use `require("utils.map_opts")` for every keymap with a description.
- Add LuaCATS annotations where helpful.

## LSP, Formatting, and Linting

### LSP Servers

`mason-lspconfig` installs:
`vtsls`, `tsc` (native TypeScript binary), `oxlint`, `eslint`, `gopls`, `html`, `cssls`, `jsonls`, `yamlls`, `lua_ls`, `svelte`, `prismals`, `tailwindcss`, `cssmodules_ls`, `css_variables`.

`lua/utils/ts_lsp.lua` selects `vtsls` or the native server (`tsgo` config) per project.
The host enables both TS configs and Oxlint. Mason enables the remaining installed servers.
The native server is the default for TypeScript 6+ and when the project's TypeScript version is unknown.
An installed or declared TypeScript version below 6 selects `vtsls`. A local TypeScript 7+ (including npm
aliases) or `tsgo` binary takes precedence over Mason's native `tsc`. A missing native executable prompts
once per project with its Mason installation command.
Packages using the same native compiler and the same inherited `tsconfig.json` or `jsconfig.json` share a `tsgo` client
within their nearest Git or lockfile boundary.
`:TsLspSwitch` overrides one project for the session; `:TsLspAuto` restores automatic selection and
`:TsLspInfo` shows the current choice.

Tailwind LSP starts when an ancestor `package.json` declares `tailwindcss` in
`dependencies` or `devDependencies`; the search stops at the Git root and supports workspace-level dependencies.
The server detects v3 configs and v4 CSS entrypoints itself.

CSS-in-JS template completion uses the local `css-in-js.nvim` Blink source (`css_in_js`) with `cssls`,
independently of the TS server. Its Tree-sitter integration finds the active template; the pure core masks
`${...}` and maps completion edits back to the host document. Hidden buffers remain in memory.
`K` routes CSS hover requests through the same source; outside CSS it uses regular LSP hover.

### Formatting

`conform.nvim` in `lua/configs/conform.lua`:

- Lua: `stylua`
- Go: `goimports` then `gofumpt`. Module and workspace files prefer `gopls`.
- Python: `ruff_format` / `black`
- JS/TS/JSX/TSX use Oxlint LSP, `bun lint` fixes, or ESLint LSP, followed by `oxfmt`, `bun fmt`, or `prettierd`.
- Svelte uses project-local Oxfmt with a reachable Svelte 5+ compiler, Bun, or the Svelte LSP formatter.
  Oxfmt handles its own Svelte opt-in, overrides and ignores. The Svelte server resolves the project's Prettier
  settings and supplies a compatible Svelte parser. Oxlint or configured ESLint can fix the buffer first.
- CSS/SCSS/HTML/YAML/Markdown/JSON/JSONC use `oxfmt`, `bun fmt`, or `prettierd`. JSON can also use `jq`.
- TOML in Bun projects uses `oxfmt` or `bun fmt`.
- Shell: `shfmt`
- Fallback: `trim_whitespace`

`prettierd` runs only when a Prettier config is found. Auto-format on save is
enabled globally unless disabled with `:FormatDisable` / `:FormatDisable!`;
re-enable globally with `:FormatEnable` or for one buffer with `:FormatEnable!`.

### Linting

The host selects the JS linter per buffer. Other filetypes use `nvim-lint`.

- JS/TS/JSX/TSX use Oxlint LSP, `bun lint`, or ESLint LSP. Svelte uses Oxlint or ESLint LSP.
- Go: `golangci-lint`
- Python: `ruff`
- Markdown: `markdownlint`
- Shell: ShellCheck for sh/bash and `zsh -fn` syntax checks for zsh

Project discovery stops at the closest Git root or package-manager lockfile. Each Oxc tool uses its nearest
standalone or Vite+ config, with standalone configs taking precedence in the same directory. A workspace
manifest can supply the Vite+ dependency. Oxlint receives the buffer's real URI and applies safe LSP edits
before formatting. Background Oxlint diagnostic requests are batched for up to 10 ms. Formatting starts a fresh
analysis immediately and shares it with matching UI requests. An ESLint config file or `package.json#eslintConfig`
enables the ESLint server in ordinary projects and when native Bun lint is unavailable. It uses the project's flat
or legacy configuration.

Go and ShellCheck read saved files on open and write. Stdin linters check edited buffers once per version.
Saving a supported project config refreshes affected open buffers. Files in `node_modules/` are skipped.

## Critical Keymaps

- `<leader>ff` — files, `<leader>fg` — grep, `<leader>fb` — buffers, `<leader>fr` — resume, `<leader>fk` — keymaps (`fzf-lua`)
- `<leader>e` / `<C-n>` — open / toggle `nvim-tree`
- `<leader>lf` — format buffer, `<leader>lF` — formatting status, `<leader>la` — code action
- `<leader>lT` / `<leader>lA` / `<leader>lI` — override / restore / inspect project TS LSP
- `gd`, `gD`, `grr`, `gri`, `grt` — LSP navigation
- `]d` / `[d` — next / previous diagnostic
- `<leader>id` / `<leader>ic` / `<leader>ia` / `<leader>ir` — inline diagnostics toggles
- `<leader>qd` / `<leader>qx` / `<leader>qs` / `<leader>ql` / `<leader>qq` / `<leader>qL` — `trouble.nvim`
- `<Tab>` / `<S-Tab>` — next / previous buffer in the current tab
- `<leader>x` — close current buffer, `<leader>cx` — close all except current in the tab
- `<C-^>` — alternate buffer within the current tab (`tab_buffers.alternate()`)
- `<leader>bh` / `<leader>bl` — move current buffer left / right within the tab
- `<C-f>` — floating terminal
- `<leader>ut` — undo tree
- `<leader>ui` — toggle inlay hints (globally)
- `<leader>uc` — toggle markup and JSON quote conceal globally in regular windows
- DAP: `<leader>dc`, `<leader>db`/`dB`, `<leader>do`/`di`/`dO`, `<leader>dv`, `<leader>dw`

For the full mapping list see `lua/mappings.lua` and `lua/configs/*.lua`.

## Security Considerations

- `vim.o.modeline = false` in `lua/options.lua`.
- External providers for Node, Python, Perl, and Ruby are disabled (`g.loaded_*_provider = 0`).
- Plugins are pinned in `nvim-pack-lock.json`.
- Files in `node_modules/` are skipped by the linter.
- Big files (>1.5 MB or average line length >1000) disable LSP, treesitter, and completion.

## Notes for AI Agents

- Keep local plugins self-contained under `pack/local/opt/<plugin-name>/`, with their own Lua namespace,
  helper sources, tests and README. Load them with `vim.cmd.packadd()` in the appropriate group.
  Keep personal setup in `lua/configs/`; local plugins must not require modules from the host config.

- Add new plugins to the appropriate group in `lua/plugins/groups/`:
  - `shared.lua` — shared libraries, colorscheme, `lazydev.nvim`
  - `core.lua` — treesitter, mason, LSP, completion, formatting, linting
  - `workflow.lua` — navigation, editing, git, terminal, diagnostics, AI, tab-scope buffers, DAP
  - `ui.lua` — statusline, tabline, dashboard, notifications, visuals
  - `extras.lua` — optional utilities
- Create a matching `lua/configs/<plugin>.lua` and require it in the same group file.
- For a new LSP server add `lsp/<server>.lua` and add the server to
  `ensure_installed` in `lua/configs/mason.lua` if Mason manages it.
- Keep JS/TS lint and formatter selection in `lua/utils/js_tools.lua` so both integrations use the same rules.
- Always use `require("utils.map_opts")` for new keymaps and include a description.
- Reuse helpers in `lua/utils/` instead of duplicating logic.
- Host highlight definitions use `utils.theme_highlights.register(name, function(colors) return groups end)`.
  Dashboard passes semantic role definitions through its own `highlights` callback, reading `utils.colors`;
  it owns highlight updates and panel reconciliation without host theme registry hooks.
  Registration applies immediately; TokyoNight merges the definitions before native `ColorScheme` consumers run.
  Use `utils.theme_highlights.on_refresh(name, callback, priority)` for derived UI refreshes after native handlers;
  lower priorities run first. Definitions must not perform plugin setup, UI changes or redraws.
  `utils.colors` reads the palette snapshot published by TokyoNight; do not rebuild palettes in consumers.
  Self-contained local plugins should handle `ColorScheme` with their own autocommand.
- After updating `snacks.nvim` or `fzf-lua`, run `tests/image.lua`: `lua/configs/snacks_image.lua` patches private
  methods, and its header names the upstream PRs that replace it.
- Blink 1.10.2 is pinned while `patches/blink.cmp-1.10.2/late-autoimports.patch` is needed.
  `lua/configs/blink_cmp_patch.lua` loads the patched Lua modules from the Neovim cache. When updating Blink,
  run `tests/blink_accept.lua` and `tests/blink_css.lua` against the new revision.
- After updating `nvim-scrollbar`, run `tests/scrollbar.lua` and the theme integration tests. Its host config
  temporarily clears the v2 screen-line cache after fold commands and fold-column clicks; remove this when upstream
  handles fold changes.
- Run `stylua .` before committing Lua changes.
- Test changes inside Neovim. For package-info, also run the Node built-in tests described in its plugin README.
- For CSS-in-JS, stable-folds and cheatsheet, run the headless tests described in each local plugin README.
  CSS-in-JS owns the supplemental injection queries; the host config owns the styled parser pin.
  Stable-folds owns the fold expression and refresh handlers; personal fold options stay in its host config.
- For tab-buffers, run the core, Neovim adapter, UI and Diffview integration tests described in its README.
  Diffview tabs are excluded reviews; `gf` opens the local file in an ordinary tab and `<C-w>gf` creates one.
  Use its public API for tab-local navigation, sorting and closure; native buffer commands still use the global list.
  The optional `tab_buffers.tabline` uses the same public API; left click opens, middle click safely closes,
  and tab labels show numbers with a Diffview indicator. Run `tests/tabline.lua` as well as the integration suites.
  Tear down the tabline before the adapter. Membership is session-local.
- For dashboard, run its pure core/controller, native adapter, Neovim, embedded startup and LuaLS suites,
  plus host dashboard/theme regressions. Preserve `:Dashboard` and filetype `dashboard` for integrations.
  Keep calendar rules, actions and statistics in the host; new generic blocks belong in the local plugin.
  Layout uses screen cells and highlight spans use byte offsets. Theme events must not rebuild content.
