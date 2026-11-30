library(tikzDevice)

width <- 7
height <- 3.5
if (interactive()) {
  dev.new(width = width, height = height, noRStudioGD = TRUE)
} else {
  tikz("{{panel_tex}}", width = width, height = height, standAlone = TRUE)
}

plot(1, 1, xlab = "X axis", ylab = "Y axis")

if (!interactive()) {
  dev.off()
  setwd("{{base}}")
  tools::texi2pdf("{{name}}.tex", clean = TRUE)
  unlink("{{name}}.tex")
}
