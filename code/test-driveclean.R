library(testthat)
source("code/driveclean.R")

dc_card <- function(model, price = "$75,900", ratings = "85 City / 72 Hwy / 79 Comb") {
  field <- function(name, value) {
    sprintf('<div class="views-field views-field-field-%s"><div class="field-content">%s</div></div>',
            name, value)
  }
  paste0('<div class="views-col col-1">', field("model", paste0(model, "\n")),
         if (!is.na(price)) field("msrp", price),
         field("electric-range", "\n258  miles\n"), field("combe", ratings), "</div>")
}
dc_page <- function(...) {
  paste0('<script type="application/json" data-drupal-selector="drupal-settings-json">',
         '{"path":{"currentQuery":{"fuel":"34978","make":"Rivian","model":"R1S Max","year":"2025"}}}',
         "</script><h1>2025 Rivian R1S Max</h1>", ...)
}

test_that("a saved page supplies names, prices, ratings and its own address", {
  rows <- read_driveclean(dc_page(dc_card("R1S Dual (20in)"), dc_card("R1S Tri &amp; Co", NA)))
  expect_equal(rows$model, c("R1S Dual (20in)", "R1S Tri & Co"))
  expect_equal(unique(rows$make), "Rivian")
  expect_equal(unique(rows$year), 2025L)
  expect_equal(rows$driveclean_msrp_usd, c(75900, NA))
  expect_equal(rows$range[1], 258)
  expect_equal(unlist(rows[1, c("city08", "highway08", "comb08")], use.names = FALSE), c(85, 72, 79))
  expect_equal(rows$driveclean_url[1], paste0(
    "https://driveclean.ca.gov/vehicle-specs-trims?make=Rivian&model=R1S%20Max&year=2025&fuel=34978"
  ))
  expect_error(read_driveclean("<h1>Explore Vehicles</h1>"), "Specs & Trims")
  expect_error(read_driveclean(dc_page()), "Specs & Trims")
})

test_that("a price needs the exact name, range and ratings of one EPA vehicle", {
  epa <- tibble(
    id = 1:7, year = 2025L, make = "Rivian",
    model = c("A  Max", "B", "C", "D", "E", "E", "F"), range = 258, city08 = 85, highway08 = 72,
    comb08 = c(79, 79, 80, 79, 79, 79, 79)
  )
  page <- dc_page(dc_card("A Max"), dc_card("B"), dc_card("C"), dc_card("D", NA), dc_card("E"),
                  dc_card("F", ratings = "31 Comb"), dc_card("G"))
  saved <- tibble(id = 2L, driveclean_msrp_usd = 70000)
  rows <- match_driveclean(read_driveclean(page), epa, saved)
  status <- function(name) rows$status[rows$driveclean_model == name]
  expect_equal(status("A Max"), "new")
  expect_equal(rows$model[1], "A  Max")
  expect_equal(status("B"), "changed")
  expect_equal(status("C"), "ratings_differ")
  expect_equal(status("D"), "no_price")
  expect_equal(status("E"), rep("ambiguous", 2))
  expect_equal(status("F"), "check")
  expect_equal(status("G"), "not_in_epa")
  same <- match_driveclean(read_driveclean(page), epa, mutate(saved, driveclean_msrp_usd = 75900))
  expect_equal(same$status[same$driveclean_model == "B"], "same")
})

test_that("ratings separate EPA vehicles that share a name", {
  epa <- tibble(id = 1:2, year = 2025L, make = "Rivian", model = "A", range = c(258, 300),
                city08 = 85, highway08 = 72, comb08 = 79)
  rows <- match_driveclean(read_driveclean(dc_page(dc_card("A"))), epa,
                           tibble(id = integer(), driveclean_msrp_usd = numeric()))
  expect_equal(rows$id, 1L)
  expect_equal(rows$status, "new")
})

test_that("prices rejected in earlier reviews are never added back", {
  epa <- tibble(id = 48308L, year = 2025L, make = "Rivian", model = "A", range = 258,
                city08 = 85, highway08 = 72, comb08 = 79)
  saved <- readr::read_csv("data-raw/driveclean.csv", show_col_types = FALSE)
  rows <- match_driveclean(read_driveclean(dc_page(dc_card("A"))), epa, saved)
  expect_equal(rows$status, "excluded")
  expect_false(any(driveclean_excluded %in% saved$id))
})
