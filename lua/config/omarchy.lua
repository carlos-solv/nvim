-- Bridge between the Omarchy system theme and this config's colorscheme.
--
-- Omarchy stages the active theme in ~/.local/state/omarchy/current/theme and
-- writes its slug to .../theme.name. Every theme ships a colors.toml (the 16
-- ANSI colors plus background/foreground/accent) and a neovim.lua naming the
-- colorscheme it was built around. This module reads both, picks a colorscheme
-- that is actually installed here, and re-applies on `omarchy theme set`
-- without a restart.
--
-- It is deliberately non-destructive: with no Omarchy present, or when the
-- system theme names a colorscheme this config does not have, the colorscheme
-- already in use is left exactly as it is.

local M = {}

local STATE_DIR = vim.env.HOME .. "/.local/state/omarchy/current"
local THEME_DIR = STATE_DIR .. "/theme"
local THEME_NAME_FILE = STATE_DIR .. "/theme.name"

local config = {
  -- slug -> colorscheme, wins over everything Omarchy declares
  map = {},
  -- colorscheme to use when nothing resolves; nil keeps the current one
  fallback = nil,
  -- plugins config.pack configures itself, whose theme opts must not be
  -- replayed over that configuration
  skip_setup = { catppuccin = true },
  -- merged over the opts a theme declares, so the palette-generated themes
  -- keep the transparency config.pack asks catppuccin for
  setup_opts = { transparent = true },
  -- mirror the theme palette into :terminal buffers
  terminal_colors = true,
  -- rebuild bufferline's highlights when the colorscheme changes
  bufferline = true,
  -- reapply when the system theme changes
  watch = true,
  -- announce live theme changes
  notify = true,
}

M.state = { slug = nil, colorscheme = nil, colors = {} }

local function read_file(path)
  local fd = io.open(path, "r")
  if not fd then
    return nil
  end
  local contents = fd:read("*a")
  fd:close()
  return contents
end

-- colors.toml is a flat list of `key = "#rrggbb"`; no need for a TOML parser.
local function parse_colors(contents)
  local colors = {}
  for key, value in contents:gmatch('([%w_]+)%s*=%s*"([^"]+)"') do
    colors[key] = value
  end
  return colors
end

local function is_dark(hex)
  local r, g, b = hex:match("^#(%x%x)(%x%x)(%x%x)$")
  if not r then
    return true
  end
  -- Relative luminance, rounded off; good enough to pick light vs dark.
  local luminance = (0.299 * tonumber(r, 16) + 0.587 * tonumber(g, 16) + 0.114 * tonumber(b, 16)) / 255
  return luminance < 0.5
end

local function plugin_module(src)
  if type(src) ~= "string" then
    return nil
  end
  local name = src:match("([^/]+)$") or src
  return (name:gsub("%.nvim$", ""):gsub("%-nvim$", ""))
end

-- The theme's neovim.lua is a LazyVim plugin spec. Only the returned table is
-- read; the opts functions some themes carry are never called.
--
-- Two things come out of it. The colorscheme name, and the colorscheme
-- plugin's own opts when it ships any: themes with no Neovim colorscheme of
-- their own are generated from Omarchy's universal template, which pins
-- aether.nvim and passes the entire palette through opts.colors. Without
-- forwarding that, aether loads its stock colors instead of the theme's.
local function declared()
  local chunk = loadfile(THEME_DIR .. "/neovim.lua")
  if not chunk then
    return nil
  end

  local ok, spec = pcall(chunk)
  if not ok or type(spec) ~= "table" then
    return nil
  end

  local colorscheme, setup
  for _, entry in ipairs(spec) do
    if type(entry) == "table" and type(entry.opts) == "table" then
      if type(entry.opts.colorscheme) == "string" then
        colorscheme = entry.opts.colorscheme
      else
        setup = { module = entry.name or plugin_module(entry[1]), opts = entry.opts }
      end
    end
  end

  return colorscheme, setup
end

local function installed_colorschemes()
  local installed = {}
  for _, name in ipairs(vim.fn.getcompletion("", "color")) do
    installed[name] = true
  end
  return installed
end

