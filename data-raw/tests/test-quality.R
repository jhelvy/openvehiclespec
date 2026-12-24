source("data-raw/code/quality.R")

offers <- function(...) {
  sources <- c("manufacturer_min_usd", "manufacturer_max_usd", "evcompare_msrp_min_usd",
               "evcompare_msrp_max_usd", "carsheet_msrp_min_usd", "carsheet_msrp_max_usd",
               "epa_listing_min_usd", "epa_listing_max_usd", "driveclean_msrp_usd",
               "afdc_base_msrp_usd", "insideevs_base_msrp_usd", "cars_com_base_msrp_usd",
               "cargurus_base_msrp_usd")
  given <- tibble(...)
  given[setdiff(sources, names(given))] <- NA_real_
  given |> mutate(id = row_number(), year = 2025L, make = "Example", model = "One")
}

test_that("prices conflict only when intervals miss or starting prices differ", {
  prices <- offers(
    carsheet_msrp_min_usd = c(30, 30, 30, NA, NA, 30),
    carsheet_msrp_max_usd = c(40, 40, 40, NA, NA, 40),
    driveclean_msrp_usd = c(30, 35, 41, 30, 30, NA),
    insideevs_base_msrp_usd = c(NA, NA, NA, 30, 31, NA)
  )
  compared <- compare_prices(price_observations(prices)) |> arrange(id)
  # A lone observation is missing evidence. It cannot show agreement.
  expect_equal(compared$id, 1:5)
  expect_equal(compared$differs, c(FALSE, FALSE, TRUE, FALSE, TRUE))
  expect_equal(compared$observed_min_usd[3], 30)
  expect_equal(compared$observed_max_usd[3], 41)
})

test_that("an explanation clears a difference only while the observed prices match", {
  prices <- offers(evcompare_msrp_min_usd = c(41, 41), evcompare_msrp_max_usd = c(41, 41),
                   manufacturer_min_usd = c(40, 40), manufacturer_max_usd = c(40, 40))
  compared <- compare_prices(price_observations(prices))
  review <- tibble(
    id = 1L, year = 2025L, make = "Example", model = "One", observed_min_usd = 40,
    observed_max_usd = 41, explanation = "destination", note = "Includes delivery.",
    source_url = "https://example.com", reviewed_date = as.Date("2026-12-24")
  )
  check <- function(rows) review_prices(prices, compared, rows)
  expect_equal(arrange(check(review), id)$msrp_conflict, c(FALSE, TRUE))
  expect_error(check(mutate(review, observed_max_usd = 42)), "no longer match")
  expect_error(check(mutate(review, model = "Two")), "no longer match")
  expect_error(check(bind_rows(review, review)))
  expect_error(check(mutate(review, explanation = "other")))
  expect_error(check(mutate(review, note = " ")))
  expect_error(check(mutate(review, source_url = "missing")))
  expect_error(check(mutate(review, reviewed_date = as.Date(NA))))
})

test_that("the quality fields describe every selected price", {
  out <- arrow::read_parquet("data-raw/output/vehicles.parquet")
  priced <- !is.na(out$msrp_min_usd) | !is.na(out$listed_msrp_usd)
  for (field in c("match_method", "match_quality", "msrp_type", "msrp_n_sources", "manually_reviewed")) {
    expect_equal(!is.na(out[[field]]), priced, label = field)
  }
  expect_setequal(unique(out$match_method), c("epa_id", "curated", "crosswalk", "model",
                                              "base_rating", "drive_label", "trim", NA))
  expect_setequal(unique(out$match_quality), c("exact", "reviewed", "partial", "unconfirmed", NA))
  expect_equal(out$msrp_type == "starting", if_else(priced, is.na(out$msrp_min_usd), NA))
  expect_equal(out$msrp_type == "interval",
               if_else(priced, !is.na(out$msrp_min_usd) & is.na(out$msrp_usd), NA))
  expect_true(all(out$msrp_n_sources >= 1, na.rm = TRUE))
  # The scraped links need an ID-level record to count as reviewed.
  expect_false(any(out$manually_reviewed & out$match_method == "model" &
                     !out$id %in% read_price_review()$id, na.rm = TRUE))
})

test_that("known vehicles get the documented quality fields", {
  out <- arrow::read_parquet("data-raw/output/vehicles.parquet")
  one <- function(key) filter(out, id == key)
  expect_equal(one(47809)$msrp_type, "trim")
  expect_equal(one(37066)$msrp_type, "interval")
  expect_equal(one(48440)$msrp_type, "starting")
  expect_equal(one(36997)$match_method, "crosswalk")
  expect_equal(one(36997)$match_quality, "exact")
  expect_equal(one(33383)$match_method, "curated")
  expect_equal(one(48666)$msrp_n_sources, 3)
  # Delivery explains Lucid's gap, but not BMW's. A lone source proves neither.
  expect_false(one(48371)$msrp_conflict)
  expect_true(one(45133)$msrp_conflict)
  expect_true(is.na(one(33383)$msrp_conflict))
  # Electric-only miles above charge-depleting miles are withheld and flagged.
  review <- readr::read_csv("data-raw/epa-listings-review.csv", show_col_types = FALSE)
  withheld <- withheld_ranges(review)
  expect_length(withheld, 16)
  expect_setequal(filter(out, range_conflict)$id, withheld)
  expect_true(all(is.na(filter(out, id %in% withheld)$all_electric_range_mi)))
  # CarSheet confirms the Bentayga's charge-depleting miles. Nothing checks the 2016 e6.
  expect_false(one(43724)$range_conflict)
  expect_true(is.na(one(37800)$range_conflict))
  expect_false(one(47809)$range_conflict)
  expect_true(all(is.na(filter(out, is.na(electric_range_mi))$range_conflict)))
})
