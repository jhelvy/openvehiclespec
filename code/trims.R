library(dplyr)
library(stringr)

# Prototype for ROADMAP step 8. The public file still has one row per EPA ID.

# Only split when one source names every trim, no label repeats and, for
# CarSheet, all ratings match and no other EPA ID claims the same trim.
find_trims <- function(vehicles, cars, evs, manufacturer) {
  unpack <- function(column) {
    linked <- filter(vehicles, !is.na(.data[[column]]))
    source_ids <- str_split(linked[[column]], fixed("|"))
    exact <- linked$match_quality %in% "exact" & !linked$match_method %in% "curated"
    tibble(id = rep(linked$id, lengths(source_ids)), exact = rep(exact, lengths(source_ids)),
           source_id = as.character(unlist(source_ids)))
  }
  carsheet <- unpack("carsheet_ids") |>
    mutate(shared = n() > 1, .by = source_id) |>
    inner_join(select(cars, carsheet_id, trim, msrp, horsepower, curb_weight_lbs),
               join_by(source_id == carsheet_id)) |>
    mutate(eligible = all(exact & !shared), .by = id)
  evcompare <- unpack("evcompare_ids") |>
    inner_join(select(evs, id, trim, msrp, usableKwh), join_by(source_id == id)) |>
    mutate(eligible = TRUE)
  evidence <- bind_rows(
    manufacturer = manufacturer |> semi_join(vehicles, join_by(id)) |>
      select(id, trim, msrp) |> mutate(eligible = TRUE),
    evcompare = evcompare, carsheet = carsheet, .id = "source"
  ) |>
    mutate(key = name_key(trim), rank = match(source, c("manufacturer", "evcompare", "carsheet")))

  # The preferred source defines the trims. Others can only describe them.
  defining <- evidence |>
    filter(all(eligible), n() > 1, !anyNA(key), n_distinct(key) == n(), .by = c(id, source)) |>
    filter(rank == min(rank), .by = id) |>
    select(id, key, trim, defined = rank)
  evidence |>
    inner_join(defining, join_by(id, key), suffix = c(".source", "")) |>
    filter(rank == defined | n() == 1, .by = c(id, key, source)) |>
    arrange(id, defined, rank) |>
    summarise(
      trim = first(trim), trim_msrp_usd = first(msrp),
      trim_sources = str_c(source, collapse = "|"),
      trim_horsepower = first(horsepower, na_rm = TRUE),
      trim_curb_weight_lbs = first(curb_weight_lbs, na_rm = TRUE),
      trim_battery_kwh = first(usableKwh, na_rm = TRUE), .by = c(id, key)
    ) |>
    arrange(id, trim_msrp_usd, key) |>
    select(-key)
}

empty_registry <- function() {
  tibble(ovs_id = character(), epa_id = integer(), trim = character(),
         created = as.Date(character()), retired = as.Date(character()), successors = character())
}

# IDs follow the EPA ID and trim name. They never depend on order or price.
update_registry <- function(rows, registry, date) {
  rows <- rows |> transmute(epa_id = id, trim, key = coalesce(name_key(trim), ""))
  active <- registry |> filter(is.na(retired)) |> mutate(key = coalesce(name_key(trim), ""))
  stopifnot(!anyDuplicated(rows[c("epa_id", "key")]), !anyDuplicated(active[c("epa_id", "key")]))
  new <- rows |> anti_join(active, join_by(epa_id, key)) |> arrange(epa_id, key != "", key)
  gone <- active |> anti_join(rows, join_by(epa_id, key))
  if (nrow(new) == 0 && nrow(gone) == 0) return(registry)

  # A trim can only disappear with its EPA ID or when all siblings merge.
  # Otherwise it may have been renamed, and the registry label needs correcting.
  unclear <- gone |>
    filter(key != "") |>
    semi_join(filter(rows, key != ""), join_by(epa_id))
  if (nrow(unclear) > 0) {
    stop("Missing trims need review: ", str_c(unclear$epa_id, "/", unclear$trim, collapse = ", "))
  }
  last <- max(0, as.integer(str_remove(registry$ovs_id, "OVS-")))
  new <- new |>
    mutate(ovs_id = sprintf("OVS-%06d", as.integer(last) + row_number()), created = date,
           retired = as.Date(NA), successors = NA_character_)
  replaced <- new |>
    semi_join(gone, join_by(epa_id)) |>
    summarise(next_ids = str_c(ovs_id, collapse = "|"), .by = epa_id)
  registry |>
    left_join(replaced, join_by(epa_id)) |>
    mutate(
      retiring = ovs_id %in% gone$ovs_id,
      retired = if_else(retiring, date, retired),
      successors = if_else(retiring, next_ids, successors)
    ) |>
    select(all_of(names(registry))) |>
    bind_rows(select(new, all_of(names(registry))))
}

split_trims <- function(vehicles, trims, registry, date) {
  rows <- vehicles |>
    left_join(trims, join_by(id), relationship = "one-to-many") |>
    mutate(row_scope = if_else(is.na(trim), "configuration", "trim"))
  registry <- update_registry(rows, registry, date)
  ids <- registry |>
    filter(is.na(retired)) |>
    transmute(id = epa_id, key = coalesce(name_key(trim), ""), ovs_id)
  rows <- rows |>
    mutate(key = coalesce(name_key(trim), "")) |>
    left_join(ids, join_by(id, key), relationship = "one-to-one") |>
    select(-key) |>
    relocate(ovs_id, id, year, make, model, row_scope, starts_with("trim"))
  list(rows = rows, registry = registry)
}

# Configuration fields repeat on every trim, so one row per ID restores them.
epa_view <- function(rows) {
  rows |>
    distinct(id, .keep_all = TRUE) |>
    select(-ovs_id, -row_scope, -starts_with("trim"))
}
