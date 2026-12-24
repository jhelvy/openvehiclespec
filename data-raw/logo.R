# Draw the ovs hex logo, a histogram of EPA fuel economy bent into a dial. The
# needle is the median. Run from the repository root.
#
#   Rscript data-raw/logo.R redline            # save man/figures/logo.png
#   Rscript data-raw/logo.R redline <file>     # save somewhere else
#
# One data unit is one inch. The letters are strokes, so no fonts are needed.
library(ggplot2)

palettes <- list(
  redline  = list(bg = "#1C1C1E", edge = "#E5383B", text = "#F5F3F0", needle = "#E5383B",
                  ramp = c("#6B6B70", "#D9D6D0", "#F4A261", "#E5383B")),
  daylight = list(bg = "#FBFAF7", edge = "#1F4E8C", text = "#1B2A41", needle = "#D1495B",
                  ramp = c("#B8C4D6", "#6E9BD1", "#1F4E8C")),
  forest   = list(bg = "#12372A", edge = "#ADBC9F", text = "#FBFADA", needle = "#FBFADA",
                  ramp = c("#436850", "#ADBC9F", "#E9F5A1")),
  sunset   = list(bg = "#231942", edge = "#F26B5E", text = "#FFF4E9", needle = "#FFF4E9",
                  ramp = c("#6A4C93", "#C74B7C", "#F26B5E", "#FFC857"))
)

args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 1:2 || !args[1] %in% names(palettes)) {
  stop("Use Rscript data-raw/logo.R ", paste(names(palettes), collapse = "|"), " [file]")
}
colors <- palettes[[args[1]]]
file <- if (length(args) == 2) args[2] else "man/figures/logo.png"

# Combined MPG, or MPGe for electric cars, on a log scale from 10 to 140.
mpg <- arrow::read_parquet("data-raw/output/vehicles.parquet", col_select = "comb08")$comb08
mpg <- pmin(pmax(mpg, 10), 140)
breaks <- exp(seq(log(10), log(140), length.out = 30))
count <- hist(mpg, breaks, plot = FALSE)$counts
angle <- function(v) (200 - 220 * log(v / 10) / log(14)) * pi / 180

arc <- function(x, y, r, from, to, id) {
  a <- seq(from, to, length.out = 80) * pi / 180
  data.frame(x = x + r * cos(a), y = y + r * sin(a), id = id)
}
hexagon <- function(r) {
  a <- seq(30, 330, by = 60) * pi / 180
  data.frame(x = r * cos(a), y = r * sin(a))
}
center <- 0.13
middle <- angle(sqrt(breaks[-1] * breaks[-length(breaks)]))
inner <- 0.33
outer <- inner + 0.012 + 0.27 * sqrt(count / max(count))
spokes <- data.frame(
  x = inner * cos(middle), y = center + inner * sin(middle),
  xend = outer * cos(middle), yend = center + outer * sin(middle),
  color = colorRampPalette(colors$ramp)(length(middle))
)
tip <- angle(median(mpg))
letters_y <- -0.45
word <- rbind(
  arc(-0.28, letters_y, 0.14, 0, 360, "o"),
  data.frame(x = c(-0.065, 0.056, 0.177), y = letters_y + c(0.14, -0.14, 0.14), id = "v"),
  arc(0.345, letters_y + 0.07, 0.07, 20, 270, "s"),
  arc(0.345, letters_y - 0.07, 0.07, 90, -160, "s")
)
inches <- function(x) x * 96 / .pt

logo <- ggplot() +
  geom_polygon(aes(x, y), hexagon(1), fill = colors$edge) +
  geom_polygon(aes(x, y), hexagon(0.95), fill = colors$bg) +
  geom_segment(aes(x, y, xend = xend, yend = yend, color = I(color)), spokes,
               linewidth = inches(0.032), lineend = "round") +
  annotate("segment", x = 0, y = center, xend = 0.25 * cos(tip), yend = center + 0.25 * sin(tip),
           color = colors$needle, linewidth = inches(0.035), lineend = "round") +
  annotate("point", x = 0, y = center, color = colors$needle, size = inches(0.1), stroke = 0) +
  geom_path(aes(x, y, group = id), word, color = colors$text, linewidth = inches(0.056),
            lineend = "round", linejoin = "round") +
  coord_fixed(xlim = c(-1, 1) * sqrt(3) / 2, ylim = c(-1, 1), expand = FALSE) +
  theme_void()
ggsave(file, logo, width = sqrt(3), height = 2, dpi = 600, bg = "transparent")
