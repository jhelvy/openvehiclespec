# Run after data-raw/code/build.R.
source("data-raw/code/harmonize.R")
source("data-raw/code/sources.R")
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
none <- read_crosswalk()[0, ]
x <- harmonize(epa, cars, evs, none)
stopifnot(
  identical(x$id, epa$id), x$carsheet_ids[1] == "a|b", x$carsheet_ids[2] == "c",
  is.na(x$msrp_usd[1]), x$msrp_usd[2] == 21000, x$carsheet_match[2] == "base_rating",
  x$electric_range_mi[3] == 32, is.na(x$electric_range_mi[4]),
  x$evcompare_n[5] == 2, x$msrp_min_usd[5] == 41000, x$msrp_max_usd[5] == 42000,
  x$msrp_source[5] == "evcompare", x$carsheet_n[6] == 0, is.na(x$msrp_usd[6]),
  inherits(try(harmonize(bind_rows(epa, epa[1, ]), cars, evs, none), silent = TRUE), "try-error")
)
epa$rangeA[3] <- NA_character_
stopifnot(harmonize(epa, cars, evs, none)$electric_range_source[3] == "carsheet")

review <- tibble(
  epa_id = 3L, source = "carsheet", source_id = "d", decision = "include",
  reason = "The trim identifies the plug-in.", reference_url = str_c(link, 3),
  reviewed_date = as.Date("2026-12-22")
)

test_that("a reviewed link can align a name and missing PHEV label only for its pair", {
  configs <- x[c(3, 3), ] |> mutate(id = 3:4)
  trims <- cars[c(4, 4), ] |>
    mutate(carsheet_id = c("d", "other"), model = "Two Plus", electric_range_mi = NA_real_)
  matched <- match_carsheet(configs, trims, review)
  expect_equal(matched$id, 3)
  expect_equal(matched$carsheet_ids, "d")
  expect_equal(matched$carsheet_match, "reviewed_phev")
  expect_error(match_carsheet(configs, mutate(trims, year = 2023L), review), "incompatible")
  expect_error(match_carsheet(configs, mutate(trims, make = "Other"), review), "incompatible")
  expect_error(match_carsheet(configs, mutate(trims, powertrain = "bev"), review), "incompatible")
  expect_error(match_carsheet(configs, mutate(trims, electric_range_mi = 31), review), "incompatible")
})

test_that("a longer CarSheet model takes the place of the base model", {
  configs <- x[3, ] |> mutate(model = "Two Plus Long Range")
  trims <- cars[c(4, 4), ] |> mutate(carsheet_id = c("base", "longer"), model = c("Two", "Two Plus"))
  expect_equal(match_carsheet(configs, trims[1, ], none)$carsheet_ids, "base")
  expect_equal(match_carsheet(configs, trims, none)$carsheet_ids, "longer")
  # Whole words only, so a "Two P" is no Two Plus.
  trims$model[2] <- "Two P"
  expect_equal(match_carsheet(configs, trims, none)$carsheet_ids, "base")
})

test_that("a 4WD and AWD label difference needs the same ratings", {
  configs <- x[c(1, 1), ] |> mutate(id = 8:9, drivetrain = c("4WD", "AWD"), city08 = 30, highway08 = 41)
  trims <- cars[1, ] |> mutate(drivetrain = "AWD")
  matched <- match_carsheet(configs[1, ], trims, none)
  expect_equal(matched$carsheet_match, "drive_label")
  expect_equal(nrow(match_carsheet(configs[1, ], mutate(trims, city_fuel_economy_mpg = 29), none)), 0)
  badge <- mutate(configs[1, ], model = "One 350")
  expect_equal(nrow(match_carsheet(badge, mutate(trims, trim = "400"), none)), 0)
  expect_equal(nrow(match_carsheet(badge, mutate(trims, trim = "350"), none)), 1)
  porsche <- mutate(configs[1, ], make = "Porsche")
  expect_equal(nrow(match_carsheet(porsche, mutate(trims, make = "Porsche"), none)), 0)
  # A trim with the right label elsewhere is not used twice.
  expect_equal(match_carsheet(configs, trims, none)$id, 9)
})

