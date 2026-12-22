library(dplyr)
library(stringr)

name_key <- function(x) {
  x |>
    str_to_lower() |>
    str_remove_all("[^a-z0-9+]") |>
    na_if("")
}

drive_key <- function(x) {
  case_when(
    x == "Front-Wheel Drive" ~ "FWD",
    x == "Rear-Wheel Drive" ~ "RWD",
    x == "All-Wheel Drive" ~ "AWD",
    x == "4-Wheel or All-Wheel Drive" ~ "4WD/AWD",
    x %in% c("4-Wheel Drive", "Part-time 4-Wheel Drive") ~ "4WD"
  )
}

epa_powertrain <- function(type, fuel) {
  case_when(
    type == "Plug-in Hybrid" ~ "phev",
    type == "Hybrid" ~ "hev",
    type == "EV" ~ "bev",
    type == "FCV" ~ "fcev",
    type == "FFV" ~ "flex",
    fuel == "Diesel" ~ "diesel",
    fuel == "Natural Gas" ~ "cng",
    is.na(type) & str_ends(fuel, "Gasoline") ~ "gasoline",
    .default = "other"
  )
}

# A missing value counts as disagreement with a reported value.
consensus <- function(x) {
  if (n_distinct(x) == 1L) first(x) else x[NA_integer_]
}

read_crosswalk <- function(path = "data-raw/crosswalk.csv") {
  rows <- readr::read_csv(
    path, col_types = readr::cols(epa_id = "i", reviewed_date = "D", .default = "c")
  )
  readr::stop_for_problems(rows)
  rows |> select(epa_id, source, source_id, decision, reason, reference_url, reviewed_date)
}

active_links <- function(rows, epa, cars) {
  stopifnot(
    all(rows$source == "carsheet"),
    all(rows$epa_id %in% epa$id),
    all(rows$source_id %in% cars$carsheet_id),
    all(rows$decision %in% c("include", "exclude")),
    all(str_detect(rows$reason, "\\S")),
    all(str_detect(rows$reference_url, "^https?://\\S+$")),
    !anyNA(rows$reviewed_date)
  )
  if (anyDuplicated(rows[c("epa_id", "source", "source_id", "reviewed_date")])) {
    stop("Duplicate crosswalk decisions for the same link and review date.")
  }
  rows |>
    slice_max(reviewed_date, n = 1, by = c(epa_id, source, source_id)) |>
    select(id = epa_id, carsheet_id = source_id, decision)
}

# Only discard a shared trim when both the trim and the EPA ID have a
# better match. Keep MPG ties even if the engine evidence is ambiguous.
separate_engines <- function(candidates) {
  candidates |>
    mutate(
      exact_mpg = powertrain %in% c("gasoline", "diesel", "hev") &
        coalesce(
          city08 > 0 & highway08 > 0 & comb08 > 0 &
            city08 == city_fuel_economy_mpg & highway08 == highway_fuel_economy_mpg &
            comb08 == combined_fuel_economy_mpg,
          FALSE
        ),
      trim_liters = as.numeric(str_match(trim, "\\b([0-9]\\.[0-9]) ?[Ll]\\b")[, 2]),
      supported = exact_mpg & coalesce(trim_liters == displ, TRUE) &
        (!tCharger %in% "T" | engine_aspiration %in%
          c("Turbocharged", "Turbodiesel", "Twin-Turbo", "Quad-Turbo", "Twincharged")) &
        (!sCharger %in% "S" | engine_aspiration %in% c("Supercharged", "Twincharged"))
    ) |>
    mutate(trim_matched = any(supported), .by = carsheet_id) |>
    filter(reviewed | exact_mpg | !trim_matched | !any(supported), .by = id)
}

