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
test_that("the saved CarSheet IDs reflect every active review", {
  out <- arrow::read_parquet("data/vehicles.parquet")
  cars <- arrow::read_parquet("data-raw/carsheet.parquet", col_select = "carsheet_id")
  links <- active_links(read_crosswalk(), out, cars)
  ids <- out$carsheet_ids[match(links$id, out$id)]
  present <- mapply(function(id, trims) id %in% trims, links$carsheet_id,
                    str_split(ids, fixed("|")), USE.NAMES = FALSE)
  expect_equal(present, links$decision == "include")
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

test_that("PHEV listings identify trims before CarSheet prices are combined", {
  out <- arrow::read_parquet("data/vehicles.parquet")
  bmw <- filter(out, id == 42647)
  expect_equal(bmw$msrp_usd, 95900)
  expect_equal(bmw$msrp_source, "carsheet")
  expect_equal(bmw$carsheet_electric_mi, 16)
  expect_equal(bmw$electric_range_mi, 17)

  versions <- out |> filter(id %in% c(44268, 45200)) |> arrange(id)
  expect_equal(versions$carsheet_electric_mi, c(18, 35))
  expect_equal(versions$msrp_max_usd, c(69500, 70000))

  xc60 <- filter(out, id == 46629)
  expect_equal(xc60$carsheet_n, 6)
  expect_match(xc60$carsheet_ids, "62ed448753dfd5a03b8fa483")
  expect_equal(xc60$msrp_min_usd, 57200)
  expect_equal(xc60$msrp_max_usd, 74150)
  expect_equal(xc60$epa_listing_max_usd, 66950)
  expect_true(is.na(xc60$msrp_usd))
  expect_true(is.na(xc60$carsheet_electric_mi))
  expect_equal(xc60$all_electric_range_mi, 35)
  expect_equal(xc60$charge_depleting_range_mi, 36)
  expect_equal(xc60$total_range_mi, 560)

  reviewed <- out |> filter(id %in% c(32484, 39782, 41183, 42480, 42983)) |> arrange(id)
  expect_equal(reviewed$carsheet_n, rep(2, 5))
  expect_equal(reviewed$carsheet_electric_mi, c(6, rep(47, 4)))
  expect_equal(reviewed$all_electric_range_mi, reviewed$carsheet_electric_mi)
  expect_equal(reviewed$charge_depleting_range_mi, c(11, rep(48, 4)))
})

test_that("the offline build reproduces the saved data", {
  raw <- read_epa("data-raw/vehicles.csv")
  cars <- arrow::read_parquet("data-raw/carsheet.parquet")
  ev <- jsonlite::read_json("data-raw/evcompare.json", simplifyVector = TRUE)
  rebuilt <- raw |> add_listings() |> harmonize(cars, ev$models, read_crosswalk()) |> enrich()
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
