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

rivian_specs <- function(epa) {
  r1 <- epa |>
    filter(make == "Rivian", powertrain == "bev", baseModel %in% c("R1T", "R1S"),
           str_sub(model, 1, 3) == baseModel)
  label <- str_squish(r1$model)
  variant <- label |>
    str_remove("^R1[ST] (?:2[0-2] inch )?(?:(?:All-Terrain|AT) )?") |>
    str_remove(" \\(2[0-2] ?in(?:ch)?\\)$") |>
    str_match("^(Performance )?(Dual|Tri|Quad) (Standard Plus|Standard|Large Plus|Large|Max)$")
  r1 |>
    transmute(
      id, battery_pack = variant[, 4],
      motor_count = match(variant[, 3], c("Dual", "Tri", "Quad")) + 1L,
      wheel_size_in = as.integer(str_match(label, "\\b(\\d+) ?in(?:ch)?\\b")[, 2]),
      performance_variant = if_else(!is.na(motor_count), !is.na(variant[, 2]), NA)
    )
}

# Match the complete CarSheet label for each generation. An unfamiliar
# package must not silently fall back to a less specific trim.
rivian_trim <- function(year, motor_count, battery_pack, performance_variant) {
  motors <- str_c(if_else(performance_variant, "Performance ", ""),
                  c(NA_character_, "Dual", "Tri", "Quad")[motor_count])
  if_else(
    year == 2024,
    str_c("Adventure w/", motors, "-Motor, ", str_replace(battery_pack, " Plus$", "+"), " Pack"),
    str_c(if_else(motor_count == 3L, "Ascend ", "Adventure "), motors, " ", battery_pack)
  )
}

tesla_models <- c("Model 3", "Model S", "Model X", "Model Y")

tesla_trim <- function(model) {
  label <- model |>
    str_squish() |>
    str_remove("^Model [3SXY] ?") |>
    str_remove(" \\(\\d+ ?in(?:ch)?(?: [Ww]heels)?\\)$") |>
    str_remove("^AWD - ") |>
    str_remove(" (?:AWD|RWD)$")
  case_when(
    label %in% c("", "RWD", "AWD") ~ "Base",
    label %in% c("Long Range AWD Performance", "Long Range Performance") ~ "Performance",
    label %in% c("Standard Range", "Standard Range Plus", "Mid Range", "Long Range",
                 "Long Range Plus", "Performance", "Plaid") ~ label,
    str_detect(label, "^P?\\d{2,3}D$") ~ label,
    str_detect(label, "^\\d+kWh$") ~ str_remove(label, "kWh$"),
    .default = str_match(label, "^\\((\\d+) kW-hr battery pack\\)$")[, 2]
  )
}

tesla_specs <- function(epa) {
  models <- epa |>
    filter(make == "Tesla", powertrain == "bev", baseModel %in% tesla_models)
  trim <- tesla_trim(models$model)
  models |>
    transmute(
      id, wheel_size_in = as.integer(str_match(model, "\\b(\\d+) ?in(?:ch)?\\b")[, 2]),
      battery_pack = coalesce(str_match(trim, "^P?(\\d+)D?$")[, 2],
                              str_match(model, "\\((\\d+) kW-hr battery pack\\)")[, 2]),
      performance_variant = case_when(
        str_detect(trim, "^P") ~ TRUE,
        str_ends(trim, "D") | str_detect(trim, "Range") ~ FALSE
      )
    )
}

ford_specs <- function(epa) {
  epa |>
    filter(make == "Ford", powertrain == "bev",
           baseModel %in% c("Mustang Mach-E", "F-150 Lightning")) |>
    transmute(
      id, battery_pack = str_extract(model, "\\b(Extended Range|Extended|ER[12]?|SR|LFP)\\b"),
      performance_variant = case_when(
        model == "Mustang Mach-E GT Performance" ~ TRUE,
        model == "Mustang Mach-E GT" & year %in% 2021:2023 ~ FALSE
      )
    )
}