match_carsheet <- function(epa, cars, crosswalk) {
  keys <- epa |>
    transmute(
      id, year, powertrain, drivetrain = drive_key(drive),
      brand = name_key(make),
      name = name_key(str_remove(model, " (AWD|FWD|RWD|4WD|2WD)$")),
      body = str_extract(str_to_lower(model), "\\b(sedan|coupe|convertible|wagon|hatchback)\\b"),
      doors = str_match(str_to_lower(model), "\\b([2-5])[- ]?dr\\b")[, 2],
      gearbox = str_extract(str_to_lower(trany), "^(automatic|manual)"),
      cyl = if_else(powertrain %in% c("bev", "fcev"), 0, cylinders),
      base_name = name_key(baseModel), city08, highway08, comb08, epa_electric_mi,
      epa_listing_electric_mi, displ, tCharger, sCharger
    )

  # Older EPA records often combine AWD and 4WD in one drive category.
  broad <- keys |> filter(drivetrain == "4WD/AWD")
  keys <- bind_rows(
    keys |> filter(drivetrain != "4WD/AWD"),
    broad |> mutate(drivetrain = "4WD"),
    broad |> mutate(drivetrain = "AWD")
  )
  keys <- bind_rows(
    keys |> mutate(rule = "model"),
    keys |> filter(base_name != name) |> mutate(name = base_name, rule = "base_rating")
  )

  trims <- cars |>
    transmute(
      carsheet_id, year, drivetrain, trim, msrp, horsepower, curb_weight_lbs,
      city_fuel_economy_mpg, highway_fuel_economy_mpg, combined_fuel_economy_mpg,
      engine_aspiration, body_style, num_doors,
      brand = name_key(make), name = name_key(model), gearbox = transmission,
      powertrain = case_when(
        fuel_type == "Flex Fuel" ~ "flex",
        fuel_type == "Gasoline" ~ "gasoline",
        is.na(powertrain) & !is.na(cylinders) & electric_range_mi > 0 ~ "phev",
        .default = powertrain
      ),
      electric_range_mi = if_else(
        powertrain %in% c("bev", "phev") & electric_range_mi > 0, electric_range_mi, NA_real_
      ),
      range_mi = if_else(
        powertrain %in% c("gasoline", "diesel", "flex", "hev") & range_mi > 0,
        range_mi, NA_real_
      ),
      cyl = if_else(
        powertrain %in% c("bev", "fcev"), 0, as.numeric(str_extract(cylinders, "[0-9]+$"))
      )
    )

  # A review can resolve a model alias and an absent PHEV label for this
  # pair only. Both paths still have to pass the same configuration checks.
  links <- active_links(crosswalk, epa, cars)
  included <- links |> filter(decision == "include")
  reviewed <- included |>
    inner_join(trims, join_by(carsheet_id)) |>
    inner_join(
      keys |> filter(rule == "model"),
      join_by(id, year, brand, drivetrain, gearbox, cyl),
      na_matches = "never", suffix = c("", ".epa")
    ) |>
    filter(powertrain == powertrain.epa | (is.na(powertrain) & powertrain.epa == "phev")) |>
    mutate(powertrain = powertrain.epa, reviewed = TRUE)

  candidates <- trims |>
    inner_join(
      keys, join_by(year, brand, name, powertrain, drivetrain, gearbox, cyl),
      na_matches = "never", relationship = "many-to-many"
    ) |>
    anti_join(links, join_by(id, carsheet_id)) |>
    mutate(reviewed = FALSE) |>
    bind_rows(reviewed) |>
    # CarSheet's PHEV range can reflect either EPA distance.
    mutate(
      range_match = electric_range_mi == epa_electric_mi |
        (powertrain == "phev" & electric_range_mi == epa_listing_electric_mi)
    ) |>
    filter(
      is.na(body) | body == str_to_lower(body_style),
      is.na(doors) | as.integer(doors) == num_doors + (body_style == "Hatchback"),
      !powertrain %in% c("bev", "phev") | is.na(epa_electric_mi) |
        is.na(electric_range_mi) | range_match,
      rule == "model" | if_else(
        powertrain %in% c("bev", "phev"),
        range_match,
        comb08 > 0 & combined_fuel_economy_mpg == comb08
      )
    ) |>
    filter(rule == "model" | !any(rule == "model"), .by = id) |>
    separate_engines()
  missing <- anti_join(included, candidates, join_by(id, carsheet_id))
  if (nrow(missing) > 0) {
    stop("Crosswalk includes incompatible EPA/CarSheet pairs: ",
         str_c(missing$id, "/", missing$carsheet_id, collapse = ", "))
  }

  candidates |>
    summarise(
      carsheet_match = if (any(reviewed)) {
        if (first(powertrain) == "phev") "reviewed_phev" else "reviewed"
      } else first(rule),
      carsheet_n = n(),
      carsheet_ids = str_c(sort(carsheet_id), collapse = "|"),
      carsheet_trim = consensus(trim),
      carsheet_msrp_min_usd = min(msrp),
      carsheet_msrp_max_usd = max(msrp),
      carsheet_horsepower = consensus(horsepower),
      carsheet_curb_weight_lbs = consensus(curb_weight_lbs),
      carsheet_electric_mi = consensus(electric_range_mi),
      carsheet_range_mi = consensus(range_mi),
      .by = id
    )
}

