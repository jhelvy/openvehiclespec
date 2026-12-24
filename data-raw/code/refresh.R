# Update one source at a time so an EV Compare outage cannot block EPA updates.
source("data-raw/code/sources.R")
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || !args %in% c("epa", "evcompare")) {
  stop("Use Rscript data-raw/code/refresh.R epa or Rscript data-raw/code/refresh.R evcompare")
}

fetch <- function(url) {
  httr2::request(url) |>
    httr2::req_timeout(120) |>
    httr2::req_retry(max_tries = 3) |>
    httr2::req_perform()
}

if (args == "epa") {
  dest <- "data-raw/vehicles.csv"
  response <- fetch("https://www.fueleconomy.gov/feg/epadata/vehicles.csv")
  tmp <- tempfile(tmpdir = "data-raw", fileext = ".csv")
  writeBin(httr2::resp_body_raw(response), tmp)
  latest <- read_epa(tmp)
  old <- read_epa(dest)
  if (nrow(latest) < nrow(old) || max(latest$year) < max(old$year)) {
    stop("EPA download has fewer records or ends earlier. Review the source before replacing it.")
  }
} else {
  dest <- "data-raw/evcompare.json"
  response <- fetch("https://evcompare.org/data/evs.json")
  feed <- jsonlite::fromJSON(httr2::resp_body_string(response)) |> extract_evcompare()
  tmp <- tempfile(tmpdir = "data-raw", fileext = ".json")
  jsonlite::write_json(feed, tmp, auto_unbox = TRUE, pretty = TRUE, na = "null", digits = NA)
}
stopifnot(file.rename(tmp, dest))
message("Updated ", dest, ". Run Rscript data-raw/code/build.R to rebuild the Parquet file.")
