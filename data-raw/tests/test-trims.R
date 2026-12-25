source("data-raw/code/enrich.R")
source("data-raw/code/quality.R")
source("data-raw/code/trims.R")

saved <- arrow::read_parquet("data-raw/output/vehicles.parquet")
public <- arrow::read_parquet("data-raw/output/trims.parquet")
carsheet <- arrow::read_parquet("data-raw/carsheet.parquet")
feed <- read_evcompare()$models
prices <- read_records("data-raw/manufacturer.csv")

test_that("the saved trims rebuild from the inputs and registry without new IDs", {
  registry <- read_registry()
  found <- find_trims(saved, carsheet, feed, prices)
  expect_identical(update_registry(found, registry), registry)
  expect_identical(add_ovs_ids(found, registry), public)
})

test_that("trims hold only their own values and join to one vehicle", {
  expect_named(public, c("ovs_id", "id", "trim", "msrp_usd", "horsepower", "curb_weight_lbs",
                         "battery_kwh", "sources"))
  expect_false(anyNA(public$ovs_id) || anyDuplicated(public$ovs_id) > 0)
  expect_false(anyDuplicated(transmute(public, id, key = name_key(trim))) > 0)
  expect_true(all(public$id %in% saved$id))
  expect_true(all(public$msrp_usd > 0))
  # The trim prices reproduce the bounds in the vehicle file.
  bounds <- public |>
    summarise(low = min(msrp_usd), high = max(msrp_usd), .by = id) |>
    inner_join(saved, join_by(id))
  expect_equal(bounds$low, bounds$msrp_min_usd)
  expect_equal(bounds$high, bounds$msrp_max_usd)
})

test_that("identified trims are listed and unresolved ones are left out", {
  kia <- filter(public, id == 48666)
  expect_equal(kia$trim, c("EX", "SX Touring"))
  expect_equal(kia$msrp_usd, c(34490, 40790))
  # One known trim is useful in its own file.
  expect_equal(filter(public, id == 47809)$msrp_usd, 64500)
  # Two AMG GTs share the Base coupe, so neither ID can claim it.
  expect_false(any(c(43518, 43521) %in% public$id))
  # EV Compare's EX30 Single Motor was not sold in the US for 2025.
  expect_false(any(c(48449, 48450) %in% public$id))
})

test_that("labels drop the model and drive but keep a name", {
  expect_equal(
    trim_label(c("EX90 Twin Motor, Plus", "Select SR RWD", "Taycan", "AWD", "GT (AWD) Plus"),
               c("EX90", "Mustang Mach-E", "Taycan", "Leaf", "GT+")),
    c("Twin Motor, Plus", "Select SR", "Base", "AWD", "GT (AWD) Plus")
  )
})

test_that("two sources for one trim share a row and siblings keep their own values", {
  vehicle <- filter(saved, id == 48666) |> mutate(carsheet_ids = "a|b")
  cars <- carsheet[1:2, ] |>
    mutate(carsheet_id = c("a", "b"), trim = c("ex", "Other"), msrp = c(1, 2),
           horsepower = c(180, 200), curb_weight_lbs = c(3500, 3600))
  found <- find_trims(vehicle, cars, feed, prices)
  expect_equal(found$trim, c("EX", "SX Touring"))
  expect_equal(found$sources, c("manufacturer|carsheet", "manufacturer"))
  expect_equal(found$msrp_usd, c(34490, 40790))
  expect_equal(found$horsepower, c(180, NA))
})

rows <- tibble(id = c(2L, 2L, 3L), trim = c("EX", "SX Touring", "Base"))
registry <- update_registry(rows, read_registry()[0, ])

test_that("order, spelling, prices and new trims leave existing IDs unchanged", {
  expect_equal(registry$ovs_id, c("OVS-000001", "OVS-000002", "OVS-000003"))
  changed <- bind_rows(tibble(id = 1L, trim = "LT"), rows[3:1, ], tibble(id = 3L, trim = "GT")) |>
    mutate(trim = str_to_upper(trim))
  updated <- update_registry(changed, registry)
  expect_equal(updated[1:3, ], registry)
  expect_equal(updated$epa_id[4:5], c(1, 3))
  expect_equal(updated$ovs_id[4:5], c("OVS-000004", "OVS-000005"))
  expect_identical(update_registry(changed, updated), updated)
})

test_that("a trim that drops out keeps its ID and a possible rename needs review", {
  expect_identical(update_registry(rows[c(1, 3), ], registry), registry)
  expect_identical(update_registry(rows, registry), registry)
  renamed <- mutate(rows, trim = c("EX", "SX Prestige", "Base"))
  expect_error(update_registry(renamed, registry), "2/SX Touring")
  # Correcting the registry label keeps the ID.
  corrected <- mutate(registry, trim = renamed$trim)
  expect_identical(update_registry(renamed, corrected), corrected)
})

test_that("a reviewed split retires the old ID for good", {
  retired <- mutate(registry, retired = as.Date(c(NA, "2027-01-31", NA)))
  split <- tibble(id = c(2L, 2L, 2L, 3L), trim = c("EX", "SX 5-Seat", "SX 7-Seat", "Base"))
  updated <- update_registry(split, retired)
  expect_equal(updated$ovs_id[4:5], c("OVS-000004", "OVS-000005"))
  linked <- mutate(updated, successors = c(NA, "OVS-000004|OVS-000005", NA, NA, NA))
  expect_identical(update_registry(split, linked), linked)
  expect_error(update_registry(rows, linked), "2/SX Touring")
  expect_error(update_registry(split, mutate(linked, successors = "OVS-000009")))
  expect_error(update_registry(bind_rows(rows, rows[1, ]), registry))
})

test_that("the dictionary describes every column in both tables", {
  dictionary <- readr::read_csv("data-raw/dictionary.csv", show_col_types = FALSE)
  type <- function(data) unname(vapply(data, function(x) class(x)[1], character(1)))
  tables <- list(vehicles = saved, trims = public)
  for (table in names(tables)) {
    rows <- dictionary[dictionary$table == table, ]
    expect_equal(rows$variable, names(tables[[table]]), label = table)
    expect_equal(rows$type, type(tables[[table]]), label = table)
  }
  expect_false(anyNA(dictionary[c("description", "source")]))
})

test_that("the package holds the built tables and documents every column", {
  # A new build must be followed by data-raw/package-data.R.
  tables <- list(vehicles = saved, trims = public)
  dictionary <- readr::read_csv("data-raw/dictionary.csv", show_col_types = FALSE)
  help <- readLines("R/data.R")
  for (table in names(tables)) {
    packaged <- new.env()
    load(paste0("data/", table, ".rda"), packaged)
    expect_equal(packaged[[table]], as.data.frame(tables[[table]]), ignore_attr = TRUE, label = table)
    rows <- dictionary[dictionary$table == table, ]
    documented <- paste0("#' `", rows$variable, "` | ", dplyr::coalesce(rows$unit, ""), " | ",
                         rows$description, " | ", rows$source)
    expect_true(all(documented %in% help), label = table)
  }
})