epa_id <- function(url) {
  pattern <- "^https://(?:www\\.)?fueleconomy\\.gov/feg/Find\\.do\\?(?:[^#]*&)?id=([0-9]+)(?:&|#|$)"
  as.integer(str_match(url, pattern)[, 2])
}

match_evcompare <- function(epa, evs) {
  evs |>
    transmute(
      ev_id = id, year = modelYear, brand = name_key(make), trim, msrp,
      usableKwh, maxDcKw, epaMiles, drivetrain,
      sticker = epa_id(epaWindowSticker), reference = epa_id(source),
      id = coalesce(sticker, reference)
    ) |>
    filter(is.na(sticker) | is.na(reference) | sticker == reference) |>
    inner_join(
      epa |> filter(powertrain == "bev") |>
        transmute(id, year, brand = name_key(make), epa_electric_mi,
                  epa_drive = drive_key(drive)),
      join_by(id, year, brand), na_matches = "never", relationship = "many-to-one"
    ) |>
    filter(
      drivetrain == epa_drive | (drivetrain == "AWD" & epa_drive == "4WD"),
      is.na(epa_electric_mi) | as.character(epa_electric_mi) == epaMiles
    ) |>
    summarise(
      evcompare_n = n(),
      evcompare_ids = str_c(sort(ev_id), collapse = "|"),
      evcompare_trim = consensus(trim),
      evcompare_msrp_min_usd = min(msrp),
      evcompare_msrp_max_usd = max(msrp),
      evcompare_battery_kwh = consensus(usableKwh),
      evcompare_max_dc_kw = consensus(maxDcKw),
      .by = id
    )
}

harmonize <- function(epa, cars, evs, crosswalk) {
  stopifnot(
    !anyNA(epa$id), !anyDuplicated(epa$id),
    !anyNA(cars$carsheet_id), !anyDuplicated(cars$carsheet_id),
    !anyNA(evs$id), !anyDuplicated(evs$id)
  )
  base <- epa |>
    mutate(
      powertrain = epa_powertrain(atvType, fuelType1),
      epa_electric_mi = case_when(
        powertrain == "bev" & range > 0 ~ as.numeric(range),
        powertrain == "phev" & fuelType2 == "Electricity" ~
          as.numeric(str_extract(rangeA, "^[1-9][0-9]*$"))
      )
    )
  result <- base |>
    left_join(match_carsheet(base, cars, crosswalk), join_by(id), relationship = "one-to-one") |>
    left_join(match_evcompare(base, evs), join_by(id), relationship = "one-to-one") |>
    mutate(
      across(c(carsheet_n, evcompare_n), ~ coalesce(.x, 0L)),
      msrp_min_usd = coalesce(evcompare_msrp_min_usd, carsheet_msrp_min_usd),
      msrp_max_usd = coalesce(evcompare_msrp_max_usd, carsheet_msrp_max_usd),
      msrp_usd = if_else(msrp_min_usd == msrp_max_usd, msrp_min_usd, NA_real_),
      msrp_source = case_when(
        !is.na(evcompare_msrp_min_usd) ~ "evcompare",
        !is.na(carsheet_msrp_min_usd) ~ "carsheet"
      ),
      electric_range_mi = case_when(
        powertrain %in% c("bev", "phev") ~ coalesce(epa_electric_mi, carsheet_electric_mi)
      ),
      electric_range_source = case_when(
        !is.na(epa_electric_mi) & powertrain == "bev" ~ "epa.range",
        !is.na(epa_electric_mi) ~ "epa.rangeA",
        !is.na(electric_range_mi) ~ "carsheet"
      )
    ) |>
    relocate(id, year, make, model, powertrain, msrp_usd, msrp_min_usd,
             msrp_max_usd, msrp_source, electric_range_mi, electric_range_source,
             carsheet_n, evcompare_n)
  stopifnot(identical(result$id, epa$id))
  result
}
