library(testthat)
source("data-raw/code/listings.R")

prius <- tibble(
  id = 32484L, year = 2012L, make = "Toyota", model = "Prius Plug-in Hybrid",
  powertrain = "phev", range = 540, rangeA = "11", modifiedOn = "v1", comb08 = 50
)
page <- paste(
  "<h2>2012 Toyota Prius Plug-in Hybrid <a>Delete vehicle</a></h2>",
  "<p>MSRP: $32,000 - $39,525</p><h3>EPA Fuel Economy</h3>",
  "Combined: 95 mpge<br>Combined: 50 mpg",
  "<p>Blended Gasoline/Electric Range: 11 miles</p>",
  "<p>Electric Range: 0&ndash;6 miles</p><p>Total Range: 540 miles</p>"
)
other <- sub("2012 Toyota", "2013 Toyota", page)
saved <- readr::read_csv("data-raw/epa-listings.csv", show_col_types = FALSE)
empty <- saved[0, ]

test_that("only the exact EPA section supplies prices and electric-only miles", {
  parsed <- parse_listing(paste(other, page), prius)
  expect_equal(parsed, as_tibble(filter(saved, id == 32484)))
  single <- sub(" - \\$39,525", "", page)
  expect_equal(parse_listing(single, prius)$epa_listing_max_usd, 32000)
  bare <- sub("<p>MSRP: .*?</p>", "", page)
  zero <- sub("6 miles", "0 miles", bare)
  row <- parse_listing(paste(zero, other), prius)
  expect_true(is.na(row$epa_listing_min_usd))
  expect_equal(row$epa_listing_electric_mi, 0)
  expect_true(is.na(parse_listing(sub("6 miles", "12 miles", page), prius)$epa_listing_electric_mi))
  gas <- mutate(prius, powertrain = "gasoline")
  expect_true(is.na(parse_listing(bare, gas)$epa_listing_electric_mi))
  expect_error(parse_listing(other, prius))
  expect_error(parse_listing(paste(page, page), prius))
  expect_error(parse_listing(sub("Toyota", "Honda", page), prius))
  expect_error(parse_listing(sub("Prius", "Prius Prime", page), prius))
  expect_error(parse_listing(sub("39,525", "20,000", page), prius))
  expect_error(parse_listing(sub("39,525", "TBD", page), prius))
  expect_error(parse_listing(sub("540 miles", "550 miles", page), prius))
  expect_error(parse_listing(sub("11 miles", "15 miles", page), prius))
  expect_error(parse_listing(sub("50 mpg", "49 mpg", page), prius))
  expect_error(parse_listing(sub("50 mpg", "50 mpge", page), prius))
  expect_error(parse_listing(sub("6 miles", "unknown", page), prius))
  missing <- sub("<p>Electric Range: .*?</p>", "", page)
  expect_true(is.na(parse_listing(missing, prius)$epa_listing_electric_mi))
})

test_that("BEV listings require the archived MPGe and all-electric range", {
  mini <- tibble(
    id = 42508L, year = 2020L, make = "MINI", model = "Cooper SE Hardtop 2 door",
    powertrain = "bev", comb08 = 108, range = 110
  )
  listing <- paste(
    "<h2>2020 MINI Cooper SE Hardtop 2 door <a>Delete vehicle</a></h2>",
    "<p>MSRP: $29,900</p><h3>EPA Fuel Economy</h3>",
    "Combined: 108 mpge* (31 kWh/100 miles)",
    "<p>All-Electric Range: 110 miles</p>"
  )
  parsed <- parse_listing(paste(page, listing), mini)
  expect_equal(parsed$epa_listing_min_usd, 29900)
  expect_true(is.na(parsed$epa_listing_electric_mi))
  expect_error(parse_listing(sub("108 mpge", "108 mpg", listing), mini))
  expect_error(parse_listing(sub("108 mpge", "109 mpge", listing), mini))
  expect_error(parse_listing(sub("110 miles", "111 miles", listing), mini))
  expect_error(parse_listing(sub("All-Electric", "Total", listing), mini))
  expect_error(parse_listing(paste(listing, "All-Electric Range: 111 miles"), mini))
})

