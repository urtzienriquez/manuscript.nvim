--- fullcite.lua
--- A reference in full where it is cited: biblatex's \fullcite (prepare.lua writes it as a link to
--- manuscript-fullcite: around its \cite, as pandoc drops \fullcite) becomes the bibliography's
--- entry of each item, in the document's style (--csl), its notes around it, as neoffice.nvim writes
--- [@key]{.full}. Not one of the citations: not numbered among them, not in the bibliography.
--- Runs before the citations are formatted (refsection-bibliographies.lua).
PANDOC_VERSION:must_be_at_least({ 2, 19, 1 })
local utils = require("pandoc.utils")
local TARGET = "manuscript-fullcite:"

local function citations_of(link)
	local out = {}
	for _, el in ipairs(link.content) do
		if el.t == "Cite" then
			for _, c in ipairs(el.citations) do
				out[#out + 1] = c
			end
		end
	end
	return out
end

-- An entry's text (a csl-entry Div): its inlines, without the number a numbered style puts before it.
local function inlines_of(div)
	local out = pandoc.Inlines({})
	pandoc.Div(div.content):walk({
		Plain = function(b) out:extend(b.content) end,
		Para = function(b) out:extend(b.content) end,
	})
	out = out:walk({
		Span = function(s)
			if s.classes:includes("csl-left-margin") then
				return {}
			elseif s.classes:includes("csl-right-inline") then
				return s.content
			end
		end,
	})
	while #out > 0 and (out[#out].t == "Space" or out[#out].t == "SoftBreak") do
		out:remove(#out)
	end
	-- (without its final period, as biblatex's \fullcite: the sentence's own follows)
	local last = out[#out]
	if last and last.t == "Str" and last.text:match("%.$") then
		last.text = last.text:sub(1, -2)
		if last.text == "" then
			out:remove(#out)
		end
	end
	return out
end

return {
	{
		Pandoc = function(doc)
			local keys, seen = {}, {}
			doc:walk({
				Link = function(l)
					if l.target == TARGET then
						for _, c in ipairs(citations_of(l)) do
							if not seen[c.id] then
								seen[c.id], keys[#keys + 1] = true, c.id
							end
						end
					end
				end,
			})
			if #keys == 0 then
				return nil
			end
			local entries = {}
			if doc.meta.bibliography or doc.meta.references then
				local meta = pandoc.Meta({})
				for k, v in pairs(doc.meta) do
					meta[k] = v
				end
				local cites = pandoc.Inlines({})
				for _, k in ipairs(keys) do
					cites:insert(pandoc.Cite({ pandoc.Str("@" .. k) }, { pandoc.Citation(k, "NormalCitation") }))
				end
				meta.nocite = pandoc.MetaInlines(cites)
				meta["suppress-bibliography"] = nil
				meta.references = utils.references(doc)
				utils.citeproc(pandoc.Pandoc({}, meta)):walk({
					Div = function(d)
						local key = d.identifier:match("^ref%-(.+)$")
						if key and d.classes:includes("csl-entry") then
							entries[key] = inlines_of(d)
						end
					end,
				})
			end
			return doc:walk({
				Link = function(l)
					if l.target ~= TARGET then
						return nil
					end
					local out = pandoc.Inlines({})
					for i, c in ipairs(citations_of(l)) do
						if not entries[c.id] then -- (not in the .bib: a citation, which citeproc says is missing)
							return l.content
						end
						if i > 1 then
							out:extend({ pandoc.Str(";"), pandoc.Space() })
						end
						if #c.prefix > 0 then
							out:extend(c.prefix)
							out:insert(pandoc.Space())
						end
						out:extend(entries[c.id])
						if #c.suffix > 0 then
							if not utils.stringify(c.suffix):match("^[,;.:]") then
								out:extend({ pandoc.Str(","), pandoc.Space() })
							end
							out:extend(c.suffix)
						end
					end
					return pandoc.Span(out, { class = "fullcite" })
				end,
			})
		end,
	},
}
