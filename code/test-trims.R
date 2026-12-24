source("code/enrich.R")
source("code/quality.R")
source("code/trims.R")

saved <- arrow::read_parquet("data/vehicles.parquet")
carsheet <- arrow::read_parquet("data-raw/carsheet.parquet")
feed <- jsonlite::read_json("data-raw/evcompare.json", simplifyVector = TRUE)$models
prices <- read_records("data-raw/manufacturer.csv")
trims <- find_trims(saved, carsheet, feed, prices)
no_ids <- empty_registry()
first_date <- as.Date("2026-12-24")
later <- as.Date("2027-01-31")

test_that("the Kia splits, an unresolved vehicle does not, and shared trims stay one row", {
  kia <- filter(trims, id == 48666)
  expect_equal(kia$trim, c("EX", "SX Touring"))
  expect_equal(kia$trim_msrp_usd, c(34490, 40790))
  # Two AMG GTs share the Base coupe, so neither ID can claim it.
  expect_false(any(c(43518, 43521) %in% trims$id))
  # A single known trim does not show that other trims are absent.
  expect_false(47809 %in% trims$id)
  expect_true(all(count(trims, id)$n > 1))
  expect_false(anyDuplicated(transmute(trims, id, key = name_key(trim))) > 0)
})

test_that("two sources for one trim share a row and siblings keep their own values", {
  vehicle <- filter(saved, id == 48666) |> mutate(carsheet_ids = "a|b")
  cars <- carsheet[1:2, ] |>
    mutate(carsheet_id = c("a", "b"), trim = c("ex", "Other"), msrp = c(1, 2),
           horsepower = c(180, 200), curb_weight_lbs = c(3500, 3600))
  found <- find_trims(vehicle, cars, feed, prices)
  expect_equal(found$trim, c("EX", "SX Touring"))
  expect_equal(found$trim_sources, c("manufacturer|carsheet", "manufacturer"))
  expect_equal(found$trim_msrp_usd, c(34490, 40790))
  expect_equal(found$trim_horsepower, c(180, NA))
})

test_that("every EPA record survives and the EPA view can be recovered", {
  result <- split_trims(saved, trims, no_ids, first_date)
  rows <- result$rows
  expect_false(anyNA(rows$ovs_id) || anyDuplicated(rows$ovs_id) > 0)
  expect_equal(nrow(rows), nrow(saved) - n_distinct(trims$id) + nrow(trims))
  expect_equal(unique(rows$id), saved$id)
  expect_identical(epa_view(rows), saved)
  expect_equal(rows$row_scope == "trim", !is.na(rows$trim))
  expect_true(all(rows$id[rows$row_scope == "trim"] %in% trims$id))
})

rows <- tibble(id = c(1L, 2L, 2L), trim = c(NA, "EX", "SX Touring"))
registry <- update_registry(rows, no_ids, first_date)

test_that("order, spelling, prices and new vehicles leave existing IDs unchanged", {
  expect_equal(registry$ovs_id, c("OVS-000001", "OVS-000002", "OVS-000003"))
  changed <- bind_rows(tibble(id = 0L, trim = NA), rows[3:1, ]) |>
    mutate(trim = str_to_upper(trim))
  updated <- update_registry(changed, registry, later)
  expect_equal(updated[1:3, ], registry)
  expect_equal(updated$ovs_id[4], "OVS-000004")
  expect_identical(update_registry(changed, updated, later), updated)
})

test_that("splits, merges and removals retire IDs without recycling them", {
  split <- update_registry(tibble(id = c(1L, 1L, 2L, 2L), trim = c("A", "B", "EX", "SX Touring")),
                           registry, later)
  expect_equal(split$successors[1], "OVS-000004|OVS-000005")
  expect_equal(split$retired[1], later)
  merged <- update_registry(tibble(id = 1:2, trim = NA_character_), split, later + 1)
  expect_equal(merged$successors[merged$ovs_id == "OVS-000004"], "OVS-000006")
  expect_equal(merged$successors[merged$ovs_id == "OVS-000002"], "OVS-000007")
  expect_equal(merged$successors[1], "OVS-000004|OVS-000005")
  removed <- update_registry(rows[1, ], registry, later)
  expect_equal(removed$retired, as.Date(c(NA, later, later)))
  expect_true(all(is.na(removed$successors)))
  expect_false(anyDuplicated(merged$ovs_id) > 0)
})

test_that("a renamed or missing sibling trim needs review", {
  renamed <- mutate(rows, trim = c(NA, "EX", "SX Prestige"))
  expect_error(update_registry(renamed, registry, later), "2/SX Touring")
  expect_error(update_registry(rows[1:2, ], registry, later), "need review")
  # Correcting the registry label keeps the ID.
  corrected <- mutate(registry, trim = c(NA, "EX", "SX Prestige"))
  expect_identical(update_registry(renamed, corrected, later), corrected)
  expect_error(update_registry(bind_rows(rows, rows[2, ]), registry, later))
})
