-- Bridges Omarchy's system theme switcher into a vim.pack config (no lazy.nvim).
--
-- `omarchy theme set <name>` regenerates ~/.local/state/omarchy/current/theme/neovim.lua,
-- a LazyVim-shaped plugin spec: one or more colorscheme-plugin entries followed by a
-- { "LazyVim/LazyVim", opts = { colorscheme = ..., background = ... } } entry. Since
-- there's no lazy.nvim here to consume that spec, this parses it generically, installs
-- whatever colorscheme plugin it names via vim.pack, and applies it.

local M = {}

local STATE_DIR = vim.fn.expand("~/.local/state/omarchy/current")
local THEME_FILE = STATE_DIR .. "/theme/neovim.lua"
local TRANSPARENCY_FILE = vim.fn.stdpath("config") .. "/plugin/after/transparency.lua"

local function module_name_for(repo, explicit_name)
  if explicit_name then
    return explicit_name
  end
  local tail = repo:match("([^/]+)$") or repo
  return (tail:gsub("%.nvim$", ""):gsub("%.lua$", ""):gsub("%-nvim$", ""):gsub("%-neovim$", ""))
end

local function reapply_transparency()
  if vim.fn.filereadable(TRANSPARENCY_FILE) == 1 then
    pcall(vim.cmd.source, TRANSPARENCY_FILE)
  end
end

function M.apply()
  if vim.fn.filereadable(THEME_FILE) ~= 1 then
    return false
  end

  local chunk, load_err = loadfile(THEME_FILE)
  if not chunk then
    vim.notify("omarchy_theme: failed to load " .. THEME_FILE .. ": " .. tostring(load_err), vim.log.levels.WARN)
    return false
  end

  local ok, spec = pcall(chunk)
  if not ok or type(spec) ~= "table" then
    vim.notify("omarchy_theme: failed to evaluate theme spec: " .. tostring(spec), vim.log.levels.WARN)
    return false
  end

  local colorscheme, background
  local plugins = {}

  for _, entry in ipairs(spec) do
    local repo = entry[1]
    if repo == "LazyVim/LazyVim" then
      colorscheme = entry.opts and entry.opts.colorscheme
      background = entry.opts and entry.opts.background
    elseif repo then
      table.insert(plugins, {
        src = "https://github.com/" .. repo,
        name = module_name_for(repo, entry.name),
        version = entry.branch or entry.version,
      })
    end
  end

  if not colorscheme then
    return false
  end

  if #plugins > 0 then
    local pack_ok, pack_err = pcall(vim.pack.add, plugins, { load = true, confirm = false })
    if not pack_ok then
      vim.notify("omarchy_theme: vim.pack.add failed: " .. tostring(pack_err), vim.log.levels.WARN)
    end
  end

  if background == "light" or background == "dark" then
    pcall(function()
      vim.o.background = background
    end)
  elseif background and plugins[1] then
    -- LazyVim convention for a few themes (e.g. everforest): `background` on
    -- the LazyVim spec is really a contrast setting forwarded to the plugin's
    -- own setup(), not vim's light/dark option. Must run before :colorscheme.
    pcall(function()
      require(plugins[1].name).setup({ background = background })
    end)
  end

  -- Some Omarchy theme specs (e.g. catppuccin's "catppuccin-nvim") name a
  -- colorscheme that doesn't exist verbatim; fall back to a plausible variant.
  local candidates = { colorscheme, (colorscheme:gsub("%-nvim$", "")) }
  if plugins[1] then
    table.insert(candidates, plugins[1].name)
  end

  local applied = false
  for _, name in ipairs(candidates) do
    if not applied and pcall(vim.cmd.colorscheme, name) then
      applied = true
    end
  end

  if not applied then
    vim.notify("omarchy_theme: could not apply colorscheme '" .. colorscheme .. "'", vim.log.levels.WARN)
    return false
  end

  vim.cmd("redraw!")
  reapply_transparency()
  return true
end

local watcher, debounce_timer

function M.watch()
  if watcher or vim.fn.isdirectory(STATE_DIR) ~= 1 then
    return
  end

  watcher = vim.uv.new_fs_event()
  debounce_timer = vim.uv.new_timer()

  watcher:start(STATE_DIR, {}, function()
    debounce_timer:stop()
    debounce_timer:start(150, 0, function()
      vim.schedule(M.apply)
    end)
  end)
end

return M
