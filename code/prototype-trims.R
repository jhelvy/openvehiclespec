# Write the step 8 prototype to prototype/, which git ignores. The public file
# keeps one row per EPA ID. Run after code/build.R.
source("code/harmonize.R")
source("code/enrich.R")
source("code/quality.R")
source("code/trims.R")
vehicles <- arrow::read_parquet("data/vehicles.parquet")
trims <- find_trims(
  vehicles, arrow::read_parquet("data-raw/carsheet.parquet"),
  jsonlite::read_json("data-raw/evcompare.json", simplifyVector = TRUE)$models,
  read_records("data-raw/manufacturer.csv")
)
# These IDs are provisional until the format is adopted, so start fresh each time.
result <- split_trims(vehicles, trims, empty_registry(), Sys.Date())
dir.create("prototype", showWarnings = FALSE)
arrow::write_parquet(result$rows, "prototype/vehicles-trims.parquet", compression = "zstd")
readr::write_csv(result$registry, "prototype/ovs-registry.csv", na = "")
print(count(result$rows, powertrain, row_scope))
