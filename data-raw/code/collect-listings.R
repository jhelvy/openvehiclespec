# Run independently of the offline build. The limit counts new requests only.
source("data-raw/code/harmonize.R")
source("data-raw/code/sources.R")
source("data-raw/code/listings.R")
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) || length(args) > 2 || (length(args) == 2 && !str_detect(args[2], "^[1-9][0-9]*$"))) {
  stop("Use Rscript data-raw/code/collect-listings.R pilot|bev-review|plugins|all [request_limit]")
}
limit <- if (length(args) == 2) as.numeric(args[2]) else 100
targets <- read_epa("data-raw/vehicles.csv") |>
  mutate(powertrain = epa_powertrain(atvType, fuelType1)) |>
  listing_targets(args[1])
cache <- ".cache/epa-listings"
results <- collect_listings(targets, "data-raw/epa-listings.csv", cache, limit = limit)
readr::write_csv(results, file.path(cache, "last-run.csv"), na = "")
print(count(results, status))
message(nrow(targets) - nrow(results), " unprocessed. See ", cache, "/last-run.csv")
if (any(results$status %in% c("failed", "review"))) {
  stop("Some requests failed or need review. Existing values were retained.")
}
