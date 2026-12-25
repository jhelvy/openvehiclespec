library(dplyr)
library(stringr)

bound_sources <- c("manufacturer", "evcompare", "carsheet", "epa_listing")
starting_sources <- c("driveclean", "afdc", "insideevs", "cars_com", "cargurus")

# One row per published price that applies to the configuration. The common
# CarSheet starting price ignores wheels and options, so it is not comparable.
price_observations <- function(vehicles) {
  bounds <- lapply(bound_sources, function(source) {
    key <- if (source %in% c("evcompare", "carsheet")) str_c(source, "_msrp") else source
    transmute(vehicles, id, source = .env$source, starting = FALSE,
              low = .data[[str_c(key, "_min_usd")]], high = .data[[str_c(key, "_max_usd")]])
  })
  starting <- lapply(starting_sources, function(source) {
    key <- str_c(source, if (source == "driveclean") "_msrp_usd" else "_base_msrp_usd")
    transmute(vehicles, id, source = .env$source, starting = TRUE,
              low = .data[[key]], high = .data[[key]])
  })
  bind_rows(bounds, starting) |> filter(!is.na(low))
}

# Two starting prices should be equal. Otherwise the intervals should overlap.
compare_prices <- function(observations) {
  observations |>
    inner_join(observations, join_by(id), relationship = "many-to-many") |>
    filter(source.x < source.y) |>
    mutate(differs = if_else(starting.x & starting.y, low.x != low.y,
                             low.x > high.y | low.y > high.x)) |>
    summarise(
      differs = any(differs), observed_min_usd = min(low.x, low.y),
      observed_max_usd = max(high.x, high.y), .by = id
    )
}

read_price_review <- function() {
  rows <- readr::read_csv(
    "data-raw/price-review.csv",
    col_types = readr::cols(id = "i", year = "i", observed_min_usd = "d",
                            observed_max_usd = "d", reviewed_date = "D", .default = "c")
  )
  readr::stop_for_problems(rows)
  rows
}

# An explanation applies only while the prices it describes stay the same.
review_prices <- function(vehicles, comparisons, review) {
  stopifnot(
    !anyDuplicated(review$id), !anyNA(review$reviewed_date),
    all(review$explanation %in% c("destination", "price_date", "options", "trim")),
    all(str_detect(review$note, "\\S")), all(str_detect(review$source_url, "^https?://\\S+$"))
  )
  stale <- review |>
    anti_join(
      comparisons |> filter(differs) |> inner_join(vehicles, join_by(id)),
      join_by(id, year, make, model, observed_min_usd, observed_max_usd)
    )
  if (nrow(stale) > 0) {
    stop("Price reviews no longer match the observed prices: ", str_c(stale$id, collapse = ", "))
  }
  comparisons |> transmute(id, msrp_conflict = differs & !id %in% review$id)
}

# These listings reported more electric-only miles than charge-depleting miles.
withheld_ranges <- function(listing_review) {
  listing_review |>
    filter(str_detect(note, "^Withheld \\d+ electric-only miles above")) |>
    distinct(id) |>
    pull(id)
}

add_quality <- function(vehicles) {
  listing_review <- readr::read_csv("data-raw/epa-listings-review.csv", show_col_types = FALSE)
  crosswalk <- read_crosswalk()
  review <- read_price_review()
  manufacturer_trims <- count(read_records("data-raw/manufacturer.csv"), id, name = "manufacturer_n")
  observations <- price_observations(vehicles)
  conflicts <- review_prices(vehicles, compare_prices(observations), review)
  withheld <- withheld_ranges(listing_review)

  # Count sources that repeat the selected interval or its starting price.
  supporting <- observations |>
    inner_join(
      transmute(vehicles, id, selected_low = coalesce(msrp_min_usd, listed_msrp_usd),
                selected_high = coalesce(msrp_max_usd, listed_msrp_usd)),
      join_by(id)
    ) |>
    filter(low == selected_low, starting | high == selected_high) |>
    count(id, name = "supporting")

  vehicles |>
    left_join(manufacturer_trims, join_by(id), relationship = "one-to-one") |>
    left_join(conflicts, join_by(id), relationship = "one-to-one") |>
    left_join(supporting, join_by(id), relationship = "one-to-one") |>
    mutate(
      selected = coalesce(msrp_source, listed_msrp_source),
      match_method = case_when(
        selected %in% c("evcompare", "driveclean", "epa_listing") ~ "epa_id",
        selected == "carsheet" & str_starts(carsheet_match, "reviewed") ~ "crosswalk",
        selected == "carsheet" ~ carsheet_match,
        selected == "carsheet_variant" ~ "trim",
        !is.na(selected) ~ "curated"
      ),
      match_quality = case_when(
        match_method == "epa_id" | selected == "afdc" ~ "exact",
        match_method == "curated" ~ "reviewed",
        match_method == "trim" ~ "partial",
        selected == "carsheet" ~ carsheet_ratings
      ),
      msrp_type = case_when(
        is.na(selected) ~ NA,
        is.na(msrp_source) ~ "starting",
        is.na(msrp_usd) ~ "interval",
        (msrp_source == "manufacturer" & manufacturer_n == 1) |
          (msrp_source == "evcompare" & evcompare_n == 1) |
          (msrp_source == "carsheet" & carsheet_n == 1) ~ "trim",
        .default = "common"
      ),
      # A CarSheet starting price or an individual observation supports only itself.
      msrp_n_sources = if_else(is.na(selected), NA, coalesce(supporting, 1L)),
      range_conflict = case_when(
        id %in% withheld ~ TRUE,
        !is.na(electric_range_mi) & (
          !is.na(afdc_electric_mi) | evcompare_n > 0 | !is.na(epa_listing_electric_mi) |
            coalesce(carsheet_electric_mi == epa_electric_mi, FALSE) |
            coalesce(carsheet_electric_mi == all_electric_range_mi, FALSE)
        ) ~ FALSE
      ),
      manually_reviewed = case_when(
        match_method %in% c("curated", "crosswalk") | selected == "driveclean" ~ TRUE,
        !is.na(selected) ~ id %in% c(review$id, crosswalk$epa_id) |
          (selected == "epa_listing" & id %in% listing_review$id)
      )
    ) |>
    select(-carsheet_ratings, -manufacturer_n, -supporting, -selected) |>
    relocate(msrp_conflict, .after = msrp_n_sources)
}
