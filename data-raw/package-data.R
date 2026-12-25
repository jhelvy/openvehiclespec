# Put the two tables in the R package and write their help pages. Run from the
# repository root after the build, then run devtools::document():
#
#   Rscript data-raw/package-data.R                       # version is today
#   Rscript data-raw/package-data.R --version=2026.12.24
#
# The version set here is the one data-raw/release.R publishes.
# Needs nanoparquet and usethis.
args <- commandArgs(trailingOnly = TRUE)
version <- sub("^--version=", "", grep("^--version=", args, value = TRUE))
if (length(version) == 0) version <- format(Sys.Date(), "%Y.%m.%d")
stopifnot(grepl("^[0-9]{4}\\.[0-9]{2}\\.[0-9]{2}(\\.[0-9]+)?$", version))

# The same result as ovs_data(version = version).
read_table <- function(table) {
  file <- paste0("data-raw/output/", table, ".parquet")
  out <- as.data.frame(nanoparquet::read_parquet(file))
  attr(out, "ovs_version") <- version
  out
}
vehicles <- read_table("vehicles")
trims <- read_table("trims")
usethis::use_data(vehicles, trims, overwrite = TRUE, compress = "xz", version = 3)

# Write the help pages from the dictionary.
dictionary <- read.csv("data-raw/dictionary.csv", colClasses = "character")
rows <- function(table) {
  d <- dictionary[dictionary$table == table, ]
  c(
    "#' @format",
    sprintf("#' A data frame with %s rows and %d columns.",
            format(nrow(get(table)), big.mark = ","), ncol(get(table))),
    "#'",
    "#' Variable | Unit | Description | Source",
    "#' -------- | ---- | ----------- | ------",
    sprintf("#' `%s` | %s | %s | %s", d$variable, d$unit, d$description, d$source)
  )
}
shared <- c(
  "#'",
  "#' @section License:",
  "#' The data are licensed under",
  "#' [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). EPA records are in",
  "#' the public domain. See the",
  "#' [source terms](https://jhelvy.github.io/ovs/vignettes/sources.html#license-and-data-reuse).",
  "#'",
  "#' @source [FuelEconomy.gov](https://www.fueleconomy.gov/feg/download.shtml) and the",
  "#' [sources](https://jhelvy.github.io/ovs/vignettes/sources.html)",
  "#' named in the last column."
)
writeLines(c(
  "# Written by data-raw/package-data.R from data-raw/dictionary.csv. Do not edit.",
  "",
  "#' Vehicles in the Open Vehicle Specs data",
  "#'",
  "#' One row per EPA vehicle ID, with every 'fueleconomy.gov' field plus prices,",
  "#' driving range and match evidence. A model can have several IDs for different",
  "#' engines, transmissions, wheel sizes or other configurations.",
  "#'",
  "#' EPA's own fields keep the codes EPA uses for missing values, usually 0 or -1.",
  "#' Added fields are `NA` instead. `attr(vehicles, \"ovs_version\")` gives the data",
  "#' version. Use [ovs_data()] to load a different one.",
  "#'",
  rows("vehicles"), shared,
  "#' @seealso [trims]",
  "#' @examples",
  "#' library(dplyr)",
  "#'",
  "#' vehicles |>",
  "#'   filter(year == 2025, make == \"Kia\", powertrain == \"bev\") |>",
  "#'   select(id, model, all_electric_range_mi, msrp_min_usd, msrp_max_usd)",
  "\"vehicles\"",
  "",
  "#' Trims in the Open Vehicle Specs data",
  "#'",
  "#' One row per retail trim, with only what differs by trim. Join it to [vehicles]",
  "#' by `id`. The trims listed for a vehicle may be incomplete, and a vehicle with no",
  "#' trims here is unresolved, not trimless.",
  "#'",
  rows("trims"), shared,
  "#' @seealso [vehicles]",
  "#' @examples",
  "#' library(dplyr)",
  "#'",
  "#' # Add the vehicle to each trim",
  "#' trims |>",
  "#'   filter(id == 48666) |>",
  "#'   left_join(vehicles |> select(id, year, make, model), by = \"id\")",
  "\"trims\""
), "R/data.R")
message("Packaged data version ", version)
