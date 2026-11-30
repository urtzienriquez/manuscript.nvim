-- Text transforms of LaTeX for a submission's source: its comments out, and the variant's switches
-- resolved in the text (\ifanonymous A\else B\fi: only A or B left, so that an anonymous source has
-- no authors even in a branch TeX would skip).
local M = {}

-- TeX's conditionals: a \fi closes each (their nesting decides which \else and \fi are a switch's).
local PRIMITIVE = {}
for _, name in ipairs({ "if", "ifcat", "ifnum", "ifdim", "ifodd", "ifvmode", "ifhmode", "ifmmode", "ifinner",
  "ifvoid", "ifhbox", "ifvbox", "ifx", "ifeof", "iftrue", "iffalse", "ifcase", "ifdefined", "ifcsname",
  "iffontchar", "ifincsname", "ifpdfprimitive", "ifpdfabsnum", "ifpdfabsdim", "ifprimitive", "ifabsnum",
  "ifabsdim" }) do
  PRIMITIVE[name] = true
end

-- Where a control word ends, and the spaces TeX skips after it (and one end of line, not a blank
-- line, which is a paragraph).
local function skip_after(text, i)
  local j = i
  while text:sub(j, j):match("[ \t]") do
    j = j + 1
  end
  if text:sub(j, j) == "\n" then
    local k = j + 1
    while text:sub(k, k):match("[ \t]") do
      k = k + 1
    end
    if text:sub(k, k) ~= "\n" then
      return k
    end
  end
  return j
end

-- a .. b, with a space between when a ends with a control word and b starts with a letter (else
-- they would make another one; TeX skips that space).
local function join(a, b)
  if a:match("\\%a+$") and b:match("^%a") then
    return a .. " " .. b
  end
  return a .. b
end

-- The conditionals of a text: TeX's, those \newif defines, and the switches.
local function conditionals(text, switches)
  local out = vim.deepcopy(PRIMITIVE)
  for name in text:gmatch("\\newif%s*\\(if%a+)") do
    out[name] = true
  end
  for name in text:gmatch("\\newif%s*\\csname%s*(if%a+)%s*\\endcsname") do
    out[name] = true
  end
  for name in pairs(switches) do
    out["if" .. name] = true
  end
  return out
end

-- The text with each `\if<switch> A \else B \fi` (switches: { name = true|false }) replaced by A or
-- B, nested ones too; \newif\if<switch> and \let\if<switch> stay as they are.
function M.resolve(text, switches)
  local known = conditionals(text, switches)
  local function one(s)
    local pos = 1
    while true do
      local a, b, name = s:find("\\(if%a+)", pos)
      if not a then
        return s
      end
      local switch = name:sub(3)
      local before = s:sub(math.max(a - 12, 1), a - 1)
      local defining = before:match("\\newif%s*$") or before:match("\\let%s*$") or before:match("\\def%s*$")
      if switches[switch] ~= nil and not s:sub(b + 1, b + 1):match("%a") and not defining then
        -- its \else and \fi: at its depth, counting the conditionals inside it
        local depth, i, else_at, fi_at, fi_end = 0, b + 1, nil, nil, nil
        while true do
          local c, d, word = s:find("\\(%a+)", i)
          if not c then
            break
          end
          local prev = s:sub(math.max(c - 12, 1), c - 1)
          if known[word] and not prev:match("\\newif%s*$") and not prev:match("\\let%s*$") then
            depth = depth + 1
          elseif word == "fi" then
            if depth == 0 then
              fi_at, fi_end = c, d
              break
            end
            depth = depth - 1
          elseif word == "else" and depth == 0 and not else_at then
            else_at = { c, d }
          end
          i = d + 1
        end
        if not fi_at then -- (unbalanced: left as it is)
          pos = b + 1
        else
          local yes = else_at and s:sub(skip_after(s, b + 1), else_at[1] - 1) or s:sub(skip_after(s, b + 1), fi_at - 1)
          local no = else_at and s:sub(skip_after(s, else_at[2] + 1), fi_at - 1) or ""
          local rest = s:sub(skip_after(s, fi_end + 1))
          return join(join(s:sub(1, a - 1), one(switches[switch] and yes or no)), one(rest))
        end
      else
        pos = b + 1
      end
    end
  end
  return one(text)
