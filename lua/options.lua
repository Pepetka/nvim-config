local opt = vim.opt
local o = vim.o
local g = vim.g

o.nu = true -- Show absolute line number for the current line
o.relativenumber = true -- Show relative line numbers for easy motion
o.numberwidth = 3 -- Minimum width of the number column
o.cursorlineopt = "number" -- Highlight only the line number, not the whole line
o.scrolloff = 8 -- Keep at least 8 lines visible above/below cursor
-- vim.o.scrolloffpad = 8 -- Center the cursor at EOF when scrolloff > 0 (0 disables, any positive value enables)
o.sidescrolloff = 8 -- Keep at least 8 columns visible left/right of cursor
o.colorcolumn = "120" -- Visual guide at column 120
o.signcolumn = "yes" -- Always show the sign column (for git/diagnostics)
-- Keep the native columns, but draw fold indicators only on actual buffer rows.
o.statuscolumn = "%{%v:virtnum == 0 ? '%C' : repeat(' ', str2nr(&foldcolumn))%}%s%l%{&nu || &rnu ? ' ' : ''}"
-- vim.o.guicursor = "" -- Use terminal default cursor style in all modes
o.startofline = false -- Preserve horizontal cursor position on C-d/C-u

o.tabstop = 2 -- Number of spaces a <Tab> counts for
o.softtabstop = 2 -- Number of spaces inserted when hitting Tab in insert mode
o.shiftwidth = 2 -- Number of spaces used for auto-indentation
o.expandtab = true -- Convert tabs to spaces
o.smartindent = true -- Smart auto-indenting when starting a new line
o.shiftround = true -- Round indent to nearest multiple of shiftwidth

o.backspace = "indent,eol,start" -- Natural backspace behavior in insert mode
o.selection = "inclusive" -- Include the character under cursor in visual selection (Vim default)
o.showmatch = false -- Disable native bracket jump; mini.pairs handles pairs
o.matchtime = 0 -- No bracket highlight delay
o.jumpoptions = "view" -- Preserve scroll position when jumping between locations
opt.whichwrap:append("<>[]hl") -- Allow h/l and arrows to cross line boundaries

o.wrap = true -- Wrap lines that exceed window width
o.showbreak = "↪ " -- Character to show at the start of wrapped lines
o.linebreak = true -- Wrap lines at word boundaries, not mid-word
o.smoothscroll = true -- Smooth scrolling for wrapped lines (Neovim 0.10+)
o.synmaxcol = 500 -- Stop syntax highlighting after column 500 (performance)
opt.formatoptions:append("mM") -- Correctly break multi-byte characters (e.g. CJK)

o.splitbelow = true -- Open horizontal splits below the current window
o.splitright = true -- Open vertical splits to the right
o.laststatus = 0 -- Lualine enables the global statusline when its content is ready
o.cmdheight = 0 -- Set before termguicolors to avoid a black TUI startup band
o.splitkeep = "screen" -- Keep screen position stable when opening/closing splits
o.winminwidth = 5 -- Minimum window width to prevent accidental collapse

o.ignorecase = true -- Ignore case in search patterns
o.smartcase = true -- Override ignorecase if pattern contains uppercase
o.inccommand = "split" -- Show preview of substitutions in a split window

o.termguicolors = true -- Enable 24-bit RGB color support
o.showmode = false -- Don't show mode indicator (-- INSERT --), statusline handles it

o.title = true -- Set terminal window title to the current file name
o.winblend = 0 -- No transparency for floating windows
o.pumheight = 10 -- Maximum number of items to show in the popup menu
o.winborder = "rounded" -- Border style for floating windows
o.pumborder = "rounded" -- Border for the completion popup menu

o.list = true -- Show invisible characters defined in listchars
vim.api.nvim_set_option_value("listchars", {
  tab = "▸ ", -- Visual indicator for tabs
  trail = "·", -- Trailing spaces
  extends = "❯", -- Character shown when line overflows to the right
  precedes = "❮", -- Character shown when line overflows to the left
  nbsp = "␣", -- Non-breaking space
})
vim.api.nvim_set_option_value("fillchars", {
  fold = " ", -- Fill character for folded lines
  foldsep = " ", -- Separator between folds
  foldopen = "", -- Indicator for open folds
  foldclose = "", -- Indicator for closed folds
  vert = "│", -- Vertical split separator
  eob = " ", -- Remove ~ at end of buffer
  diff = "╱", -- Deleted lines in diff mode
})

o.hidden = true -- Allow switching buffers without saving (no E37 error)

o.swapfile = false -- Disable swap file creation
o.backup = false -- Disable backup file creation
o.writebackup = false -- Don't create temp backup before writing
o.undofile = true -- Enable persistent undo across sessions
o.undodir = vim.fn.stdpath("data") .. "/undodir" -- Directory to store undo files
o.undolevels = 10000 -- Maximum number of undo levels

o.completeopt = "menuone,noselect" -- Completion menu behavior (managed by blink.cmp)
opt.shortmess:append("csIS") -- Suppress completion and search count messages; lualine shows the count
o.autocomplete = false -- Disable native autocomplete; blink.cmp handles completion
o.wildmenu = true -- Enhanced tab-completion menu in command line
o.wildmode = "list:longest" -- Command-line completion: list matches & complete longest common
o.wildignorecase = true -- Ignore case in command-line filename completion
o.history = 500 -- Number of commands to keep in history

opt.clipboard:append("unnamedplus") -- Use system clipboard for all yank/delete/put
opt.isfname:append("@-@") -- Allow @ in file names (e.g. for SCP paths)

o.updatetime = 250 -- Milliseconds to wait before triggering CursorHold (for LSP, git signs)
o.timeoutlen = 500 -- Milliseconds to wait for a mapped sequence to complete
o.ttimeoutlen = 0 -- Instant keycode response (no Escape delay)
o.redrawtime = 10000 -- Prevent hangs during regex search in large files
o.maxmempattern = 20000 -- More memory for pattern matching
o.mouse = "a" -- Enable mouse in all modes
o.virtualedit = "block" -- Allow cursor to move past end of line in visual block mode

o.autoread = true -- Automatically re-read file if changed outside Neovim
o.autowrite = true -- Automatically save before :next, :make, etc.
o.confirm = true -- Ask for confirmation when quitting with unsaved changes

o.grepprg = "rg --vimgrep --no-heading --smart-case" -- Use ripgrep for :grep
o.grepformat = "%f:%l:%c:%m" -- Parse ripgrep output into quickfix format

o.conceallevel = 2 -- Hide markdown markup, links, etc. in supported filetypes

o.modeline = false -- Ignore vim: directives in files (security hardening)

o.spell = false -- Enable spell checking
o.spelllang = "en_us,ru_ru" -- Spellcheck languages

g.loaded_node_provider = 0
g.loaded_python3_provider = 0
g.loaded_perl_provider = 0
g.loaded_ruby_provider = 0