test_that("a GM trim that names another truck series is not a match", {
  configs <- x[3, ] |> mutate(make = "GMC", model = "Two 1500 AWD")
  trims <- cars[rep(4, 3), ] |>
    mutate(carsheet_id = c("a", "b", "c"), make = "GMC", trim = c("SLE 1500", "SLE 2500", "SLT"))
  expect_equal(match_carsheet(configs, trims, none)$carsheet_ids, "a|c")
  configs$model <- "Two 1500/2500 AWD"
  expect_equal(match_carsheet(configs, trims, none)$carsheet_ids, "a|b|c")
})

test_that("the most recent review overrides automatic matching only for that pair", {
  configs <- x[c(3, 3), ] |> mutate(id = 3:4)
  exclude <- mutate(review, decision = "exclude", reviewed_date = reviewed_date + 1)
  history <- bind_rows(exclude, review)
  expect_equal(match_carsheet(configs, cars, history)$id, 4)
  configs$model <- "Two Plus"
  expect_equal(match_carsheet(configs, cars, history)$id, 4)
  history <- bind_rows(history, mutate(review, reviewed_date = reviewed_date + 2))
  matched <- match_carsheet(configs, cars, history) |> arrange(id)
  expect_equal(matched$carsheet_match, c("reviewed_phev", "base_rating"))
  expect_equal(matched$carsheet_n, c(1, 1))
})

test_that("invalid or conflicting reviews stop the build", {
  check <- function(rows) match_carsheet(x, cars, rows)
  expect_error(check(bind_rows(review, mutate(review, decision = "exclude"))), "Duplicate")
  expect_error(check(mutate(review, source = "unknown")), "source")
  expect_error(check(mutate(review, source_id = "missing")), "source_id")
  expect_error(check(mutate(review, epa_id = 99L)), "epa_id")
  expect_error(check(mutate(review, decision = "maybe")), "decision")
  expect_error(check(mutate(review, reason = " ")), "reason")
  expect_error(check(mutate(review, reference_url = "missing")), "reference_url")
  expect_error(check(mutate(review, reviewed_date = as.Date(NA))), "reviewed_date")
})

test_that("PHEV trims must match an exact EPA distance when both sides report range", {
  configs <- x[c(3, 3, 3), ] |>
    mutate(id = 1:3, model = c("Two", "Two Plus", "Two Recharge"),
           epa_listing_electric_mi = c(26, 26, NA))
  trims <- cars[rep(4, 6), ] |>
    mutate(carsheet_id = letters[1:6], electric_range_mi = c(26, 27, 31, 32, 500, NA),
           powertrain = "phev")
  matched <- match_carsheet(configs, trims, none) |> arrange(id)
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
  matched <- match_carsheet(configs, trims, none) |> arrange(id)
  expect_equal(matched$carsheet_ids, c("a|d|e", "b|d|e", "c|d|e", "a|d|e", "a|b|c|d|e"))

  # Keep an explicit inclusion even when another ID has a better MPG match.
  keep <- mutate(review, epa_id = 1L, source_id = "b")
  first_id <- match_carsheet(configs, trims, keep) |> filter(id == 1)
  expect_equal(first_id$carsheet_ids, "a|b|d|e")
  expect_equal(first_id$carsheet_match, "reviewed")

  flex <- match_carsheet(
    mutate(configs, powertrain = "flex"), mutate(trims, fuel_type = "Flex Fuel"), none
  )
  expect_equal(flex$carsheet_n, rep(5L, 5))

  # A contradictory engine label cannot justify dropping another candidate.
  configs$tCharger[2] <- "T"
  trims$trim[3] <- "3.0L"
  expect_equal(match_carsheet(configs, trims, none)$carsheet_n, rep(5L, 5))
})

