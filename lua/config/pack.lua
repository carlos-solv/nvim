local gh = function(repo)
  return "https://github.com/" .. repo
end

vim.pack.add({
  { src = gh("nvim-lua/plenary.nvim"),                       name = "plenary.nvim" },
  { src = gh("nvim-tree/nvim-web-devicons"),                 name = "nvim-web-devicons" },

  { src = gh("andymass/vim-matchup"),                        name = "vim-matchup" },
  { src = gh("nvim-lualine/lualine.nvim"),                   name = "lualine.nvim" },
  --[[ { src = gh("lukas-reineke/indent-blankline.nvim"),         name = "indent-blankline.nvim" }, ]]
  { src = gh("ibhagwan/fzf-lua"),                            name = "fzf-lua" },
  { src = gh("stevearc/conform.nvim"),                       name = "conform.nvim" },
  { src = gh("numToStr/Comment.nvim"),                       name = "Comment.nvim" },
  { src = gh("JoosepAlviste/nvim-ts-context-commentstring"), name = "nvim-ts-context-commentstring" },
  { src = gh("catppuccin/nvim"),                             name = "catppuccin",                   version = "main" },
  { src = gh("akinsho/bufferline.nvim"),                     name = "bufferline.nvim" },
  { src = gh("windwp/nvim-ts-autotag"),                      name = "nvim-ts-autotag" },
  { src = gh("rmagatti/auto-session"),                       name = "auto-session" },
  { src = gh("windwp/nvim-autopairs"),                       name = "nvim-autopairs" },
  { src = gh("mason-org/mason.nvim"),                        name = "mason.nvim" },
  { src = gh("jmbuhr/otter.nvim"),                           name = "otter.nvim" },
  { src = gh("nvim-treesitter/nvim-treesitter"),             name = "nvim-treesitter",              version = "main" },
  { src = gh("folke/snacks.nvim"),                           name = "snacks.nvim" },
  { src = gh("coder/claudecode.nvim"),                       name = "claudecode.nvim" },
  { src = gh("LunarVim/bigfile.nvim"),                       name = "bigfile" },
})

vim.api.nvim_create_autocmd("PackChanged", {
  callback = function(ev)
    local name = ev.data.spec.name
    local kind = ev.data.kind

    if name == "nvim-treesitter" and (kind == "install" or kind == "update") then
      vim.cmd("TSUpdate")
    end
  end,
})

require("bigfile").setup({
  filesize = 2,      -- size of the file in MiB, the plugin round file sizes to the closest MiB
  pattern = { "*" }, -- autocmd pattern or function see <### Overriding the detection of big files>
  features = {       -- features to disable
    --[[ "indent_blankline", ]]
    "illuminate",
    "lsp",
    "treesitter",
    "syntax",
    "matchparen",
    "vimopts",
    "filetype",
  },
}
)


require("catppuccin").setup({
  flavour = "mocha",
  transparent_background = true,
  integrations = {
    fzf = true,
  },
})

vim.cmd.colorscheme("catppuccin")

-- sessions
require("auto-session").setup({
  suppressed_dirs = {
    "~/",
    "~/Projects",
    "~/Downloads",
    "/",
    "~/Documents/zettelkasten",
  },
})

-- treesitter
require("nvim-treesitter").setup({
  install_dir = vim.fn.stdpath("data") .. "/site",
})

require("nvim-treesitter").install({
  "liquid",
  "html",
  "javascript",
  "css",
  "json",
  "lua",
  "markdown",
  "markdown_inline",
  "python",
  "query",
  "svelte",
  "tsx",
  "typescript",
  "vim",
  "vimdoc",
  "vue",
  "xml",
  "go",
})

vim.treesitter.language.register("liquid", { "liquid" })

vim.api.nvim_create_autocmd("FileType", {
  pattern = {
    "liquid",
    "html",
    "javascript",
    "javascriptreact",
    "css",
    "lua",
    "markdown",
    "python",
    "query",
    "svelte",
    "typescript",
    "typescriptreact",
    "tsx",
    "vue",
    "xml",
    "go",
    "vim",
    "json",
    "jsonc"
  },
  callback = function()
    vim.treesitter.start()
    vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  end,
})

-- commentstring
vim.g.skip_ts_context_commentstring_module = true
require("ts_context_commentstring").setup({
  enable = true,
  enable_autocmd = false,
})

