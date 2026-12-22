library(testthat)
source("code/sources.R")
source("code/enrich.R")

test_that("a listing belongs to one verified EPA configuration", {
  original <- tibble(id = 1:2, year = 2025, make = "A", model = "B")
  listing <- original[1, ] |> mutate(price = 40000)
  result <- add_records(original, listing)
  expect_equal(result$price, c(40000, NA))
  expect_error(add_records(original, bind_rows(listing, listing)))
  expect_error(add_records(original, mutate(listing, year = 2024)))
  expect_error(add_records(original, mutate(listing, make = "C")))
  expect_error(add_records(original, mutate(listing, model = "C")))
  expect_error(add_records(original, mutate(listing, id = 3L)))
})

source("code/harmonize.R")
test_that("reviewed PHEV names are specific to make, year and trim", {
  expect_equal(reviewed_phev("Chevrolet", "Volt", 2011, "Base"), "Volt")
  expect_equal(reviewed_phev("Ford", "Fusion Energi", 2013, "SE"), "Fusion Energi Plug-in Hybrid")
  expect_equal(reviewed_phev("Toyota", "Prius Prime", 2024, "SE"), "Prius Prime SE")
  expect_true(is.na(reviewed_phev("Honda", "Clarity", 2018, "Electric")))
  expect_true(is.na(reviewed_phev("Toyota", "Prius Prime", 2024, "Unknown")))
  expect_true(is.na(reviewed_phev("Chevrolet", "Volt", 2025, "Base")))
  expect_true(is.na(reviewed_phev("Other", "Volt", 2011, "Base")))
})

test_that("base prices never supply trim bounds and blended miles stay distinct", {
  out <- arrow::read_parquet("data/vehicles.parquet")
  one <- function(key) filter(out, id == key)
  expect_equal(one(48748)$listed_msrp_usd, 87900)
  expect_true(is.na(one(48748)$msrp_min_usd))
  expect_equal(one(48666)$msrp_source, "manufacturer")
  expect_equal(one(48666)$msrp_max_usd, 40790)
  expect_equal(one(48666)$afdc_base_msrp_usd, 34390)
  expect_equal(one(48666)$driveclean_msrp_usd, 34490)
  expect_equal(one(48666)$afdc_battery_kwh, 11.1)
  expect_equal(one(48652)$listed_msrp_source, "afdc")
  expect_equal(one(32484)$all_electric_range_mi, 6)
  expect_equal(one(32484)$charge_depleting_range_mi, 11)
  expect_equal(one(32484)$total_range_mi, 540)
  expect_equal(one(42983)$all_electric_range_mi, 47)
  expect_equal(one(42983)$charge_depleting_range_mi, 48)
  expect_equal(one(47501)$msrp_usd, 32975)
  expect_equal(one(47500)$msrp_min_usd, 36225)
  expect_equal(one(30980)$carsheet_match, "reviewed_phev")
  expect_equal(one(30980)$msrp_usd, 40280)
  expect_true(is.na(one(37131)$carsheet_match))
  expect_equal(one(49095)$msrp_min_usd, 50300)
  expect_equal(one(49095)$msrp_max_usd, 54300)
  expect_equal(one(48748)$all_electric_range_mi, 300)
  expect_true(is.na(one(48748)$charge_depleting_range_mi))
  expect_true(all(is.na(out$all_electric_range_mi[out$phevBlended &
    is.na(out$epa_listing_electric_mi) & out$powertrain == "phev"])))
})

test_that("the offline build reproduces the saved data", {
  raw <- read_epa("data-raw/vehicles.csv")
  cars <- arrow::read_parquet("data-raw/carsheet.parquet")
  ev <- jsonlite::read_json("data-raw/evcompare.json", simplifyVector = TRUE)
  rebuilt <- harmonize(raw, cars, ev$models) |> enrich()
  saved <- arrow::read_parquet("data/vehicles.parquet")
  expect_identical(names(rebuilt), names(saved))
  expect_true(all(vapply(names(saved), function(k) identical(saved[[k]], rebuilt[[k]]), logical(1))))
})

test_that("EV Compare extraction checks the feed and flattens source references", {
  row <- tibble(
    id = "one", make = "Example", model = "A", modelYear = 2025L,
    trim = "SE", drivetrain = "AWD", msrp = 42500,
    range = tibble(epaMiles = 300, source = "ref"),
    links = tibble(epaWindowSticker = "sticker"),
    battery = tibble(usableKwh = 70), charging = tibble(maxDcKw = 150)
  )
  feed <- list(generatedAt = "2025-01-01", license = "CC0-1.0", count = 1L, models = row)
  expect_equal(extract_evcompare(feed)$models$epaWindowSticker, "sticker")
  expect_error(extract_evcompare(modifyList(feed, list(count = 2L))))
  expect_error(extract_evcompare(modifyList(feed, list(license = "unknown"))))
})