test_that("Rivian trim prices require the right pack, motors, performance and wheels", {
  expect_equal(rivian_trim(c(2025L, 2025L), 1:2, "Large", c(FALSE, FALSE)),
               c(NA, "Adventure Dual Large"))
  configs <- epa[rep(5, 8), ] |>
    mutate(
      id = 1:8, make = "Rivian", baseModel = "R1T", range = 352,
      drive = "Part-time 4-Wheel Drive",
      model = c("R1T Dual Large (21in)", "R1T Dual Large (22in)",
                "R1T Performance Dual Large (21in)", "R1T Dual Max (21in)",
                "R1T Quad Large (21in)", "R1T Dual Large Plus (21in)",
                "R1T Dual Large (21in)", "R1T Dual Large (21in)")
    )
  configs$range[c(2, 7)] <- 341
  configs$drive[8] <- "Rear-Wheel Drive"
  trims <- cars[rep(5, 3), ] |>
    mutate(carsheet_id = letters[1:3], make = "Rivian", model = "R1T",
           drivetrain = "AWD", electric_range_mi = 352, msrp = c(79000, 84000, 89000),
           trim = c("Adventure w/Dual-Motor, Large Pack",
                    "Adventure w/Performance Dual-Motor, Large Pack",
                    "Adventure w/Dual-Motor, Max Pack"))
  # Include the example BEV so the EV Compare fixture still has a match.
  run <- function(rows) {
    inputs <- bind_rows(configs, mutate(epa[5, ], id = 9L))
    refs <- mutate(evs, epaWindowSticker = str_c(link, 9), source = str_c(link, 9))
    harmonize(inputs, trims, refs, rows) |> filter(id != 9L)
  }
  result <- run(none)
  expect_equal(result$msrp_usd, c(79000, NA, 84000, 89000, rep(NA, 4)))
  expect_equal(result$carsheet_variant_id, c(NA, "a", rep(NA, 6)))
  expect_equal(result$wheel_size_in[1:2], c(21, 22))
  expect_equal(result$performance_variant[1:3], c(FALSE, FALSE, TRUE))
  expect_equal(result$motor_count[4:5], c(2, 4))
  expect_equal(result$battery_pack[4:6], c("Max", "Large", "Large Plus"))
  drop <- mutate(review, epa_id = 1L, source_id = "a", decision = "exclude")
  excluded <- run(bind_rows(drop, mutate(drop, epa_id = 2L)))
  expect_true(is.na(excluded$carsheet_variant_id[2]))
  expect_true(is.na(excluded$msrp_usd[1]))
  expect_error(run(mutate(review, epa_id = 1L, source_id = "b")), "incompatible")
})

test_that("Tesla labels separate equal ranges and limit wheel and pack evidence", {
  configs <- epa[rep(5, 7), ] |>
    mutate(
      id = 1:7, make = "Tesla", drive = "All-Wheel Drive", range = 310,
      baseModel = c(rep("Model 3", 3), rep("Model S", 4)),
      model = c("Model 3 Long Range  AWD", "Model 3 Long Range AWD Performance",
                "Model 3 Long Range AWD-E", "Model S AWD - 85D", "Model S AWD - P85D",
                "Model S Plaid (19 inch wheels)", "Model S Plaid (21in wheels)")
    )
  trims <- cars[rep(5, 6), ] |>
    mutate(carsheet_id = letters[1:6], make = "Tesla", drivetrain = "AWD",
           model = c(rep("Model 3", 2), rep("Model S", 4)),
           trim = c("Long Range", "Performance", "85D", "P85D", "90D", "Plaid"),
           electric_range_mi = c(310, 310, NA, 310, 310, 310))
  refs <- evs |> mutate(make = "Tesla", drivetrain = "AWD", epaMiles = "310")
  result <- harmonize(configs, trims, refs, none)
  expect_equal(result$carsheet_ids, c("a", "b", NA, NA, "d", "f", NA))
  expect_equal(result$carsheet_variant_id, c(NA, NA, NA, "c", NA, NA, "f"))
  expect_equal(result$performance_variant, c(FALSE, TRUE, NA, FALSE, TRUE, TRUE, TRUE))
  expect_equal(result$wheel_size_in[6:7], c(19, 21))
  expect_equal(result$battery_pack[4:5], c("85", "85"))
  expect_error(match_carsheet(result, trims, mutate(review, epa_id = 1L, source_id = "b")),
               "incompatible")
  trims$city_fuel_economy_mpg[3] <- 29
  drop <- mutate(review, epa_id = 7L, source_id = "f", decision = "exclude")
  expect_true(all(is.na(match_carsheet(result, trims, drop)$carsheet_variant_id)))
})