-- statusline
require("lualine").setup({
  options = {
    theme = "auto",
    globalstatus = true,
  },
  sections = {
    lualine_a = { "mode" },
    lualine_b = { "branch", "diff", "diagnostics" },
    lualine_c = { { "filename", path = 2 } },
    lualine_x = { "encoding", "fileformat", "filetype" },
    lualine_y = { "progress" },
    lualine_z = { "location" },
  },
})

-- bufferline
-- No explicit `highlights` table here: bufferline derives its colors from
-- whichever colorscheme is active and recomputes them on every `ColorScheme`
-- event, so it stays in sync when Omarchy switches the system theme. A
-- static table (e.g. baked from catppuccin) would freeze the tabline to
-- that one theme's palette forever.
require("bufferline").setup({})

-- `:colorscheme` clears every highlight group before loading the new theme,
-- and omarchy_theme.lua strips background colors afterwards for the
-- transparent-terminal look (see plugin/after/transparency.lua). Both of
-- those can leave bufferline's own ColorScheme-triggered recompute with
-- nothing to derive a visible active-buffer highlight from.
--
-- Feeding an accent color through `setup()`'s `highlights` table (tried
-- first) doesn't hold up: that table becomes bufferline's own `config.user`,
-- so its *next* internal ColorScheme recompute replays this exact snapshot
-- forever instead of deriving fresh colors, and per-filetype devicon groups
-- (BufferLineDevIconLuaSelected etc.) are set with `default = true`, which
-- nvim_set_hl refuses to apply once a group already has any definition —
-- so a plain re-`setup()` call can't fix an icon that already drew once.
--
-- So instead: leave bufferline's own setup() untouched (dynamic, no
-- `highlights` override) and, separately, force our accent color directly
-- with plain (non-`default`) nvim_set_hl calls, which always win regardless
-- of whatever bufferline set. Re-run on every ColorScheme (scheduled after
-- the transparency pass) and on every buffer switch, since a filetype's
-- devicon group only exists once bufferline has drawn it at least once.
local function sync_bufferline_highlights()
  local function hl(name)
    local ok, h = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
    return ok and h or {}
  end

  local accent_bg = hl("TabLineSel").bg or hl("Visual").bg or hl("CursorLine").bg or 0x3b4261
  local accent_fg = hl("TabLineSel").fg or hl("Normal").fg or 0xffffff

  vim.api.nvim_set_hl(0, "BufferLineBufferSelected", { fg = accent_fg, bg = accent_bg, bold = true })
  vim.api.nvim_set_hl(0, "BufferLineIndicatorSelected", { fg = accent_bg, bg = accent_bg })
  vim.api.nvim_set_hl(0, "BufferLineSeparatorSelected", { fg = accent_bg, bg = accent_bg })
  vim.api.nvim_set_hl(0, "BufferLineTabSeparatorSelected", { fg = accent_bg, bg = accent_bg })
  vim.api.nvim_set_hl(0, "BufferLineNumbersSelected", { fg = accent_fg, bg = accent_bg, bold = true })

  -- Keep each devicon's own fg (its language color), force only its bg.
  for _, name in ipairs(vim.fn.getcompletion("BufferLineDevIcon", "highlight")) do
    if name:match("Selected$") then
      local icon_hl = hl(name)
      icon_hl.bg = accent_bg
      icon_hl.link = nil
      vim.api.nvim_set_hl(0, name, icon_hl)
    end
  end
end

local bufferline_sync_group = vim.api.nvim_create_augroup("BufferlineThemeSync", { clear = true })

vim.api.nvim_create_autocmd("ColorScheme", {
  group = bufferline_sync_group,
  callback = function()
    vim.schedule(sync_bufferline_highlights)
  end,
})

-- A filetype's devicon group is only created the first time bufferline
-- draws it, so re-stamp on every buffer switch to catch newly-opened ones.
vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
  group = bufferline_sync_group,
  callback = function()
    vim.schedule(sync_bufferline_highlights)
  end,
})

sync_bufferline_highlights()

-- indent guides
-- require("ibl").setup({})

-- fzf
require("fzf-lua").setup({
  file_ignore_patterns = { "%.git/" },
})