# CarSheet lists base trims. An optional extended battery or GT Performance
# package needs its own price, even if another trim has the same range.
ford_trim_matches <- function(label, year, trim) {
  case_when(
    label %in% c("Mustang Mach-E AWD", "Mustang Mach-E RWD", "Mustang Mach-E RWD LFP") ~
      trim %in% c("Select", "Premium"),
    label == "Mustang Mach-E AWD Extended" & year == 2021 ~ trim == "First Edition",
    label == "Mustang Mach-E GT" ~ trim == "GT",
    str_to_upper(label) %in% c("MUSTANG MACH-E RWD CALIFORNIA ROUTE 1",
                               "MUSTANG MACH-E CAL RT 1 ER AWD",
                               "MUSTANG MACH-E CAL RT 1 ER RWD") ~ trim == "California Route 1",
    label == "F-150 Lightning Platinum 4WD" ~ trim == "Platinum",
    label == "F-150 Lightning 4WD ER2" & year == 2025 ~ trim == "Flash",
    label == "F-150 Lightning 4WD Extended Range" & year == 2024 ~ trim %in% c("Flash", "Lariat"),
    label == "F-150 Lightning 4WD" ~ trim %in% c("Pro", "XLT") |
      (year < 2024 & trim == "Lariat"),
    .default = FALSE
  )
}

bmw_trim <- function(model) {
  label <- str_remove(model, " \\(\\d{2} ?inch [Ww]heels\\)$")
  case_when(
    label %in% c("i3", "i3 (94Ah)") ~ "Base",
    label %in% c("i3s", "i3s (94Ah)") ~ "s",
    str_detect(label, "^i4 (eDrive35|eDrive40|xDrive40|M50) Gran Coupe$") |
      str_detect(label, "^i5 (eDrive40|xDrive40|M60 xDrive) Sedan$") |
      str_detect(label, "^i7 (eDrive50|xDrive60|M70 xDrive) Sedan$") |
      str_detect(label, "^iX (xDrive40|xDrive50|M60)$") ~ word(label, 2)
  )
}

bmw_specs <- function(epa) {
  epa |>
    filter(make == "BMW", powertrain %in% c("bev", "phev"),
           baseModel %in% c("i3", "i4", "i5", "i7", "iX")) |>
    transmute(
      id, wheel_size_in = as.integer(str_match(model, "\\((\\d+) ?inch [Ww]heels\\)$")[, 2]),
      battery_pack = str_extract(model, "\\d+\\s*Amp-hour|\\d+Ah") |> str_squish(),
      performance_variant = case_when(
        baseModel == "i3" ~ str_starts(model, "i3s"),
        .default = str_detect(bmw_trim(model), "^M")
      )
    )
}

# These are the wheel sizes represented by the reviewed CarSheet trims.
# Even identical iX ranges can hide different wheel prices.
bmw_wheel <- function(base_name, trim) {
  case_when(
    base_name == "i4" ~ if_else(trim == "M50", 19L, 18L),
    base_name == "i5" ~ 19L,
    base_name == "i7" & trim == "eDrive50" ~ 19L,
    base_name == "i7" & trim == "xDrive60" ~ 20L,
    base_name == "i7" & trim == "M70" ~ 21L,
    base_name == "ix" ~ if_else(trim == "M60", 21L, 20L)
  )
}

ferrari_specs <- function(epa) {
  epa |>
    filter(make == "Ferrari", powertrain == "phev",
           str_detect(model, "^SF90 (XX )?(Spider|Stradale|Stradale Coupe)$")) |>
    transmute(id, performance_variant = str_starts(model, "SF90 XX "))
}

