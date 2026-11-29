-- :Manuscript figure [name]: a new figure's two sides, from the project's root (the current
-- folder): its R side, figures/1_base/<name>.R, which draws the panel <name>.pdf beside it
-- (tikzDevice), and its LaTeX side, figures/2_final/<name>.tex, a standalone TikZ overlay on the
-- panel, which the manuscript includes and the plugin builds (figures.lua). The folders: the option
-- `figure` ({ base, final }, relative to the current folder), made when missing. Files are never
-- overwritten. The two files come from templates/figure/ (script.R, final.tex); a figure/ folder
-- in your `templates` replaces either.
local M = {}

local FILES = {
  { template = "script.R", folder = "base", ext = ".R" },
  { template = "final.tex", folder = "final", ext = ".tex" },
}

-- `path` relative to the folder `from` (both absolute): "../1_base/map.pdf".
function M.relative(from, path)
  local a = vim.split(vim.fs.normalize(from), "/", { trimempty = true })
  local b = vim.split(vim.fs.normalize(path), "/", { trimempty = true })
  local n = 0
  while n < #a and n < #b and a[n + 1] == b[n + 1] do
    n = n + 1
  end
  local out = {}
  for _ = n + 1, #a do
    out[#out + 1] = ".."
  end
  for i = n + 1, #b do
    out[#out + 1] = b[i]
  end
  return #out > 0 and table.concat(out, "/") or "."
end

-- The manuscript in the current folder, or in one of its folders (only one): its folder, or nil.
local function manuscript_dir(cwd)
  local project = require("manuscript.project")
  local root = project.root(cwd)
  if root then
    return vim.fs.dirname(root)
  end
  local found = {}
  for name, kind in vim.fs.dir(cwd) do
    if kind == "directory" and not name:match("^[._]") then
      local r = project.root(vim.fs.joinpath(cwd, name))
      if r then
        found[#found + 1] = vim.fs.dirname(r)
      end
    end
  end
  return #found == 1 and found[1] or nil
end

-- The template of a file: yours (figure/ in the `templates` folder), else the plugin's.
local function template(options, name)
  if options.templates then
    local own = vim.fs.joinpath(vim.fs.normalize(vim.fn.expand(options.templates)), "figure", name)
    if vim.uv.fs_stat(own) then
      return own
    end
  end
  return require("manuscript").path("templates", "figure", name)
end

-- Where the figure `name` goes, from the folder `cwd`: the manuscript there (its folder, or nil),
-- its options, and its files { base = <name>.R, final = <name>.tex }.
local function place(name, cwd)
  local mdir = manuscript_dir(cwd)
  local options = require("manuscript").options(mdir or cwd)
  local paths = {}
  for _, f in ipairs(FILES) do
    paths[f.folder] = vim.fs.joinpath(vim.fs.normalize(vim.fs.joinpath(cwd, options.figure[f.folder])), name .. f.ext)
  end
  return mdir, options, paths
end

local function valid(name)
  if not name or not name:match("^[%w_-]+$") then
    return nil, ("a figure's name is letters, digits, - and _ (it is a file's name, which LaTeX reads): not %q"):format(name or "")
  end
  return true
end

-- Makes the figure `name` from the folder `cwd` (the current one by default). Returns the files
-- made ({ script, final }), the line that includes it (from `mdir`, the manuscript's folder:
-- by default the one in `cwd` or in one of its folders, else `cwd`) and that folder; or nil and why not.
function M.make(name, cwd, mdir)
  cwd = vim.fs.normalize(cwd or vim.fn.getcwd())
  local ok, bad = valid(name)
  if not ok then
    return nil, bad
  end
  local found, options, paths = place(name, cwd)
  mdir = mdir or found
  local exist = vim.tbl_filter(function(p) return vim.uv.fs_stat(p) ~= nil end, { paths.base, paths.final })
  if #exist > 0 then
    return nil, ("%s already there: nothing written"):format(table.concat(vim.tbl_map(function(p)
      return M.relative(cwd, p)
    end, exist), " and "))
  end
  local panel = vim.fs.joinpath(vim.fs.dirname(paths.base), name .. ".pdf")
  local values = {
    name = name,
    script = M.relative(cwd, paths.base),
    final = M.relative(cwd, paths.final),
    panel = M.relative(cwd, panel),
    panel_tex = M.relative(cwd, (panel:gsub("%.pdf$", ".tex"))),
    panel_from_final = M.relative(vim.fs.dirname(paths.final), panel),
  }
  local texts = {}
  for _, f in ipairs(FILES) do
    local from = template(options, f.template)
    local text = require("manuscript.project").read(from)
    if not text then
      return nil, "can't read the template " .. from
    end
    texts[f.folder] = text:gsub("{{([%w_]+)}}", function(key) return values[key] end)
  end
  for _, f in ipairs(FILES) do
    vim.fn.mkdir(vim.fs.dirname(paths[f.folder]), "p")
    local out = assert(io.open(paths[f.folder], "w"))
    out:write(texts[f.folder])
    out:close()
  end
  local include = ("\\includegraphics{%s}"):format(M.relative(mdir or cwd, (paths.final:gsub("%.tex$", ""))))
  return { script = paths.base, final = paths.final }, include, mdir
end

-- The figures there are, from `cwd`: the names of the documents in the `final` folder.
function M.names(cwd)
  cwd = vim.fs.normalize(cwd or vim.fn.getcwd())
  local _, _, paths = place("x", cwd)
  local dir = vim.fs.dirname(paths.final)
  local out = {}
  for file, kind in vim.fs.dir(dir) do
    local path = vim.fs.joinpath(dir, file)
    if kind == "file" and file:match("%.tex$")
      and (require("manuscript.project").read(path) or ""):find("\\begin%s*{document}") then
      out[#out + 1] = (file:gsub("%.tex$", ""))
    end
  end
  table.sort(out)
  return out
end

-- The figure an R script draws the panel of (`path`: the `base` folder's <name>.R, with the
-- `final` folder's <name>.tex): { name, script, final, root = cwd }, or nil.
function M.of_script(path, cwd)
  cwd = vim.fs.normalize(cwd or vim.fn.getcwd())
  path = vim.fs.normalize(path)
  local name = vim.fs.basename(path):match("^([%w_-]+)%.[Rr]$")
  if not name then
    return nil
  end
  local _, _, paths = place(name, cwd)
  if vim.fs.dirname(paths.base) == vim.fs.dirname(path) and vim.uv.fs_stat(paths.final) then
    return { name = name, script = path, final = paths.final, root = cwd }
  end
end

local function standalone(text)
  return (text or ""):find("\\documentclass%s*%b[]%s*{standalone}") or (text or ""):find("\\documentclass%s*{standalone}")
end

-- The manuscript the current buffer is a file of (not a standalone figure's): its root, or nil.
local function buffer_manuscript()
  local project = require("manuscript.project")
  local file = vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) or ""
  if file == "" or not project.kind(file) then
    return nil
  end
  local root = project.root(file)
  return root and not standalone(project.read(root)) and root or nil
end

-- Whether line `row` of the current buffer is before its \begin{document} (or in an .Rmd's YAML header).
local function in_preamble(kind, row)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  if kind == "rmd" then
    if not (lines[1] or ""):match("^%-%-%-%s*$") then
      return false
    end
    for i = 2, #lines do
      if lines[i]:match("^%-%-%-%s*$") or lines[i]:match("^%.%.%.%s*$") then
        return row < i
      end
    end
    return false
  end
  for i = row + 1, #lines do
    if lines[i]:match("^%s*\\begin%s*{document}") then
      return true
    end
  end
  return false
end

-- What includes the figure (`path`: from the manuscript's folder, without .tex) in a file of `kind`:
-- a LaTeX figure, or in R Markdown a chunk (its label, as knitr's: fig:<name>).
function M.block(kind, path, name)
  if kind == "rmd" then
    return { ("```{r %s, fig.cap = \"\"}"):format(name), ('knitr::include_graphics("%s.pdf")'):format(path), "```" }
  end
  return {
    "\\begin{figure}[htbp]",
    "  \\centering",
    ("  \\includegraphics[width=\\textwidth]{%s}"):format(path),
    "  \\caption{}",
    ("  \\label{fig:%s}"):format(name),
    "\\end{figure}",
  }
end

function M.run(args)
  local function go(name)
    if not name or name == "" then
      return
    end
    local cwd = vim.fs.normalize(vim.fn.getcwd())
    local function say(m, level) vim.notify("[manuscript] Figure " .. name .. ": " .. m, level) end
    local root = buffer_manuscript()
    if root then -- (in the manuscript: made if it isn't there yet, and put where the cursor is)
      local ok, bad = valid(name)
      if not ok then
        return say(bad, vim.log.levels.ERROR)
      end
      local kind = require("manuscript.project").kind(vim.api.nvim_buf_get_name(0))
      local row = vim.api.nvim_win_get_cursor(0)[1]
      if in_preamble(kind, row) then
        return say(("the cursor is in the %s: put it where the figure goes"):format(kind == "rmd" and "YAML header" or "preamble"),
          vim.log.levels.ERROR)
      end
      local mdir = vim.fs.dirname(root)
      local _, _, paths = place(name, cwd)
      local news = ""
      if not vim.uv.fs_stat(paths.final) then
        local made, why_not = M.make(name, cwd, mdir)
        if not made then
          return say(why_not, vim.log.levels.ERROR)
        end
        for _, file in ipairs({ made.script, made.final }) do
          vim.bo[vim.fn.bufadd(file)].buflisted = true
        end
        news = ("made: %s (its panel, in R) and %s; "):format(M.relative(cwd, made.script), M.relative(cwd, made.final))
      end
      local lines = M.block(kind, M.relative(mdir, (paths.final:gsub("%.tex$", ""))), name)
      vim.api.nvim_buf_set_lines(0, row, row, false, lines)
      -- (the cursor in its caption, to write it)
      local at = kind == "rmd" and { row + 1, #lines[1] - 2 } or { row + 4, #"  \\caption{" }
      vim.api.nvim_win_set_cursor(0, at)
      return say(news .. "put below the cursor")
    end
    local made, include = M.make(name, cwd)
    if not made then
      return say(include, vim.log.levels.ERROR)
    end
    vim.fn.setreg('"', include)
    vim.bo[vim.fn.bufadd(made.final)].buflisted = true
    vim.cmd.edit(vim.fn.fnameescape(made.script))
    say(("%s (its panel, in R) and %s; %s to paste (\")"):format(M.relative(cwd, made.script), M.relative(cwd, made.final), include))
  end
  if args[1] then
    return go(args[1])
  end
  vim.ui.input({ prompt = "Figure's name: " }, go)
end

return M
