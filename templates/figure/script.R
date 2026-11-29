# {{name}}: the panel of a figure, drawn in R. Its paths start at the project's root (the folder
# with figures/ in it): R started there, as R.nvim starts it. The figure itself is {{final}}, a
# LaTeX overlay on this panel (labels, arrows, insets...), which the manuscript includes.
#
# Sent to R (the whole file, or line by line), the panel is drawn in a window, to look at it.
# Run by Rscript, it is written, {{panel}}: :Manuscript build here does that, then builds
# the figure.
library(tikzDevice)
# (its text is LaTeX: %, _, &, # and $ in labels as \%, \_...; or uncomment this, for plain text)
# options(tikzSanitize = TRUE)

width <- 7 # inches: the panel's size in the figure
height <- 3.5

draw <- function() {
  plot(1, 1, xlab = "X axis", ylab = "Y axis")
}

if (interactive()) {
  dev.new(width = width, height = height, noRStudioGD = TRUE)
  draw()
} else {
  # drawn as LaTeX (tikzDevice), then made a PDF by LaTeX: its text in the paper's fonts
  tex <- "{{panel_tex}}"
  tikz(tex, width = width, height = height, standAlone = TRUE)
  draw()
  invisible(dev.off())
  old <- setwd(dirname(tex))
  tryCatch(tools::texi2pdf(basename(tex), clean = TRUE), finally = setwd(old))
  unlink(tex)
}