volvo_specs <- function(epa) {
  epa |>
    filter(make == "Volvo", powertrain == "bev", year %in% 2021:2025) |>
    transmute(
      id,
      motor_count = case_when(
        model == "XC40 AWD BEV" | str_detect(model, "\\b[Tt]win\\b") ~ 2L,
        str_detect(model, "Single Motor") |
          (drivetrain == "RWD" & model %in% c("C40 Recharge", "XC40 Recharge", "EX40", "EC40")) ~ 1L
      ),
      battery_pack = str_extract(model, "extended range"),
      # A grouped rating such as 19/20 or 20 and 22 has no single diameter.
      wheel_size_in = as.integer(str_match(model, "\\((\\d+) Inch Wheels\\)$")[, 2]),
      performance_variant = case_when(
        str_detect(model, "\\bPerformance\\b") ~ TRUE,
        str_starts(model, "EX90 Twin Motor \\(") ~ FALSE
      )
    )
}

mercedes_eq_trim <- function(model) {
  label <- str_remove(model, " \\(SUV\\)$")
  case_when(
    label %in% c("AMG EQE 4matic Plus", "AMG EQS 4matic Plus") ~
      str_remove(label, " 4matic Plus$"),
    label %in% c("EQB 250 Plus", "EQE 350 Plus", "EQS 450 Plus") ~
      str_replace(label, " Plus$", "+"),
    label %in% c("EQB 300 4matic", "EQB 350 4matic") ~ str_remove(label, " 4matic$"),
    label %in% c("EQE 350 4matic", "EQE 500 4matic", "EQS 450 4matic", "EQS 580 4matic") ~
      str_to_upper(label),
    model == "EQS 680 4matic Maybach (SUV)" ~ "EQS 680"
  )
}

mercedes_specs <- function(epa) {
  epa |>
    filter(make == "Mercedes-Benz", powertrain == "bev", baseModel %in% c("EQB", "EQE", "EQS")) |>
    transmute(id, performance_variant = str_starts(mercedes_eq_trim(model), "AMG "))
}

porsche_specs <- function(epa) {
  epa |>
    filter(make == "Porsche", powertrain == "bev", baseModel %in% c("Taycan", "Macan")) |>
    transmute(
      id,
      battery_pack = str_extract(model, "Perf(?:ormance)? Battery(?: Plus)?") |>
        str_replace("^Perf ", "Performance "),
      wheel_size_in = as.integer(str_match(model, "\\b(\\d+) ?in(?:ch)?\\b")[, 2]),
      performance_variant = str_detect(model, "\\b(GTS|Turbo)\\b")
    )
}

spectre_specs <- function(epa) {
  epa |>
    filter(make == "Rolls-Royce", powertrain == "bev", year %in% 2024:2025,
           str_detect(model, "^Spectre( Black Badge)? \\(2[23] inch [Ww]heels\\)$")) |>
    transmute(
      id, motor_count = 2L,
      wheel_size_in = as.integer(str_extract(model, "2[23]")),
      performance_variant = str_starts(model, "Spectre Black Badge")
    )
}

lucid_trim <- function(model) {
  label <- model |>
    str_remove("^Air ") |>
    str_remove(" (?:AWD|RWD)(?: (?:w/|with ?)\\d+ ?inch wheels)?$")
  case_when(
    label == "Dream P" ~ "Dream Edition Performance",
    label == "Dream R" ~ "Dream Edition Range",
    label == "GT P" ~ "Grand Touring Performance",
    label %in% c("G Touring", "G Touring XR") ~ "Grand Touring",
    label %in% c("Pure", "Touring", "Sapphire") ~ label
  )
}

lucid_specs <- function(epa) {
  epa |>
    filter(make == "Lucid", powertrain == "bev", baseModel == "Air") |>
    transmute(
      id, wheel_size_in = as.integer(str_match(model, "(\\d+) ?inch wheels$")[, 2]),
      performance_variant = str_detect(lucid_trim(model), "Performance$|^Sapphire$")
    )
}

