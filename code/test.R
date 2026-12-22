# Run after code/build.R.
source("code/harmonize.R")
source("code/sources.R")
library(testthat)

# Equal efficiency alone must not mix body styles. A plug-in's gasoline
# range and a flex-fuel car's E85 range are not electric miles.
epa <- tibble(
  id = 1:6, year = 2024L, make = "Example",
  model = c("One 4Dr", "One 5Dr", "Two", "Three", "Four", "Five"),
  baseModel = c("One", "One", "Two", "Three", "Four", "Five"),
  drive = "Front-Wheel Drive", trany = "Automatic (A1)", comb08 = 35,
  city08 = 30, highway08 = 41, displ = 2, tCharger = NA_character_, sCharger = NA_character_,
  cylinders = c(4, 4, 4, 4, NA, 4),
  atvType = c(NA, NA, "Plug-in Hybrid", "FFV", "EV", NA),
  fuelType1 = if_else(id == 5, "Electricity", "Regular Gasoline"),
  fuelType2 = c(NA, NA, "Electricity", "E85", NA, NA),
  range = c(0, 0, 500, 400, 250, 0), rangeA = c(NA, NA, "32", "280", NA, NA),
  epa_listing_electric_mi = NA_real_
)
cars <- tibble(
  carsheet_id = letters[1:6], year = c(rep(2024L, 5), 2023L), make = "EXAMPLE",
  model = c("One", "One", "One", "Two", "Four", "Five"), trim = letters[1:6],
  body_style = c("Sedan", "Sedan", "Hatchback", "SUV", "SUV", "SUV"),
  num_doors = 4L, transmission = "automatic", drivetrain = "FWD",
  fuel_type = c("Gasoline", "Gasoline", "Gasoline", NA, "Electric", "Gasoline"),
  powertrain = c("cv", "cv", "cv", NA, "bev", "cv"), cylinders = "I4",
  msrp = c(20000, 22000, 21000, 35000, 40000, 24000),
  combined_fuel_economy_mpg = 35, horsepower = 170, curb_weight_lbs = 3700,
  city_fuel_economy_mpg = 30, highway_fuel_economy_mpg = 41,
  engine_aspiration = "Naturally Aspirated",
  electric_range_mi = c(NA, NA, NA, 32, 250, NA), range_mi = 450
)
link <- "https://www.fueleconomy.gov/feg/Find.do?action=sbs&id="
evs <- tibble(
  id = letters[1:4], modelYear = c(2024L, 2024L, 2024L, 2023L),
  make = "Example", trim = letters[1:4], msrp = c(41000, 42000, 1, 2),
  epaMiles = "250", usableKwh = 70, maxDcKw = 150, drivetrain = "FWD",
  epaWindowSticker = str_c(link, 5), source = str_c(link, c(5, 5, 6, 5))
)
x <- harmonize(epa, cars, evs)
stopifnot(
  identical(x$id, epa$id), x$carsheet_ids[1] == "a|b", x$carsheet_ids[2] == "c",
  is.na(x$msrp_usd[1]), x$msrp_usd[2] == 21000, x$carsheet_match[2] == "base_rating",
  x$electric_range_mi[3] == 32, is.na(x$electric_range_mi[4]),
  x$evcompare_n[5] == 2, x$msrp_min_usd[5] == 41000, x$msrp_max_usd[5] == 42000,
  x$msrp_source[5] == "evcompare", x$carsheet_n[6] == 0, is.na(x$msrp_usd[6]),
  inherits(try(harmonize(bind_rows(epa, epa[1, ]), cars, evs), silent = TRUE), "try-error")
)
epa$rangeA[3] <- NA_character_
stopifnot(harmonize(epa, cars, evs)$electric_range_source[3] == "carsheet")

test_that("PHEV trims must match an exact EPA distance when both sides report range", {
  configs <- x[c(3, 3, 3), ] |>
    mutate(id = 1:3, model = c("Two", "Two Plus", "Two Recharge"),
           epa_listing_electric_mi = c(26, 26, NA))
  trims <- cars[rep(4, 6), ] |>
    mutate(carsheet_id = letters[1:6], electric_range_mi = c(26, 27, 31, 32, 500, NA),
           powertrain = "phev")
  matched <- match_carsheet(configs, trims) |> arrange(id)
  # Only the direct model match can retain a trim with missing range.
  expect_equal(matched$carsheet_ids, c("a|d|f", "a|d", "d"))
  expect_equal(matched$carsheet_electric_mi, c(NA, NA, 32))
})

test_that("shared trims need exact MPG evidence on both sides before removal", {
  configs <- x[rep(1, 5), ] |>
    mutate(id = 1:5, model = "One", city08 = c(30, 31, 30, 30, 32),
           highway08 = c(41, 41, 42, 41, 41))
  trims <- cars[rep(1, 5), ] |>
    mutate(carsheet_id = letters[1:5], city_fuel_economy_mpg = c(30, 31, 30, NA, 29),
           highway_fuel_economy_mpg = c(41, 41, 42, 41, 41))
  # IDs 1 and 4 tie. ID 5 has no exact trim. Trims d and e lack an exact home.
  matched <- match_carsheet(configs, trims) |> arrange(id)
  expect_equal(matched$carsheet_ids, c("a|d|e", "b|d|e", "c|d|e", "a|d|e", "a|b|c|d|e"))

  flex <- match_carsheet(
    mutate(configs, powertrain = "flex"), mutate(trims, fuel_type = "Flex Fuel")
  )
  expect_equal(flex$carsheet_n, rep(5L, 5))

  # A contradictory engine label cannot justify dropping another candidate.
  configs$tCharger[2] <- "T"
  trims$trim[3] <- "3.0L"
  expect_equal(match_carsheet(configs, trims)$carsheet_n, rep(5L, 5))
})

raw <- read_epa("data-raw/vehicles.csv")
out <- arrow::read_parquet("data/vehicles.parquet")
test_that("Durango R/T, Hellcat and 392 trims stay with their own engines", {
  durango <- out |> filter(id %in% 47425:47427) |> arrange(id)
  expect_equal(durango$carsheet_n, c(3, 3, 3))
  expect_equal(durango$carsheet_horsepower, c(360, 710, 475))
  expect_equal(durango$msrp_min_usd, c(53270, 95995, 74995))
  expect_equal(durango$msrp_max_usd, c(59770, 107200, 86200))
})
stopifnot(
  all(vapply(names(raw), function(key) identical(raw[[key]], out[[key]]), logical(1))),
  all(is.na(out$msrp_usd) | out$msrp_min_usd == out$msrp_max_usd),
  all(out$msrp_min_usd <= out$msrp_max_usd, na.rm = TRUE),
  all(is.na(out$msrp_source) == is.na(out$msrp_min_usd)),
  all(is.na(out$electric_range_mi) | out$powertrain %in% c("bev", "phev")),
  all(out$electric_range_mi > 0, na.rm = TRUE),
  all(out$evcompare_n == 0 | out$powertrain == "bev")
)
message("Passed matching and Parquet checks.")
source("code/test-enrichment.R")
source("code/test-listings.R")
