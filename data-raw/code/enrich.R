library(dplyr)

# A reviewed record must still refer to exactly the same EPA configuration.
add_records <- function(vehicles, records) {
  vehicles |>
    left_join(
      records, join_by(id, year, make, model), relationship = "one-to-one",
      unmatched = "error", na_matches = "never"
    )
}

read_records <- function(path) {
  data <- readr::read_csv(
    path, col_types = readr::cols(id = "i", year = "i", .default = "?")
  )
  readr::stop_for_problems(data)
  data
}

add_listings <- function(epa) {
  listings <- read_records("data-raw/epa-listings.csv")
  stopifnot(
    identical(is.na(listings$epa_listing_min_usd), is.na(listings$epa_listing_max_usd)),
    all(listings$epa_listing_min_usd > 0 &
          listings$epa_listing_min_usd <= listings$epa_listing_max_usd, na.rm = TRUE)
  )
  add_records(epa, listings)
}

read_manual_values <- function() {
  rows <- readr::read_csv(
    "data-raw/manual-values.csv",
    col_types = readr::cols(epa_id = "i", year = "i", value = "d", accessed_date = "D",
                            .default = "c")
  )
  readr::stop_for_problems(rows)
  rows
}

# Only configuration-wide listed prices and amp-hour labels are reviewed so far.
add_manual_values <- function(vehicles, rows) {
  stopifnot(
    all(is.na(rows$ovs_id) & is.na(rows$trim)),
    all(is.finite(rows$value) & rows$value > 0),
    all((rows$field == "listed_msrp_usd" & rows$unit == "USD") |
          (rows$field == "battery_pack" & rows$unit == "Ah")),
    !anyNA(rows[c("source", "source_name", "source_url", "accessed_date", "notes")])
  )
  prices <- rows |>
    filter(field == "listed_msrp_usd") |>
    transmute(id = epa_id, year, make, model, manual_price = value, manual_source = source)
  packs <- rows |>
    filter(field == "battery_pack") |>
    transmute(id = epa_id, year, make, model, manual_pack = paste(value, unit))
  out <- vehicles |> add_records(prices) |> add_records(packs)
  if (any(!is.na(out$manual_price) & !is.na(out$listed_msrp_usd) &
          out$manual_price != out$listed_msrp_usd) ||
      any(!is.na(out$manual_pack) & !is.na(out$battery_pack) &
          out$manual_pack != out$battery_pack)) {
    stop("Conflicting manual values require review")
  }
  out |>
    mutate(
      listed_msrp_usd = coalesce(listed_msrp_usd, manual_price),
      listed_msrp_source = coalesce(listed_msrp_source, manual_source),
      battery_pack = coalesce(battery_pack, manual_pack)
    ) |>
    select(-manual_price, -manual_source, -manual_pack)
}

enrich <- function(vehicles) {
  dc <- read_records("data-raw/driveclean.csv")
  afdc <- read_records("data-raw/afdc.csv")
  insideevs <- read_records("data-raw/insideevs.csv")
  cars_com <- read_records("data-raw/cars-com.csv")
  cargurus <- read_records("data-raw/cargurus.csv")
  trims <- read_records("data-raw/manufacturer.csv")
  stopifnot(
    all(insideevs$insideevs_base_msrp_usd > 0),
    all(cars_com$cars_com_base_msrp_usd > 0),
    all(cargurus$cargurus_base_msrp_usd > 0),
    all(dc$driveclean_msrp_usd > 0), all(afdc$afdc_base_msrp_usd > 0),
    all(afdc$afdc_battery_kwh > 0), all(trims$msrp > 0),
    !anyDuplicated(trims[c("id", "trim")])
  )
  prices <- trims |>
    summarise(
      manufacturer_min_usd = min(msrp), manufacturer_max_usd = max(msrp),
      .by = c(id, year, make, model)
    )

  out <- vehicles |>
    add_records(dc) |>
    add_records(afdc) |>
    add_records(insideevs) |>
    add_records(cars_com) |>
    add_records(cargurus) |>
    add_records(prices) |>
    relocate(epa_listing_min_usd:epa_listing_electric_mi, .after = manufacturer_max_usd) |>
    mutate(
      listed_msrp_usd = coalesce(driveclean_msrp_usd, afdc_base_msrp_usd,
                                 insideevs_base_msrp_usd, cars_com_base_msrp_usd,
                                 cargurus_base_msrp_usd, carsheet_variant_msrp_usd),
      listed_msrp_source = case_when(
        !is.na(driveclean_msrp_usd) ~ "driveclean",
        !is.na(afdc_base_msrp_usd) ~ "afdc",
        !is.na(insideevs_base_msrp_usd) ~ "insideevs",
        !is.na(cars_com_base_msrp_usd) ~ "cars_com",
        !is.na(cargurus_base_msrp_usd) ~ "cargurus",
        !is.na(carsheet_variant_msrp_usd) ~ "carsheet_variant"
      ),
      # The two 2021 Taycan Plus listings omit the reviewed large-pack prices.
      # The 2022 Lucid Grand Touring listing carries the Touring price.
      # Six archived listings carry the price of a conversion package (Roush) or of a
      # cheaper version (2018 Panamera Turbo ST, 2011 Mustang V8, 2022 CT5-V Blackwing).
      use_listing = !is.na(epa_listing_min_usd) &
        !(id == 43685 & epa_listing_min_usd == 103800 & epa_listing_max_usd == 103800) &
        !(id == 44495 & epa_listing_min_usd == 95000 & epa_listing_max_usd == 95000) &
        !(id == 43803 & epa_listing_min_usd == 82700 & epa_listing_max_usd == 82700) &
        !(id %in% c(38564, 38565) & epa_listing_max_usd == 11000) &
        !(id == 39920 & epa_listing_max_usd == 85000) &
        !(id == 30042 & epa_listing_max_usd == 22145) &
        !(id %in% c(44055, 44056) & epa_listing_max_usd == 50095),
      msrp_source = case_when(
        !is.na(manufacturer_min_usd) ~ "manufacturer",
        !is.na(msrp_source) ~ msrp_source,
        use_listing ~ "epa_listing"
      ),
      msrp_min_usd = coalesce(manufacturer_min_usd, msrp_min_usd,
                              if_else(use_listing, epa_listing_min_usd, NA_real_)),
      msrp_max_usd = coalesce(manufacturer_max_usd, msrp_max_usd,
                              if_else(use_listing, epa_listing_max_usd, NA_real_)),
      use_listing = NULL,
      msrp_usd = if_else(msrp_min_usd == msrp_max_usd, msrp_min_usd, NA_real_),
      total_range_mi = case_when(powertrain %in% c("bev", "phev") & range > 0 ~ range),
      charge_depleting_range_mi = case_when(powertrain == "phev" ~ epa_electric_mi),
      all_electric_range_mi = case_when(
        powertrain == "bev" ~ epa_electric_mi,
        powertrain == "phev" & !is.na(epa_listing_electric_mi) ~ epa_listing_electric_mi,
        powertrain == "phev" & !phevBlended ~ epa_electric_mi
      )
    )
  stopifnot(
    all(is.na(out$afdc_page) | (out$afdc_electric_mi == out$epa_electric_mi &
                                out$afdc_total_mi == out$total_range_mi)),
    all(is.na(out$epa_listing_electric_mi) |
          (out$epa_listing_electric_mi >= 0 &
             out$epa_listing_electric_mi <= out$charge_depleting_range_mi))
  )
  add_manual_values(out, read_manual_values())
}
