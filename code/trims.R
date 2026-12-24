library(dplyr)
library(stringr)

# Manufacturer labels often repeat the model and drive in the vehicle file.
trim_label <- function(trim, base_model) {
  label <- str_remove(trim, " (?:AWD|FWD|RWD|4WD)$")
  if_else(label == base_model, "Base", str_remove(label, str_c("^", str_escape(base_model), " ")))
}

# One source must name every trim it links to the EPA ID without repeating a
# label. CarSheet must also match all ratings, and no other ID can claim a trim.
find_trims <- function(vehicles, cars, evs, manufacturer) {
  unpack <- function(column) {
    linked <- filter(vehicles, !is.na(.data[[column]]), !is.na(msrp_min_usd))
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
  models <- select(vehicles, id, baseModel)
  evcompare <- unpack("evcompare_ids") |>
    inner_join(select(evs, id, trim, msrp, usableKwh), join_by(source_id == id)) |>
    inner_join(models, join_by(id)) |>
    mutate(trim = trim_label(trim, baseModel), eligible = TRUE)
  evidence <- bind_rows(
    manufacturer = manufacturer |>
      select(id, trim, msrp) |>
      inner_join(models, join_by(id)) |>
      mutate(trim = trim_label(trim, baseModel), eligible = TRUE),
    evcompare = evcompare, carsheet = carsheet, .id = "source"
  ) |>
    mutate(key = name_key(trim), rank = match(source, c("manufacturer", "evcompare", "carsheet")))

  # The preferred source defines the trims. Others can only describe them.
  defining <- evidence |>
    filter(all(eligible), !anyNA(key), n_distinct(key) == n(), .by = c(id, source)) |>
    filter(rank == min(rank), .by = id) |>
    select(id, key, trim, defined = rank)
  evidence |>
    inner_join(defining, join_by(id, key), suffix = c(".source", "")) |>
    filter(rank == defined | n() == 1, .by = c(id, key, source)) |>
    arrange(id, defined, rank) |>
    summarise(
      trim = first(trim), msrp_usd = as.numeric(first(msrp)),
      horsepower = first(horsepower, na_rm = TRUE),
      curb_weight_lbs = first(curb_weight_lbs, na_rm = TRUE),
      battery_kwh = first(usableKwh, na_rm = TRUE),
      sources = str_c(source, collapse = "|"), .by = c(id, key)
    ) |>
    arrange(id, msrp_usd, key) |>
    select(-key)
}

read_registry <- function(path = "data-raw/ovs-registry.csv") {
  rows <- readr::read_csv(
    path, col_types = readr::cols(epa_id = "i", retired = "D", .default = "c")
  )
  readr::stop_for_problems(rows)
  rows
}

# IDs follow the EPA ID and trim name. They never depend on order or price.
# A trim that drops out keeps its ID in case the evidence returns.
update_registry <- function(trims, registry) {
  rows <- trims |> transmute(epa_id = id, trim, key = name_key(trim))
  known <- registry |> mutate(key = name_key(trim))
  successors <- unlist(str_split(na.omit(registry$successors), fixed("|")))
  stopifnot(
    !anyNA(rows$key), !anyDuplicated(rows[c("epa_id", "key")]),
    !anyDuplicated(known$ovs_id), !anyDuplicated(known[c("epa_id", "key")]),
    all(str_detect(known$ovs_id, "^OVS-\\d{6}$")), all(successors %in% known$ovs_id)
  )
  new <- rows |> anti_join(known, join_by(epa_id, key)) |> arrange(epa_id, key)
  # A new name beside a missing one may be the same trim under another label.
  renamed <- known |>
    filter(is.na(retired)) |>
    anti_join(rows, join_by(epa_id, key)) |>
    semi_join(new, join_by(epa_id))
  returned <- known |> filter(!is.na(retired)) |> semi_join(rows, join_by(epa_id, key))
  unclear <- bind_rows(renamed, returned)
  if (nrow(unclear) > 0) {
    stop("Trims need review in the registry: ",
         str_c(unclear$epa_id, "/", unclear$trim, collapse = ", "))
  }
  last <- max(0L, as.integer(str_remove(registry$ovs_id, "OVS-")))
  bind_rows(registry, new |> transmute(
    ovs_id = sprintf("OVS-%06d", last + row_number()), epa_id, trim,
    retired = as.Date(rep(NA, n())), successors = rep(NA_character_, n())
  ))
}

add_ovs_ids <- function(trims, registry) {
  ids <- transmute(registry, ovs_id, id = epa_id, key = name_key(trim))
  trims |>
    mutate(key = name_key(trim)) |>
    left_join(ids, join_by(id, key), relationship = "one-to-one", unmatched = "drop") |>
    select(ovs_id, id, trim, msrp_usd, horsepower, curb_weight_lbs, battery_kwh, sources)
}