-- formatter
require("conform").setup({
  formatters_by_ft = {
    lua = { "stylua", lsp_format = "fallback" },
    python = { "isort", "black", lsp_format = "fallback" },
    rust = { "rustfmt", lsp_format = "fallback" },
    go = { "gofmt", lsp_format = "fallback" },
    javascript = { "prettierd", "prettier", stop_after_first = true },
    javascriptreact = { "prettierd", "prettier", stop_after_first = true },
    css = { "prettierd", "prettier", stop_after_first = true },
    scss = { "prettierd", "prettier", stop_after_first = true },
    typescript = { "prettierd", "prettier", stop_after_first = true },
    typescriptreact = { "prettierd", "prettier", stop_after_first = true },
    liquid = { "prettierd", "prettier", stop_after_first = true },
    graphql = { "prettierd", "prettier", stop_after_first = true },
    json = { "prettierd", "prettier", stop_after_first = true },
    jsonc = { "prettierd", "prettier", stop_after_first = true },
    markdown = { "prettier", lsp_format = "fallback" },
  },
  format_on_save = false,
})

-- comments
do
  local U = require("Comment.utils")
  local ok_int, internal = pcall(require, "ts_context_commentstring.internal")
  local ok_utl, utils = pcall(require, "ts_context_commentstring.utils")

  require("Comment").setup({
    pre_hook = function(ctx)
      if not ok_int then
        return
      end

      local key = (ctx.ctype == U.ctype.linewise) and "__default" or "__multiline"
      local args = { key = key }

      if ok_utl then
        if ctx.ctype == U.ctype.blockwise then
          args.location = utils.get_cursor_location()
        elseif ctx.cmotion == U.cmotion.v or ctx.cmotion == U.cmotion.V then
          args.location = utils.get_visual_start_location()
        end
      end

      if vim.bo.filetype == "liquid" then
        local ts_cs = internal.calculate_commentstring(args)
        if (not ts_cs) or ts_cs:match("^<!%-%-") then
          return "{% comment %} %s {% endcomment %}"
        end
        return ts_cs
      end

      return internal.calculate_commentstring(args)
    end,
  })
end

-- autotag
require("nvim-ts-autotag").setup({
  opts = {
    enable_close = true,
    enable_rename = true,
    enable_close_on_slash = false,
  },
})

-- autopairs
require("nvim-autopairs").setup({})

-- mason
require("mason").setup({})

-- snacks
require("snacks").setup({
  bigfile = { enabled = true },
  gitbrowse = { enabled = true },

  dashboard = { enabled = false },
  picker = { enabled = false },
  explorer = { enabled = false },
  input = { enabled = false },
  notifier = { enabled = false },
  quickfile = { enabled = false },
  scope = { enabled = false },
  scroll = { enabled = false },
  indent = { enabled = false },
  statuscolumn = { enabled = false },
  words = { enabled = false },
  image = { enabled = false },
})

-- claudecode
require("claudecode").setup({
  terminal_cmd = nil,
  auto_start = true,
  focus_after_send = false,
  track_selection = true,
  visual_demotion_delay_ms = 50,

  terminal = {
    provider = "snacks",
    auto_close = true,
    snacks_win_opts = {
      position = "right",
      width = 0.42,
      height = 1.0,
      border = "rounded",
    },
  },

  diff_opts = {
    layout = "vertical",
    open_in_new_tab = false,
    keep_terminal_focus = false,
    hide_terminal_in_new_tab = false,
  },

  cwd_provider = function(ctx)
    local ok, cwd = pcall(require, "claudecode.cwd")
    if ok then
      return cwd.git_root(ctx.file_dir or ctx.cwd) or ctx.file_dir or ctx.cwd
    end
    return ctx.file_dir or ctx.cwd
  end,
})

-- otter for liquid
require("otter").setup({
  buffers = {
    set_filetype = true,
    write_to_disk = false,
  },
  lsp = {
    diagnostic_update_events = { "BufWritePost", "TextChanged", "InsertLeave" },
    root_dir = function(_, bufnr)
      return vim.fs.root(bufnr or 0, {
        "shopify.theme.toml",
        ".shopifyignore",
        "package.json",
        ".git",
      }) or vim.fn.getcwd()
    end,
  },
  debug = false,
  verbose = {
    no_code_found = true,
  },
})

local group = vim.api.nvim_create_augroup("my.otter.liquid", { clear = true })

vim.api.nvim_create_autocmd("FileType", {
  group = group,
  pattern = "liquid",
  callback = function(args)
    local bufnr = args.buf

    if vim.b[bufnr].otter_activated then
      return
    end
    vim.b[bufnr].otter_activated = true

    vim.schedule(function()
      if vim.api.nvim_buf_is_valid(bufnr) then
        vim.api.nvim_buf_call(bufnr, function()
          require("otter").activate(nil, true, true)
        end)
      end
    end)
  end,
})
