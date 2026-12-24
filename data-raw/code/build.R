# Run from the repository root. This build never uses the network.
source("data-raw/code/harmonize.R")

source("data-raw/code/sources.R")
source("data-raw/code/enrich.R")
source("data-raw/code/quality.R")
source("data-raw/code/report.R")
source("data-raw/code/trims.R")
epa <- read_epa("data-raw/vehicles.csv")
cars <- arrow::read_parquet("data-raw/carsheet.parquet")
ev <- read_evcompare()
stopifnot(nrow(epa) > 0, nrow(cars) > 0, nrow(ev$models) == ev$count, ev$count > 0)

vehicles <- epa |> add_listings() |> harmonize(cars, ev$models, read_crosswalk()) |>
  enrich() |> add_quality()
dir.create("data-raw/output", showWarnings = FALSE)
output <- "data-raw/output/vehicles.parquet"
tmp <- tempfile(tmpdir = "data-raw/output")
arrow::write_parquet(vehicles, tmp, compression = "zstd")
check <- arrow::read_parquet(tmp)
stopifnot(
  identical(names(check), names(vehicles)),
  all(vapply(names(epa), function(key) identical(check[[key]], epa[[key]]), logical(1)))
)
stopifnot(file.rename(tmp, output))

found <- find_trims(vehicles, cars, ev$models, read_records("data-raw/manufacturer.csv"))
registry <- read_registry()
updated <- update_registry(found, registry)
if (!identical(updated, registry)) {
  message("Added ", nrow(updated) - nrow(registry), " trim IDs to data-raw/ovs-registry.csv")
  readr::write_csv(updated, "data-raw/ovs-registry.csv", na = "")
}
trims <- add_ovs_ids(found, updated)
arrow::write_parquet(trims, tmp, compression = "zstd")
stopifnot(identical(arrow::read_parquet(tmp), trims), file.rename(tmp, "data-raw/output/trims.parquet"))
report <- quality_report(vehicles, trims, read_previous("vehicles"), read_previous("trims"), names(epa))
writeLines(report, "data-raw/quality-report.md")

vehicles |>
  summarise(
    records = n(), carsheet = sum(carsheet_n > 0), evcompare = sum(evcompare_n > 0),
    priced = sum(!is.na(msrp_min_usd)), single_price = sum(!is.na(msrp_usd)),
    any_price = sum(!is.na(msrp_min_usd) | !is.na(listed_msrp_usd)),
    electric_range = sum(!is.na(electric_range_mi)), .by = powertrain
  ) |>
  print(width = Inf)
