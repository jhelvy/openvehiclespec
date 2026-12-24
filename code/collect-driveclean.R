# Run this yourself from a terminal. DriveClean's robots.txt turns away AI crawlers.
# The limit counts new page requests only. It never edits data-raw/driveclean.csv.
source("code/sources.R")
source("code/driveclean.R")
args <- commandArgs(trailingOnly = TRUE)
scopes <- c("plugins", names(driveclean_fuels))
if (!length(args) || length(args) > 2 || !args[1] %in% scopes ||
    (length(args) == 2 && !str_detect(args[2], "^[1-9][0-9]*$"))) {
  stop("Use Rscript code/collect-driveclean.R ", str_flatten(scopes, "|"), " [page_limit]")
}
fuels <- if (args[1] == "plugins") c("bev", "phev") else args[1]
limit <- if (length(args) == 2) as.numeric(args[2]) else Inf
cache <- ".cache/driveclean"
rows <- collect_driveclean(fuels, cache, limit = limit)
saved <- readr::read_csv("data-raw/driveclean.csv", show_col_types = FALSE)
results <- review_driveclean(rows, read_epa("data-raw/vehicles.csv"), saved)
path <- file.path(cache, paste0(args[1], ".csv"))
readr::write_csv(results, path, na = "")
print(count(results, status))
message("Wrote ", path, if (!attr(rows, "complete")) ". Run again to collect more pages.")