test_that("equal Ford ranges do not merge performance, fleet or battery variants", {
  configs <- epa[rep(5, 8), ] |>
    mutate(
      id = 1:8, make = "Ford", drive = "All-Wheel Drive", range = 270,
      year = c(rep(2021L, 4), rep(2024L, 4)),
      baseModel = c(rep("Mustang Mach-E", 4), rep("F-150 Lightning", 4)),
      model = c("Mustang Mach-E AWD Extended", "Mustang Mach-E GT",
                "Mustang Mach-E GT Performance", "Mustang Mach-E AWD",
                "F-150 Lightning 4WD Extended Range", "F-150 Lightning PRO 4WD Extended Range",
                "F-150 Lightning Platinum 4WD", "F-150 Lightning 4WD")
    )
  trims <- cars[rep(5, 8), ] |>
    mutate(
      carsheet_id = letters[1:8], make = "Ford", model = configs$baseModel,
      year = configs$year, drivetrain = c(rep("AWD", 4), rep("4WD", 4)),
      trim = c("First Edition", "GT", "GT", "Select", "Flash", "Lariat", "Platinum", "Pro"),
      electric_range_mi = c(270, 270, NA, rep(270, 5))
    )
  refs <- evs |> mutate(make = "Ford", drivetrain = "AWD", epaMiles = "270")
  result <- harmonize(configs, trims, refs, none)
  expect_equal(result$carsheet_ids, c("a", "b", NA, "d", "e|f", NA, "g", "h"))
  expect_equal(result$drivetrain, rep("AWD", 8))
  expect_equal(result$performance_variant[2:3], c(FALSE, TRUE))
  expect_equal(result$battery_pack[5:6], rep("Extended Range", 2))
  expect_error(match_carsheet(result, trims, mutate(review, source_id = "b")), "incompatible")
  # A 300-mile Flash cannot stand in for the 300-mile Platinum.
  next_year <- result[5:7, ] |>
    mutate(year = 2025L, drivetrain = "4WD", epa_electric_mi = 300,
           model = c("F-150 Lightning 4WD ER2", "F-150 Lightning 4WD PRO ER1",
                     "F-150 Lightning Platinum 4WD"))
  flash <- trims[5, ] |> mutate(year = 2025L, electric_range_mi = 300)
  expect_equal(match_carsheet(next_year, flash, none)$id, 5)
  trims$city_fuel_economy_mpg[5] <- 29
  trims$electric_range_mi[6] <- 269
  expect_false(5 %in% match_carsheet(result, trims, none)$id)
})