porsche_trim_matches <- function(label, trim, body_style) {
  badge <- label |>
    str_remove("^(Taycan|Panamera|Cayenne|Macan) ?") |>
    str_replace("e-Hybrid", "E-Hybrid") |>
    str_replace(" ST$", " Sport Turismo")
  case_when(
    str_starts(label, "Taycan ") ~ {
      taycan <- badge |>
        str_remove(" ?Perf(?:ormance)? Battery(?: Plus)?(?: 19 inch Wheels)?$") |>
        str_replace("^$", "Base")
      trim == taycan & body_style == if_else(str_ends(taycan, " Turismo"), "Wagon", "Sedan")
    },
    str_starts(label, "Macan ") ~ trim == badge & body_style == "SUV",
    str_starts(label, "Panamera ") ~ {
      # Only the grouped /Exec/ST labels cover all three body variants.
      panamera <- str_remove(trim, " (10 Years Edition|Platinum Edition)$")
      if_else(str_ends(badge, "/Exec/ST"),
              str_remove(panamera, " (Executive|Sport Turismo)$") == str_remove(badge, "/Exec/ST$"),
              panamera == badge) &
        body_style == if_else(str_ends(trim, " Sport Turismo"), "Wagon", "Sedan")
    },
    str_starts(label, "Cayenne") ~ body_style == "SUV" &
      str_remove(trim, " Platinum Edition$") == str_trim(str_remove(badge, "/Coupe| Coupe$"))
  )
}

# The longest CarSheet model of the same make and year that starts the EPA model
# name and is longer than the EPA base model.
longer_models <- function(epa, cars) {
  epa |>
    transmute(id, year, brand = name_key(make), label = str_to_lower(model),
              base = str_length(name_key(baseModel))) |>
    inner_join(
      cars |> distinct(year, brand = name_key(make), start = str_to_lower(model)),
      join_by(year, brand), relationship = "many-to-many"
    ) |>
    filter(str_starts(label, fixed(str_c(start, " "))), str_length(name_key(start)) > base) |>
    slice_max(str_length(start), n = 1, by = id, with_ties = FALSE) |>
    transmute(id, longer_name = name_key(start))
}

# The number in names such as E350 4matic, GLC 300e or Defender 110.
badge_number <- "(?<![0-9.])[0-9]{2,3}(?![0-9.])"