test_that("cache skips unchanged IDs, retries failures and preserves previous evidence", {
  cache <- tempfile()
  path <- tempfile(fileext = ".csv")
  readr::write_csv(empty, path)
  calls <- 0L
  fetch <- function(url) {
    calls <<- calls + 1L
    page
  }
  run <- function(v = prius, get = fetch) collect_listings(v, path, cache, get)
  expect_equal(run()$status, "saved")
  entry <- jsonlite::read_json(file.path(cache, "32484.json"))
  expect_equal(entry$id, prius$id)
  expect_equal(entry$html, page)
  expect_equal(entry$retrieved, as.character(Sys.Date()))
  expect_equal(run()$status, "cached")
  expect_equal(calls, 1L)
  original <- readLines(path)
  revised <- mutate(prius, modifiedOn = "v2")
  expect_equal(run(revised, function(url) "<h1>Maintenance</h1>")$status, "failed")
  expect_equal(run(revised, function(url) stop("offline"))$status, "failed")
  expect_equal(run(revised, function(url) sub("32,000", "33,000", page))$status, "review")
  expect_equal(run(revised, function(url) sub("MSRP: .*?</p>", "", page))$status, "review")
  expect_identical(readLines(path), original)
  expect_equal(run()$status, "cached")
  expect_equal(run(revised)$status, "saved")
  expect_equal(calls, 2L)
  expect_equal(run(revised)$status, "cached")
  gas <- mutate(prius, id = 999L, powertrain = "gasoline")
  blank <- function(url) sub("MSRP: .*?</p>", "", page)
  expect_equal(run(gas, blank)$status, "no_fields")
  expect_equal(run(gas)$status, "cached")
  expect_identical(readLines(path), original)
  expect_equal(run(mutate(prius, id = 2L), function(url) sub("6 miles", "12 miles", page))$detail,
               "Withheld electric-only range above charge-depleting range")
})

test_that("the HTTP client requests the EPA ID and stops after repeated failures", {
  cache <- tempfile()
  path <- tempfile(fileext = ".csv")
  readr::write_csv(empty, path)
  httr2::with_mocked_responses(function(req) {
    expect_equal(req$url, "https://www.fueleconomy.gov/m/m.do?action=vehicles&id=32484")
    httr2::response(body = charToRaw(page), headers = list("Content-Type" = "text/html; charset=UTF-8"))
  }, {
    expect_equal(collect_listings(prius, path, cache)$status, "saved")
  })
  batch <- bind_rows(prius, prius[rep(1, 5), ] |> mutate(id = 1:5))
  offline <- function(url) stop("offline")
  expect_equal(collect_listings(batch, path, cache, offline)$status, c("cached", rep("failed", 3)))
  expect_equal(collect_listings(batch, path, cache, offline, 1)$status, c("cached", "failed"))
})

test_that("the reviewed sources and published values resolve to the intended configurations", {
  review <- readr::read_csv("data-raw/epa-listings-review.csv", show_col_types = FALSE)
  pilot <- filter(review, batch == "pilot")
  expect_equal(n_distinct(pilot$id), 84)
  expect_true(all(str_detect(review$source_url, paste0("&id=", review$id, "(&|$)"))))
  out <- arrow::read_parquet("data-raw/output/vehicles.parquet")
  expect_setequal(listing_targets(out, "pilot")$id, pilot$id)
  bev <- filter(review, batch == "bev-review")
  targets <- listing_targets(out, "bev-review")
  expect_equal(n_distinct(bev$id), 553)
  expect_setequal(targets$id, bev$id)
  expect_true(all(targets$powertrain == "bev" & targets$year >= 2010))
  expect_true(all(is.na(targets$epa_listing_electric_mi)))
  expect_equal(filter(targets, id == 42508)$msrp_usd, 29900)
  expect_equal(filter(targets, id == 35994)$msrp_usd, 79900)
  leaf <- filter(targets, id %in% c(37066, 37067))
  expect_equal(sort(leaf$all_electric_range_mi), c(84, 107))
  expect_equal(leaf$msrp_min_usd, c(29010, 29010))
  expect_equal(leaf$msrp_max_usd, c(36790, 36790))
  expect_true(all(is.na(leaf$msrp_usd)))
  expect_true(all(listing_targets(out, "plugins")$powertrain %in% c("phev", "bev")))
  expect_true(all(listing_targets(out, "all")$year >= 2010))
  expect_error(listing_targets(out, "unknown"))
  expect_equal(filter(out, id == 35600)$all_electric_range_mi, 0)
  expect_equal(filter(out, id == 34789)$msrp_usd, 99000)
  expect_equal(filter(out, id == 37130)$msrp_max_usd, 46800)
  expect_equal(filter(out, id == 37130)$all_electric_range_mi, 17)
  expect_equal(filter(out, id == 43912)$msrp_min_usd, 32650)
  expect_true(is.na(filter(out, id == 43912)$all_electric_range_mi))
})