test_that("BMW badges and wheels separate trims even at the same range", {
  configs <- epa[rep(5, 7), ] |>
    mutate(
      id = 1:7, make = "BMW", range = 307,
      baseModel = c(rep("i4", 4), rep("iX", 3)),
      drive = c(rep("4-Wheel Drive", 4), rep("All-Wheel Drive", 3)),
      model = c("i4 xDrive40 Gran Coupe (18 inch Wheels)",
                "i4 xDrive40 Gran Coupe (19 inch Wheels)",
                "i4 M50 Gran Coupe (19 inch wheels)",
                "i4 M50 Edition Gran Coupe (19 inch wheels)",
                "iX xDrive50 (20 inch wheels)", "iX xDrive50 (22 inch wheels)",
                "iX xDrive40 (20 inch Wheels)")
    )
  trims <- cars[rep(5, 4), ] |>
    mutate(carsheet_id = letters[1:4], make = "BMW", drivetrain = "AWD",
           model = c("i4", "i4", "iX", "iX"), trim = c("xDrive40", "M50", "xDrive50", "M60"),
           body_style = c("Sedan", "Sedan", "SUV", "SUV"), electric_range_mi = 307)
  refs <- evs |> mutate(make = "BMW", drivetrain = "AWD", epaMiles = "307")
  result <- harmonize(configs, trims, refs, none)
  expect_equal(result$carsheet_ids, c("a", NA, "b", NA, "c", NA, NA))
  expect_equal(result$carsheet_variant_id, c(NA, "a", NA, NA, NA, "c", NA))
  expect_equal(result$drivetrain[1], "4WD")
  expect_equal(result$performance_variant[1:4], c(FALSE, FALSE, TRUE, NA))
  expect_error(match_carsheet(result, trims, mutate(review, epa_id = 1L, source_id = "b")),
               "incompatible")
  trims$electric_range_mi[1] <- 306
  changed <- match_carsheet(result, trims, none) |> filter(id == 1)
  expect_true(is.na(changed$carsheet_ids))
  expect_equal(changed$carsheet_variant_id, "a")
})

test_that("a generic SF90 and a matching range cannot identify a Ferrari variant", {
  configs <- epa[rep(3, 3), ] |>
    mutate(
      id = 1:3, year = 2025L, make = "Ferrari", baseModel = "SF90",
      model = c("SF90 Spider", "SF90 XX Spider", "SF90 XX Stradale"),
      drive = "All-Wheel Drive", cylinders = 8, rangeA = "8"
    )
  trims <- cars[rep(4, 3), ] |>
    mutate(
      carsheet_id = letters[1:3], year = 2025L, make = "Ferrari",
      model = c("SF90", "SF90 Spider", "SF90 XX Stradale"),
      body_style = "Convertible", drivetrain = "AWD", cylinders = "V8",
      electric_range_mi = 8
    )
  result <- harmonize(bind_rows(configs, epa[5, ]), trims, evs, none) |>
    filter(make == "Ferrari")
  expect_equal(result$performance_variant, c(FALSE, TRUE, TRUE))
  expect_equal(result$carsheet_ids, c("b", NA, NA))
})

test_that("Volvo Recharge links require matching motors, range and all three ratings", {
  config <- epa[5, ] |>
    mutate(make = "Volvo", baseModel = "C40", model = "C40 Recharge twin",
           drive = "All-Wheel Drive")
  trims <- cars[rep(5, 4), ] |>
    mutate(carsheet_id = letters[1:4], make = "Volvo", model = "C40 Recharge",
           drivetrain = "AWD", trim = c("Twin Motor Core", "Single Motor Core",
                                       "Twin Motor Plus", "Twin Motor Ultimate"),
           city_fuel_economy_mpg = c(30, 30, 29, 30), electric_range_mi = c(250, 250, 250, NA))
  link <- mutate(review, epa_id = 5L, source_id = "a")
  refs <- evs |> mutate(make = "Volvo", drivetrain = "AWD")
  result <- harmonize(config, trims, refs, link)
  expect_equal(result$motor_count, 2L)
  expect_equal(result$carsheet_ids, "a")
  for (other in letters[2:4]) {
    expect_error(match_carsheet(result, trims, mutate(link, source_id = other)), "incompatible")
  }
})