match_carsheet <- function(epa, cars, crosswalk) {
  keys <- epa |>
    transmute(
      id, year, powertrain,
      r1 = make == "Rivian" & baseModel %in% c("R1T", "R1S") &
        powertrain == "bev" & year %in% 2024:2025,
      lightning = make == "Ford" & powertrain == "bev" & baseModel == "F-150 Lightning" &
        year %in% 2022:2025,
      mach_e = make == "Ford" & powertrain == "bev" & baseModel == "Mustang Mach-E" &
        year %in% 2021:2025,
      ford_label = if_else(lightning | mach_e, model, NA_character_),
      bmw = make == "BMW" & powertrain == "bev" & year %in% 2018:2025 &
        baseModel %in% c("i3", "i4", "i5", "i7", "iX"),
      recharge = make == "Volvo" & powertrain == "bev" & year %in% 2021:2024 &
        baseModel %in% c("C40", "XC40"),
      eq = make == "Mercedes-Benz" & powertrain == "bev" & baseModel %in% c("EQB", "EQE", "EQS"),
      b250e = make == "Mercedes-Benz" & powertrain == "bev" & model == "B250e",
      porsche = make == "Porsche" & ((powertrain == "bev" & baseModel %in% c("Macan", "Taycan")) |
        (powertrain == "phev" & baseModel %in% c("Panamera", "Cayenne"))),
      taycan_plus = porsche & baseModel == "Taycan" & battery_pack %in% "Performance Battery Plus",
      benz_suv = make == "Mercedes-Benz" & powertrain == "phev" &
        ((model == "GLC350e 4matic" & year %in% 2018:2020) |
           (model == "GLE550e 4matic" & year == 2018)),
      motor_count,
      tesla = make == "Tesla" & powertrain == "bev" & baseModel %in% tesla_models &
        year >= 2013,
      lucid = make == "Lucid" & powertrain == "bev" & baseModel == "Air",
      variant = case_when(
        lucid ~ lucid_trim(model),
        porsche ~ model,
        eq ~ mercedes_eq_trim(model),
        benz_suv ~ if_else(model == "GLC350e 4matic", "GLC 350e 4MATIC", "GLE 550e 4MATIC"),
        bmw ~ bmw_trim(model),
        tesla ~ tesla_trim(model),
        r1 ~ rivian_trim(year, motor_count, battery_pack, performance_variant)
      ),
      drivetrain = case_when(
        benz_suv & drivetrain == "4WD" ~ "AWD",
        r1 & drivetrain == "4WD" ~ "AWD",
        lightning & year <= 2024 & drivetrain == "AWD" ~ "4WD",
        bmw & year == 2024 & drivetrain == "4WD" &
          variant %in% c("xDrive40", "M50", "M60", "xDrive60") &
          baseModel %in% c("i4", "i5", "i7") ~ "AWD",
        .default = drivetrain
      ),
      wheel_size_in,
      brand = name_key(make),
      name = name_key(str_remove(model, " (AWD|FWD|RWD|4WD|2WD)$")),
      body = case_when(
        porsche & baseModel == "Cayenne" ~ "suv",
        eq & (baseModel == "EQB" | str_ends(model, fixed("(SUV)"))) ~ "suv",
        eq ~ "sedan",
        benz_suv ~ "suv",
        bmw & baseModel == "i4" ~ "sedan",
        make == "BMW" & baseModel == "i8" & model == "I8 Roadster" ~ "convertible",
        make == "Ferrari" & powertrain == "phev" &
          str_ends(model, "(Spider| GTS)") ~ "convertible",
        make == "Ferrari" & powertrain == "phev" &
          str_ends(model, "(Stradale| GTB)") ~ "coupe",
        .default = str_extract(str_to_lower(model), "\\b(sedan|coupe|convertible|wagon|hatchback)\\b")
      ),
      doors = str_match(str_to_lower(model), "\\b([2-5])[- ]?dr\\b")[, 2],
      badge = str_extract(model, badge_number),
      gm_series = if_else(make %in% c("Chevrolet", "GMC"),
                          str_extract(model, "(?<![/0-9])[1-3]500(?= )"), NA_character_),
      gearbox = str_extract(str_to_lower(trany), "^(automatic|manual)"),
      cyl = if_else(powertrain %in% c("bev", "fcev"), 0, cylinders),
      base_name = case_when(
        porsche & baseModel == "Cayenne" & str_ends(model, " Coupe") ~ "cayennecoupe",
        eq & variant == "EQS 680" ~ "maybacheqssuv",
        eq & body == "suv" & baseModel != "EQB" ~ name_key(str_c(baseModel, " SUV")),
        .default = name_key(baseModel)
      ),
      city08, highway08, comb08, epa_electric_mi,
      epa_listing_electric_mi, displ, tCharger, sCharger
    )

  # EPA groups both 2022 Cayenne bodies under one rating per engine.
  grouped <- keys |>
    filter(porsche, year == 2022,
           variant %in% c("Cayenne/Coupe E-Hybrid", "Cayenne Turbo S/Coupe E-Hybrid"))
  keys <- bind_rows(keys, mutate(grouped, base_name = "cayennecoupe"))

  # Older EPA records often combine AWD and 4WD in one drive category.
  broad <- keys |> filter(drivetrain == "4WD/AWD")
  keys <- bind_rows(
    keys |> filter(drivetrain != "4WD/AWD"),
    broad |> mutate(drivetrain = "4WD"),
    broad |> mutate(drivetrain = "AWD")
  )
  keys <- bind_rows(
    keys |> mutate(rule = "model"),
    keys |>
      # Base names lose performance and wheel designations even at equal range.
      filter(base_name != name, !(brand == "ferrari" & base_name == "sf90"),
             !(brand == "rollsroyce" & base_name == "spectre"),
             !(brand == "volvo" & base_name %in% c("ex30", "ex90"))) |>
      # A Range Rover Sport is not a Range Rover when CarSheet lists both.
      left_join(longer_models(epa, cars), join_by(id)) |>
      mutate(name = coalesce(longer_name, base_name), rule = "base_rating") |>
      select(-longer_name)
  ) |>
    mutate(tier = if_else(rule == "model", 1L, 2L))
  # The sources often disagree on whether a drivetrain is 4WD or AWD. Porsche and
  # Rivian variants can share every rating, so they need their own rules.
  keys <- bind_rows(
    keys,
    keys |>
      filter(drivetrain %in% c("4WD", "AWD"), !brand %in% c("porsche", "rivian")) |>
      mutate(drivetrain = if_else(drivetrain == "4WD", "AWD", "4WD"),
             rule = "drive_label", tier = tier + 2L)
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

  pairs <- trims |>
    inner_join(
      keys, join_by(year, brand, name, powertrain, drivetrain, gearbox, cyl),
      na_matches = "never", relationship = "many-to-many"
    ) |>
    anti_join(links, join_by(id, carsheet_id)) |>
    mutate(reviewed = FALSE) |>
    bind_rows(reviewed) |>
    filter(
      !r1 | (name == base_name & drivetrain == "AWD" & trim == variant),
      !(tesla | bmw | lucid) | (name == base_name & trim == variant),
      !porsche | (name == base_name & porsche_trim_matches(variant, trim, body_style)),
      is.na(body) | body == str_to_lower(body_style),
      rule != "drive_label" | coalesce(badge == str_extract(trim, badge_number), TRUE),
      coalesce(gm_series == str_extract(trim, "\\b[1-3]500\\b"), TRUE),
      !bmw | base_name == "i3" | wheel_size_in %in% 18:22
    ) |>
    mutate(
      range_match = electric_range_mi == epa_electric_mi |
        (powertrain == "phev" & electric_range_mi == epa_listing_electric_mi),
      mpge_match = city08 > 0 & highway08 > 0 & comb08 > 0 &
        city08 == city_fuel_economy_mpg & highway08 == highway_fuel_economy_mpg &
        comb08 == combined_fuel_economy_mpg,
      # A published wheel size needs both a known pairing and the exact range.
      bmw_listed = bmw & base_name != "i3" &
        !(year <= 2024 & wheel_size_in == bmw_wheel(base_name, trim) &
            coalesce(range_match, FALSE)),
      # The 21-inch wheels cost extra on these 2023 trims, even at equal range.
      lucid_listed = lucid & !(coalesce(range_match & mpge_match, FALSE) &
        !(year == 2023 & wheel_size_in %in% 21L & trim %in% c("Touring", "Grand Touring"))),
      wheel_only = tesla & !is.na(wheel_size_in) &
        !(coalesce(range_match, FALSE) &
            ((base_name == "models" & wheel_size_in == 19) |
               (base_name %in% c("modelx", "model3") & wheel_size_in == 20)))
    )

  # A variant can span wheels with different prices and ranges. Keep this
  # evidence separate from the configuration match and its specifications.
  variants <- pairs |>
    filter(
      msrp > 0, rule != "drive_label",
      (r1 & (year == 2025 | wheel_size_in != 21)) |
        bmw_listed | lucid_listed | taycan_plus |
        (wheel_only & trim %in% c("Performance", "Plaid")) |
        (tesla & str_ends(trim, "D") & is.na(electric_range_mi) & mpge_match)
    ) |>
    filter(n() == 1L, .by = id) |>
    select(id, carsheet_variant_id = carsheet_id, carsheet_variant_trim = trim,
           carsheet_variant_msrp_usd = msrp)

  candidates <- pairs |>
    filter(
      !wheel_only, !lucid_listed,
      !porsche | (!taycan_plus & range_match & comb08 == combined_fuel_economy_mpg),
      !eq | (name == base_name & range_match &
        str_remove(trim, " (Exclusive|Pinnacle)$") == variant),
      !b250e | (trim == "B 250e" & mpge_match),
      !benz_suv | (trim == variant & range_match & comb08 == combined_fuel_economy_mpg),
      !bmw | (range_match & !bmw_listed),
      !recharge | (range_match & mpge_match & case_when(
        year == 2021 ~ trim == "Pure Electric P8",
        year <= 2023 ~ trim %in% c("Core", "Plus", "Ultimate"),
        motor_count == 1L ~ str_starts(trim, "Single Motor "),
        motor_count == 2L ~ str_starts(trim, "Twin Motor ")
      )),
      !r1 | (year == 2024 & wheel_size_in == 21 & range_match),
      is.na(ford_label) | (name == base_name & range_match &
        ford_trim_matches(ford_label, year, trim)),
      !lightning | (drivetrain == "4WD" & mpge_match),
      is.na(doors) | as.integer(doors) == num_doors + (body_style == "Hatchback"),
      !powertrain %in% c("bev", "phev") | is.na(epa_electric_mi) |
        is.na(electric_range_mi) | range_match,
      rule == "model" | if_else(
        powertrain %in% c("bev", "phev"),
        range_match,
        comb08 > 0 & combined_fuel_economy_mpg == comb08
      ),
      rule != "drive_label" | (mpge_match & (!powertrain %in% c("bev", "phev") | range_match))
    ) |>
    filter(tier == min(tier), .by = id) |>
    filter(rule != "drive_label" | !any(rule != "drive_label"), .by = carsheet_id) |>
    separate_engines()
  missing <- anti_join(included, candidates, join_by(id, carsheet_id))
  if (nrow(missing) > 0) {
    stop("Crosswalk includes incompatible EPA/CarSheet pairs: ",
         str_c(missing$id, "/", missing$carsheet_id, collapse = ", "))
  }

  candidates |>
    mutate(
      # Electric distance identifies plug-ins. Others need all three MPG ratings.
      exact = coalesce(mpge_match, FALSE) |
        (powertrain %in% c("bev", "phev") & coalesce(range_match, FALSE)),
      combined = coalesce(comb08 > 0 & comb08 == combined_fuel_economy_mpg, FALSE)
    ) |>
    summarise(
      carsheet_ratings = case_when(
        all(exact) ~ "exact", any(exact | combined) ~ "partial", .default = "unconfirmed"
      ),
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
    ) |>
    full_join(variants, join_by(id), relationship = "one-to-one")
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
      drivetrain = drive_key(drive),
      powertrain = epa_powertrain(atvType, fuelType1),
      epa_electric_mi = case_when(
        powertrain == "bev" & range > 0 ~ as.numeric(range),
        powertrain == "phev" & fuelType2 == "Electricity" ~
          as.numeric(str_extract(rangeA, "^[1-9][0-9]*$"))
      )
    )
  specs <- bind_rows(rivian_specs(base), tesla_specs(base), ford_specs(base), bmw_specs(base),
                     ferrari_specs(base), volvo_specs(base), mercedes_specs(base), porsche_specs(base),
                     spectre_specs(base), lucid_specs(base))
  base <- base |> left_join(specs, join_by(id), relationship = "one-to-one")
  result <- base |>
    left_join(match_carsheet(base, cars, crosswalk), join_by(id), relationship = "one-to-one") |>
    left_join(match_evcompare(base, evs), join_by(id), relationship = "one-to-one") |>
    mutate(
      across(c(carsheet_n, evcompare_n), ~ coalesce(.x, 0L)),
      # Keep the EX30 observation, but its US Single Motor launch moved to MY2026.
      use_evcompare = !is.na(evcompare_msrp_min_usd) &
        !(make == "Volvo" & year == 2025 & baseModel == "EX30" & drivetrain == "RWD"),
      msrp_min_usd = if_else(use_evcompare, evcompare_msrp_min_usd, carsheet_msrp_min_usd),
      msrp_max_usd = if_else(use_evcompare, evcompare_msrp_max_usd, carsheet_msrp_max_usd),
      msrp_usd = if_else(msrp_min_usd == msrp_max_usd, msrp_min_usd, NA_real_),
      msrp_source = case_when(
        use_evcompare ~ "evcompare",
        !is.na(carsheet_msrp_min_usd) ~ "carsheet"
      ),
      use_evcompare = NULL,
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
