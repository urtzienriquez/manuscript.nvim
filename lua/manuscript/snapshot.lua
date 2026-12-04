-- What was sent: each export (output/word/<date>/) and submission (output/submissions/<variant>-<date>/) keeps, in
-- .sent/, the LaTeX it was made from (all.tex: the whole; <part>.tex) and the .bib it cited
-- (references.bib): what diff compares with. Its folder says the rest (when, which journal).
local project_ = require("manuscript.project")
local M = {}

M.FOLDERS = { word = "word", submission = "submissions" }

-- A folder in the manuscript's output/, for what it makes (word/, submissions/, diffs/; nil: output/
-- itself). output/ has a .gitignore of its own: it stays out of git.
function M.folder(project, name)
  local output = vim.fs.joinpath(project.dir, "output")
  local base = name and vim.fs.joinpath(output, name) or output
  vim.fn.mkdir(base, "p")
  if not vim.uv.fs_stat(vim.fs.joinpath(output, ".gitignore")) then
    vim.fn.writefile({ "*" }, vim.fs.joinpath(output, ".gitignore"))
  end
  return base
end

-- A new folder in output/word/ or output/submissions/: <stem>, or <stem>-2, -3... if there is one already.
function M.new_folder(project, kind, stem)
  local base = M.folder(project, M.FOLDERS[kind])
  local name, n = stem, 1
  while vim.uv.fs_stat(vim.fs.joinpath(base, name)) do
    n = n + 1
    name = stem .. "-" .. n
  end
  local dir = vim.fs.joinpath(base, name)
  vim.fn.mkdir(dir, "p")
  return dir
end

-- Keeps, in `folder`, what it was made from: `texs` ({ all = path, <part> = path }) and the .bib.
function M.record(project, folder, texs)
  local sent = vim.fs.joinpath(folder, ".sent")
  vim.fn.mkdir(sent, "p")
  for name, path in pairs(texs) do
    assert(vim.uv.fs_copyfile(path, vim.fs.joinpath(sent, name .. ".tex")))
  end
  local bib = {}
  for _, path in ipairs(project.bibs) do
    bib[#bib + 1] = project_.read(path) or ""
  end
  vim.fn.writefile(vim.split(table.concat(bib, "\n"), "\n", { plain = true }), vim.fs.joinpath(sent, "references.bib"))
end

-- The exports and submissions of a project, the last first: { name (its folder's: "2026-11-25",
-- "geb-2026-11-25"), dir, kind ("word" or "submission"), variant (a submission's) }.
function M.list(project)
  local out = {}
  for kind, folder in pairs(M.FOLDERS) do
    local base = vim.fs.joinpath(project.dir, "output", folder)
    for name, type in vim.fs.dir(base) do
      local st = type == "directory" and vim.uv.fs_stat(vim.fs.joinpath(base, name, ".sent", "all.tex"))
      if st then
        out[#out + 1] = {
          name = name, dir = vim.fs.joinpath(base, name), kind = kind, time = st.mtime.sec + st.mtime.nsec / 1e9,
          variant = kind == "submission" and (name:gsub("%-%d%d%d%d%-%d%d%-%d%d[-%d]*$", "")) or nil,
        }
      end
    end
  end
  table.sort(out, function(a, b) return a.time > b.time end)
  return out
end

-- What a version was made from: its LaTeX (all.tex, or a part's), its .bib's text.
function M.tex(s, part)
  return vim.fs.joinpath(s.dir, ".sent", (part or "all") .. ".tex")
end

function M.bib(s)
  return project_.read(vim.fs.joinpath(s.dir, ".sent", "references.bib")) or ""
end

-- An export's Word file of a part: <part>_<folder>.docx.
function M.docx(s, part)
  return vim.fs.joinpath(s.dir, part .. "_" .. s.name .. ".docx")
end

-- The names a version can have (for completion): the parts (main, appendix1...), @1, @2026-10-23...,
-- ".", and the git tags, branches and recent commits.
function M.names()
  local project = project_.find()
  local out = #project.parts > 1 and vim.tbl_map(function(p) return p.name end, project.parts) or {}
  out[#out + 1] = "."
  for k, s in ipairs(M.list(project)) do
    out[#out + 1] = "@" .. k
    out[#out + 1] = "@" .. s.name
  end
  if project.git then
    local r = vim.system({ "git", "-C", project.dir, "for-each-ref", "--format=%(refname:short)", "refs/tags", "refs/heads", "refs/remotes" }, { text = true }):wait()
    vim.list_extend(out, vim.split(vim.trim(r.stdout or ""), "\n", { trimempty = true }))
    out[#out + 1] = "HEAD"
    r = vim.system({ "git", "-C", project.dir, "log", "--format=%h", "-15" }, { text = true }):wait()
    vim.list_extend(out, vim.split(vim.trim(r.stdout or ""), "\n", { trimempty = true }))
  end
  return out
end

return M