test_that("generic EX90 trims cannot select a motor or wheel configuration", {
  configs <- epa[c(5, 5), ] |>
    mutate(id = 1:2, year = 2025L, make = "Volvo", baseModel = "EX90",
           model = c("EX90 Twin Motor (21 Inch Wheels)",
                     "EX90 Twin Motor Performance (21 Inch Wheels)"),
           drive = "All-Wheel Drive")
  trim <- cars[5, ] |>
    mutate(carsheet_id = "ex90", year = 2025L, make = "Volvo", model = "EX90", drivetrain = "AWD")
  result <- harmonize(bind_rows(configs, epa[5, ]), bind_rows(trim, cars[5, ]), evs, none) |>
    filter(make == "Volvo")
  expect_equal(result$carsheet_n, c(0L, 0L))
  expect_equal(result$performance_variant, c(FALSE, TRUE))
})

test_that("equal ranges cannot mix Mercedes EQ bodies, badges or AMG trims", {
  configs <- epa[rep(5, 4), ] |>
    mutate(id = 1:4, make = "Mercedes-Benz", baseModel = "EQS", drive = "All-Wheel Drive",
           model = c("EQS 450 4matic", "EQS 580 4matic (SUV)", "AMG EQS 4matic Plus",
                     "EQS 450 4matic Special"))
  trims <- cars[rep(5, 7), ] |>
    mutate(carsheet_id = letters[1:7], make = "Mercedes-Benz", drivetrain = "AWD",
           model = c("EQS", "EQS", "EQS SUV", "EQS SUV", "EQS", "EQS", "EQS"),
           body_style = c("Sedan", "Sedan", "SUV", "Sedan", "Sedan", "Sedan", "Sedan"),
           trim = c("EQS 450 4MATIC", "EQS 580 4MATIC", "EQS 580 4MATIC", "EQS 580 4MATIC",
                    "AMG EQS", "AMG EQS Pinnacle", "EQS 450 4MATIC Special"))
  result <- harmonize(bind_rows(configs, epa[5, ]), trims, evs, none) |>
    filter(make == "Mercedes-Benz")
  expect_equal(result$carsheet_ids, c("a", "c", "e|f", NA))
  expect_equal(result$performance_variant, c(FALSE, FALSE, TRUE, NA))
})

test_that("the Mercedes 4MATIC drive exception checks the trim, and others need every rating", {
  configs <- epa[rep(3, 3), ] |>
    mutate(id = 1:3, year = c(2020L, 2020L, 2021L), make = "Mercedes-Benz",
           model = c("GLC350e 4matic", "GLC300e 4matic", "GLC350e 4matic"),
           baseModel = "GLC-Class", drive = "4-Wheel Drive", rangeA = "32")
  trims <- cars[rep(4, 4), ] |>
    mutate(carsheet_id = letters[1:4], year = c(2020L, 2020L, 2020L, 2021L),
           make = "Mercedes-Benz", model = "GLC-Class", drivetrain = "AWD",
           trim = c("GLC 350e 4MATIC", "GLC 300e 4MATIC", "GLC 350e 4MATIC", "GLC 350e 4MATIC"),
           combined_fuel_economy_mpg = c(35, 35, 34, 35))
  result <- harmonize(bind_rows(configs, epa[5, ]), trims, evs, none) |>
    filter(make == "Mercedes-Benz")
  expect_equal(result$carsheet_ids, c("a", "b", "d"))
  expect_equal(result$carsheet_match, c("base_rating", "drive_label", "drive_label"))
  expect_equal(result$drivetrain, rep("4WD", 3))
})

