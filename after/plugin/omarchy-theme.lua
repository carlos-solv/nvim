-- Runs after lua/config/pack.lua has set its colorscheme, so the system theme
-- gets the last word. Move this call into lua/config/init.lua if you would
-- rather wire it explicitly with the rest of the config.
require("config.omarchy").setup()
