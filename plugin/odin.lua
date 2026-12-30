-- Odin + raylib.
--
-- External tools: odin and gdb from pacman; ols and odinfmt from Mason
-- (`:MasonInstall ols` ships both). Odin bundles raylib as `vendor:raylib`; if it
-- fails to link (Arch raylib version mismatch), see scripts/odin-raylib.sh.

require("nvim-treesitter").install({ "odin" })

require("conform").formatters_by_ft.odin = { "odinfmt" }

local ROOT_MARKERS = { "ols.json", "odinfmt.json", ".git" }

local function project_root(bufnr)
  return vim.fs.root(bufnr, ROOT_MARKERS)
    or vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr))
end

vim.lsp.config("ols", {
  cmd = { "ols" },
  filetypes = { "odin" },
  root_dir = function(bufnr, on_dir)
    on_dir(project_root(bufnr))
  end,
})
vim.lsp.enable("ols")

-- `odin` builds a directory (one package), not a file. The program's package is
-- taken to be <root>/src, else <root>, else the current file's directory.
local function project(bufnr)
  local root = project_root(bufnr)
  local package_dir = vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr))
  for _, dir in ipairs({ root .. "/src", root }) do
    if #vim.fn.glob(dir .. "/*.odin", true, true) > 0 then
      package_dir = dir
      break
    end
  end
  return {
    root = root, -- also the working directory, so asset paths resolve from it
    package_dir = package_dir,
    binary = root .. "/build/" .. vim.fs.basename(root),
  }
end

-- Runs `odin <args>` asynchronously and puts compiler messages in quickfix.
local function compile(p, args, on_success)
  vim.cmd("silent! wall")
  vim.fn.mkdir(p.root .. "/build", "p")
  vim.system(
    vim.list_extend({ "odin" }, args),
    { cwd = p.root, text = true },
    vim.schedule_wrap(function(result)
      local output = (result.stdout or "") .. (result.stderr or "")
      vim.fn.setqflist({}, " ", {
        title = "odin " .. table.concat(args, " "),
        lines = vim.split(output, "\n", { trimempty = true }),
        efm = "%f(%l:%c) %m,%m",
      })
      if result.code ~= 0 or output:match("%S") then
        vim.cmd("botright copen | wincmd p")
      else
        vim.cmd("cclose")
      end
      if result.code == 0 then
        vim.notify("odin " .. args[1] .. ": ok")
        if on_success then
          on_success()
        end
      end
    end)
  )
end

local function build(p, on_success)
  compile(p, { "build", p.package_dir, "-debug", "-out:" .. p.binary }, on_success)
end

local function run(p)
  build(p, function()
    vim.cmd("botright 12new")
    vim.fn.jobstart({ p.binary }, { term = true, cwd = p.root })
  end)
end

local function debug(p)
  build(p, function()
    vim.cmd("packadd termdebug")
    vim.cmd.lcd(vim.fn.fnameescape(p.root))
    vim.cmd.Termdebug(vim.fn.fnameescape(p.binary))
  end)
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("my.odin", { clear = true }),
  pattern = "odin",
  callback = function(ev)
    local bufnr = ev.buf

    -- Odin's convention (and odinfmt's default) is tabs.
    vim.bo[bufnr].expandtab = false
    vim.bo[bufnr].tabstop = 4
    vim.bo[bufnr].softtabstop = 4
    vim.bo[bufnr].shiftwidth = 4

    -- Highlighting only; indentation stays with Neovim's indent/odin.vim.
    -- Fails harmlessly while the parser is still being installed.
    pcall(vim.treesitter.start, bufnr, "odin")

    local function map(lhs, fn, desc)
      vim.keymap.set("n", lhs, function()
        fn(project(bufnr))
      end, { buffer = bufnr, desc = "Odin: " .. desc })
    end

    map("<leader>mr", run, "Build and run")
    map("<leader>mb", build, "Build (debug)")
    map("<leader>md", debug, "Build and debug (gdb)")
    map("<leader>mc", function(p)
      compile(p, { "check", p.package_dir, "-vet" })
    end, "Check")
    map("<leader>mt", function(p)
      compile(p, { "test", p.package_dir, "-out:" .. p.binary .. "_test" })
    end, "Test")
  end,
})

-- Better Comments style highlighting for notes. Matching is per line.
vim.pack.add({ "https://github.com/nvim-mini/mini.hipatterns" })

local hipatterns = require("mini.hipatterns")
hipatterns.setup()

local function set_note_colors()
  vim.api.nvim_set_hl(0, "NoteHeading",   { fg = "#7dcfff", bold = true })
  vim.api.nvim_set_hl(0, "NoteImportant", { fg = "#ff5d62", bold = true })
  vim.api.nvim_set_hl(0, "NoteQuestion",  { fg = "#5fafff" })
  vim.api.nvim_set_hl(0, "NoteHighlight", { fg = "#98c379" })
  vim.api.nvim_set_hl(0, "NoteTodo",      { fg = "#ff9e3b" })
end
set_note_colors()
-- Theme changes clear custom highlights, so reapply them. VimEnter is needed too:
-- init.lua applies the Omarchy theme inside a non-nested VimEnter autocmd, which
-- does not trigger ColorScheme.
vim.api.nvim_create_autocmd({ "VimEnter", "ColorScheme" }, { callback = set_note_colors })

vim.api.nvim_create_autocmd("FileType", {
  pattern = "odin",
  callback = function(ev)
    hipatterns.enable(ev.buf, {
      highlighters = {
        heading   = { pattern = "^%s*/%*%s*%S.*", group = "NoteHeading" },
        title     = { pattern = "//%s*#.*",       group = "NoteHeading" },
        error     = { pattern = "//%s*ERROR:.*",  group = "NoteImportant" },
        important = { pattern = "//%s*!.*",       group = "NoteImportant" },
        question  = { pattern = "//%s*%?.*",      group = "NoteQuestion" },
        highlight = { pattern = "//%s*%*.*",      group = "NoteHighlight" },
        todo      = { pattern = "//%s*TODO.*",    group = "NoteTodo" },
      },
    })
  end,
})