test_that("Taycan batteries, badges and bodies stay distinct at equal range", {
  configs <- epa[rep(5, 5), ] |>
    mutate(id = c(1:4, 6L), make = "Porsche", baseModel = "Taycan", drive = "All-Wheel Drive",
           model = c("Taycan 4S Performance Battery", "Taycan 4S Perf Battery Plus",
                     "Taycan 4 Cross Turismo", "Taycan Turbo S", "Taycan Turbo S Special"))
  trims <- cars[rep(5, 5), ] |>
    mutate(carsheet_id = letters[1:5], make = "Porsche", model = "Taycan", drivetrain = "AWD",
           body_style = c("Sedan", "Wagon", "Wagon", "Sedan", "Wagon"),
           trim = c("4S", "4 Cross Turismo", "4S Cross Turismo", "Turbo S", "Turbo S"))
  result <- harmonize(bind_rows(configs, epa[5, ]), trims, evs, none) |>
    filter(make == "Porsche")
  expect_equal(result$carsheet_ids, c("a", NA, "b", "d", NA))
  expect_equal(result$carsheet_variant_id, c(NA, "a", NA, NA, NA))
  expect_equal(result$battery_pack[1:2], c("Performance Battery", "Performance Battery Plus"))
  expect_error(match_carsheet(result, trims, mutate(review, epa_id = 2L, source_id = "b")),
               "incompatible")
})

test_that("a generic Spectre cannot identify the badge or wheel size at equal range", {
  configs <- epa[rep(5, 2), ] |>
    mutate(id = 1:2, make = "Rolls-Royce", baseModel = "Spectre", drive = "All-Wheel Drive",
           model = c("Spectre (23 inch Wheels)", "Spectre Black Badge (22 inch wheels)"))
  trim <- cars[5, ] |>
    mutate(make = "Rolls-Royce", model = "Spectre", trim = "Coupe", drivetrain = "AWD",
           body_style = "Coupe", num_doors = 2L)
  result <- harmonize(bind_rows(configs, epa[5, ]), trim, evs, none) |>
    filter(make == "Rolls-Royce")
  expect_equal(result$carsheet_n, c(0L, 0L))
  expect_equal(result$performance_variant, c(FALSE, TRUE))
  expect_equal(result$wheel_size_in, c(23L, 22L))
})

raw <- read_epa("data-raw/vehicles.csv")
out <- arrow::read_parquet("data-raw/output/vehicles.parquet")
test_that("Lucid trims need the full badge, and optional wheels keep only a starting price", {
  configs <- epa[rep(5, 5), ] |>
    mutate(id = c(1:4, 6L), year = 2023L, make = "Lucid", baseModel = "Air",
           drive = "All-Wheel Drive",
           model = c("Air Touring AWD with 20 inch wheels", "Air Touring AWD with 21 inch wheels",
                     "Air Pure AWD with 20 inch wheels", "Air GT P AWD with 21 inch wheels",
                     "Air Special AWD with 20 inch wheels"))
  trims <- cars[rep(5, 3), ] |>
    mutate(carsheet_id = letters[1:3], year = 2023L, make = "Lucid", model = "Air",
           body_style = "Sedan", drivetrain = "AWD",
           trim = c("Touring", "Pure", "Grand Touring Performance"),
           electric_range_mi = c(250, 260, 250))
  result <- harmonize(bind_rows(configs, epa[5, ]), trims, evs, none) |> filter(make == "Lucid")
  expect_equal(result$carsheet_ids, c("a", NA, NA, "c", NA))
  expect_equal(result$carsheet_variant_id, c(NA, "a", "b", NA, NA))
  expect_equal(result$wheel_size_in, c(20L, 21L, 20L, 21L, 20L))
  expect_equal(result$performance_variant, c(FALSE, FALSE, FALSE, TRUE, NA))
})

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
source("data-raw/tests/test-driveclean.R")
source("data-raw/tests/test-enrichment.R")
source("data-raw/tests/test-listings.R")
source("data-raw/tests/test-archive.R")
source("data-raw/tests/test-quality.R")
source("data-raw/tests/test-report.R")
source("data-raw/tests/test-trims.R")