-- "tokyonight-night" ships under that exact name, but "catppuccin-nvim" is the
-- plugin's repo name rather than a colorscheme, and slugs like "tokyo-night"
-- lose their dash upstream. Try the obvious spellings before giving up.
local function variants(name)
  local seen, out = {}, {}
  local function add(value)
    if value and value ~= "" and not seen[value] then
      seen[value] = true
      out[#out + 1] = value
    end
  end

  add(name)
  add((name:gsub("%-nvim$", "")))
  add((name:gsub("%.nvim$", "")))
  add((name:gsub("%-", "")))
  return out
end

local function resolve(slug, declared_name)
  local installed = installed_colorschemes()

  local candidates = {}
  local function consider(name)
    if type(name) ~= "string" then
      return
    end
    for _, variant in ipairs(variants(name)) do
      candidates[#candidates + 1] = variant
    end
  end

  consider(config.map[slug])
  consider(declared_name)
  consider(slug)

  for _, name in ipairs(candidates) do
    if installed[name] then
      return name
    end
  end

  if config.fallback and installed[config.fallback] then
    return config.fallback
  end
end

local function apply_terminal_colors(colors)
  for index = 0, 15 do
    local color = colors["color" .. index]
    if color then
      vim.g["terminal_color_" .. index] = color
    end
  end
end

-- Mirrors the guard in config.pack: catppuccin needs its purpose-built
-- bufferline palette, every other colorscheme derives one on its own.
local function bufferline_highlights()
  if not (vim.g.colors_name or ""):find("catppuccin") then
    return nil
  end

  local ok, integration = pcall(require, "catppuccin.special.bufferline")
  return ok and integration.get_theme() or nil
end

-- bufferline caches the highlights it was handed at setup and replays them on
-- every ColorScheme, so a live theme switch otherwise keeps the old palette.
-- Re-seed its user config, preserving whatever else config.pack passed in.
local function sync_bufferline()
  local ok, bufferline_config = pcall(require, "bufferline.config")
  if not ok then
    return
  end

  local current = bufferline_config.get()
  if not current then
    return
  end

  -- bufferline's `themable` default writes its groups with nvim_set_hl's
  -- default flag, which refuses to touch a group that already exists. Without
  -- clearing them first, only colorschemes that run `hi clear` themselves
  -- (gruvbox does, tokyonight and rose-pine do not) would pick up new colors.
  for _, name in ipairs(vim.fn.getcompletion("BufferLine", "highlight")) do
    pcall(vim.cmd, "highlight clear " .. name)
  end

  local user = vim.deepcopy(current.user or {})
  user.highlights = bufferline_highlights()
  pcall(function()
    require("bufferline").setup(user)
  end)
end

-- Reads the staged theme and applies it. Returns the colorscheme it settled
-- on, or nil when Omarchy is absent or nothing usable was found.
function M.apply()
  local slug = read_file(THEME_NAME_FILE)
  if not slug then
    return nil
  end
  slug = vim.trim(slug)

  local raw = read_file(THEME_DIR .. "/colors.toml")
  local colors = raw and parse_colors(raw) or {}

  M.state.slug = slug
  M.state.colors = colors

  if colors.background then
    vim.o.background = is_dark(colors.background) and "dark" or "light"
  end

  local declared_name, setup = declared()
  local colorscheme = resolve(slug, declared_name)

  -- Only hand the theme's opts to the plugin they were written for.
  if colorscheme and setup and setup.module and not config.skip_setup[setup.module] then
    if declared_name and vim.tbl_contains(variants(declared_name), colorscheme) then
      local plugin_opts = vim.tbl_deep_extend("force", setup.opts, config.setup_opts or {})
      pcall(function()
        require(setup.module).setup(plugin_opts)
      end)
    end
  end

  if colorscheme then
    local ok = pcall(vim.cmd.colorscheme, colorscheme)
    M.state.colorscheme = ok and colorscheme or nil
  else
    M.state.colorscheme = nil
  end

  -- After the colorscheme, which sets terminal colors of its own.
  if config.terminal_colors then
    apply_terminal_colors(colors)
  end

  return M.state.colorscheme
end

-- theme.name is rewritten in place while the theme directory next to it is
-- swapped wholesale, so watch the parent directory rather than either path.
local function watch()
  local handle = vim.uv.new_fs_event()
  if not handle then
    return
  end

  local pending
  handle:start(STATE_DIR, {}, function(err, filename)
    if err or (filename and filename ~= "theme.name") then
      return
    end

    if pending then
      pending:stop()
      pending:close()
    end

    -- Coalesce the burst of events a theme switch produces.
    pending = vim.defer_fn(function()
      pending = nil
      local previous = M.state.slug
      local colorscheme = M.apply()
      if config.notify and M.state.slug and M.state.slug ~= previous then
        if colorscheme then
          vim.notify("Omarchy theme: " .. M.state.slug .. " -> " .. colorscheme)
        else
          vim.notify(
            "Omarchy theme: " .. M.state.slug .. " has no colorscheme installed here",
            vim.log.levels.WARN
          )
        end
      end
    end, 120)
  end)
end

function M.setup(opts)
  config = vim.tbl_extend("force", config, opts or {})

  if vim.fn.isdirectory(STATE_DIR) == 0 then
    return
  end

  -- Registered before the first apply, and after bufferline's own ColorScheme
  -- handler, so it gets the last word on the highlights.
  if config.bufferline then
    vim.api.nvim_create_autocmd("ColorScheme", {
      group = vim.api.nvim_create_augroup("my.omarchy.bufferline", { clear = true }),
      callback = vim.schedule_wrap(sync_bufferline),
      desc = "Omarchy: rebuild bufferline highlights for the new colorscheme",
    })
  end

  M.apply()

  if config.watch then
    watch()
  end

  vim.api.nvim_create_user_command("OmarchyTheme", function()
    local colorscheme = M.apply()
    vim.notify(
      ("Omarchy theme: %s -> %s"):format(M.state.slug or "none", colorscheme or "(no colorscheme installed)")
    )
  end, { desc = "Omarchy: resync colorscheme with the system theme" })
end

return M
