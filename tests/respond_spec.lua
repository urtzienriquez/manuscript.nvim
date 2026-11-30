-- tests/respond_spec.lua: the response to the reviewers, from their comments.
local respond = require("manuscript.respond")

describe("the reviewers' comments", function()
  it("split by reviewer and where they number them, each as written; over lines and paragraphs", function()
    local letter = table.concat({
      "Dear Dr Author, thank you for your submission.",
      "",
      "Reviewer #1:",
      "1. The methods are unclear",
      "about the sites.",
      "2) Figure 2 needs a scale bar (50% larger).",
      "",
      "Its legend is too small.",
      "Comments of Reviewer 2",
      "(1) Cite Smith & Jones.",
      "- And a bullet.",
    }, "\n")
    local reviews = respond.split(letter)
    assert.equals(2, #reviews) -- (the letter before the first reviewer: no comment to answer)
    assert.equals("Reviewer #1", reviews[1].reviewer)
    assert.same({
      "1. The methods are unclear about the sites.",
      "2) Figure 2 needs a scale bar (50% larger).\n\nIts legend is too small.",
    }, reviews[1].comments)
    assert.equals("Comments of Reviewer 2", reviews[2].reviewer)
    assert.same({ "(1) Cite Smith & Jones.", "- And a bullet." }, reviews[2].comments)
    -- without reviewers named: all of it, the first lines too
    assert.equals("1. Fix the title.", respond.split("1. Fix the title.\n2. And the abstract.")[1].comments[1])
  end)

  it("without numbers: each paragraph a comment; in the document, each quoted and escaped, no numbers added", function()
    local reviews = respond.split("Referee 1\n\nFirst remark,\non two lines.\n\nSecond remark: 50% & $5.\n")
    assert.same({ "First remark, on two lines.", "Second remark: 50% & $5." }, reviews[1].comments)
    local tex = respond.document(reviews, ".build/paper/paper")
    assert.truthy(tex:find(table.concat({
      "\\subsection*{Referee 1}",
      "",
      "\\begin{reviewer}",
      "First remark, on two lines.",
      "\\end{reviewer}",
      "",
      "",
      "\\begin{reviewer}",
      "Second remark: 50\\% \\& \\$5.",
      "\\end{reviewer}",
    }, "\n"), 1, true))
    assert.falsy(tex:find("1.1", 1, true) or tex:find("1.2", 1, true))
    assert.truthy(tex:find("\\externaldocument[ms-]{.build/paper/paper}", 1, true))
  end)
end)