end

-- Where comments can't be: verbatim environments and the arguments of \url, \href, \nolinkurl (a
-- % there is a character). { [start] = end } of those spans.
local VERBATIM = { "verbatim", "Verbatim", "lstlisting", "minted", "comment", "alltt" }
local function protected(text)
  local spans = {}
  for _, env in ipairs(VERBATIM) do
    local pos = 1
    while true do
      local a = text:find("\\begin%s*{" .. env .. "%*?}", pos)
      if not a then
        break
      end
      local _, e = text:find("\\end%s*{" .. env .. "%*?}", a)
      e = e or #text
      spans[a] = e
      pos = e + 1
    end
  end
  for _, cmd in ipairs({ "url", "href", "nolinkurl" }) do
    local pos = 1
    while true do
      local a, b = text:find("\\" .. cmd .. "%s*{", pos)
      if not a then
        break
      end
      local _, e = text:find("^%b{}", b)
      e = e or b
      spans[a] = e
      pos = e + 1
    end
  end
  return spans
end

-- The text without its comments, as TeX reads it: a comment line goes (with its end of line), a
-- comment at the end of a line takes the end of line with it (and the next line's indentation);
-- \% stays, and so does a % in a verbatim environment or a URL.
function M.strip_comments(text)
  local spans = protected(text)
  local out, i, n = {}, 1, #text
  while i <= n do
    if spans[i] then
      out[#out + 1] = text:sub(i, spans[i])
      i = spans[i] + 1
    else
      local c = text:sub(i, i)
      if c == "\\" then
        out[#out + 1] = text:sub(i, i + 1)
        i = i + 2
      elseif c == "%" then
        local eol = text:find("\n", i, true) or n + 1
        local line_start = (text:sub(1, i - 1):match(".*\n()") or 1)
        local whole_line = text:sub(line_start, i - 1):match("^[ \t]*$")
        if whole_line then -- (the line goes: its indentation, copied already, too)
          while #out > 0 and out[#out]:match("^[ \t]*$") do
            out[#out] = nil
          end
          if #out > 0 then
            out[#out] = out[#out]:gsub("[ \t]*$", "")
          end
          i = eol + 1
        else -- (the end of line goes too, and the next line's indentation)
          i = eol + 1
          while text:sub(i, i):match("[ \t]") do
            i = i + 1
          end
          local tail = (out[#out - 1] or "") .. (out[#out] or "") -- (a control word: "\r" .. "elax")
          if tail:match("\\%a+$") and text:sub(i, i):match("%a") then
            out[#out + 1] = " " -- (\foo%<eol>bar: \foo bar, not \foobar)
          end
        end
      else
        local j = i
        while j <= n and not spans[j] and not text:sub(j, j):match("[\\%%]") do
          j = j + 1
        end
        out[#out + 1] = text:sub(i, j - 1)
        i = j
      end
    end
  end
  return table.concat(out)
end

-- The definitions of a preamble, each at the start of a line: { s, e (its line's end too, when
-- nothing else is on it), name, used (a pattern: where the text uses it) }. Commands of letters only
-- (one with @ in it is a package's); \renewcommand and \renewenvironment change one that exists.
local function definitions(pre)
  local out = {}
  local function add(s, e, name, used)
    local after = pre:match("^[ \t]*\n()", e + 1)
    out[#out + 1] = { s = s, e = after and after - 1 or e, name = name, used = used }
  end
  local function command(name)
    return "\\" .. name .. "%f[^%a]"
  end
  for s in pre:gmatch("()[^\n]+") do
    local line = pre:sub(s)
    local name, at = line:match("^[ \t]*\\newcommand%*?%s*{?\\(%a+)}?()")
    if not name then
      name, at = line:match("^[ \t]*\\providecommand%*?%s*{?\\(%a+)}?()")
    end
    if not name then
      name, at = line:match("^[ \t]*\\DeclareRobustCommand%*?%s*{?\\(%a+)}?()")
    end
    if name then -- [args][default]{body}
      local rest = line:sub(at)
      local i = rest:match("^%s*%b[]()") or 1
      i = rest:match("^%s*%b[]()", i) or i
      local e = rest:match("^%s*%b{}()", i)
      if e then
        add(s, s + at - 1 + e - 2, name, command(name))
        if i == 1 then -- (no arguments: its text)
          out[#out].text = rest:match("^%s*%b{}"):match("^%s*{(.*)}$")
        end
      end
    end
    name, at = line:match("^[ \t]*\\def\\(%a+)()")
    if name then -- #1#2{body}
      local e = line:sub(at):match("^[^{]*%b{}()")
      if e then
        add(s, s + at - 1 + e - 2, name, command(name))
      end
    end
    local e
    name, e = line:match("^[ \t]*\\let\\(%a+)%s*=?%s*\\[%a@]+()")
    if name then
      add(s, s + e - 2, name, command(name))
    end
    name, at = line:match("^[ \t]*\\newenvironment%*?%s*{(%a+%*?)}()")
    if name then -- [args][default]{begin}{end}
      local rest = line:sub(at)
      local i = rest:match("^%s*%b[]()") or 1
      i = rest:match("^%s*%b[]()", i) or i
      e = rest:match("^%s*%b{}%s*%b{}()", i)
      if e then
        add(s, s + at - 1 + e - 2, name, "\\begin%s*{" .. vim.pesc(name) .. "}")
      end
    end
    name, e = line:match("^[ \t]*\\newcounter%s*{(%a+)}()")
    if name then
      e = line:match("^%s*%b[]()", e) or e
      add(s, s + e - 2, name, "{" .. name .. "}")
      out[#out].also = command("the" .. name)
    end
  end
  return out
end

-- The text with each command its preamble defines without arguments (\newcommand{\name}{text})
-- replaced by its text where it is used, again until none is left: a submission's LaTeX without
-- commands of its own for text (\paperkeywords, \R). As TeX reads it, the spaces after a use go
-- (and one end of line, not a blank line). A text with # or a comment in it is left as it is.
function M.expand(text)
  local body = text:find("\\begin%s*{document}")
  if not body then
    return text
  end
  for _ = 1, 20 do
    local changed = false
    for _, d in ipairs(definitions(text:sub(1, body - 1))) do
      if d.text and not d.text:find("#", 1, true) and not d.text:find("[^\\]%%") and not d.text:find("^%%") then
        local out, pos = {}, 1
        while true do
          local a, b = text:find("\\" .. d.name .. "%f[^%a]", pos)
          while a and a >= d.s and a <= d.e do -- (not in its definition)
            a, b = text:find("\\" .. d.name .. "%f[^%a]", b + 1)
          end
          if not a then
            break
          end
          local after = skip_after(text, b + 1)
          local piece = text:sub(pos, a - 1) .. d.text
          if piece:match("\\%a+$") and text:sub(after, after):match("%a") then -- (\R, then a word: not \Rword)
            piece = piece .. " "
          end
          out[#out + 1], pos, changed = piece, after, true
        end
        if changed then
          text = table.concat(out) .. text:sub(pos)
          body = text:find("\\begin%s*{document}")
          break -- (positions moved: the definitions again)
        end
      end
    end
    if not changed then
      break
    end
  end
  return text
end

-- The text without the definitions of its preamble that nothing uses (in the text or in another
-- definition), again until none is left; and a \makeatletter...\makeatother they leave empty.
function M.unused(text)
  local body = text:find("\\begin%s*{document}")
  if not body then
    return text
  end
  local pre, rest = text:sub(1, body - 1), text:sub(body)
  repeat
    local gone = false
    for _, d in ipairs(definitions(pre)) do
      local others = pre:sub(1, d.s - 1) .. pre:sub(d.e + 1) .. rest
      if not others:find(d.used) and not (d.also and others:find(d.also)) then
        pre, gone = pre:sub(1, d.s - 1) .. pre:sub(d.e + 1), true
        break
      end
    end
  until not gone
  pre = pre:gsub("\\makeatletter%s*\\makeatother[ \t]*\n?", "")
  return pre .. rest
end

return M
