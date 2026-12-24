library(dplyr)
library(stringr)

# Prices rejected in the matching.md reviews. Never add these back from a page.
driveclean_excluded <- c(
  46305:46308, 46311, # Lucid
  46939:46941, 48308, 48309, 48335:48337, # BMW
  47217, 48446, 48448:48450, 47224, 47225, 48668, # Ferrari, Volvo, Land Rover
  47478:47481, 48440:48443, 45017, 45196, 49092, # Rolls-Royce, Tesla, Hyundai
  48682, 49030, # Audi, Mazda
  46025, 48342 # Porsche, Chevrolet
)

# Prices accepted in the matching.md reviews although the published ranges differ.
driveclean_reviewed <- c(46951, 46954, 47503, 48724:48726, 49004, 49129)

# Read a "Specs & Trims" page saved from a browser. The page has no EPA ID.
read_driveclean <- function(html) {
  doc <- rvest::read_html(charToRaw(html), encoding = "UTF-8")
  settings <- rvest::html_element(doc, "script[data-drupal-selector=drupal-settings-json]") |>
    rvest::html_text()
  cards <- rvest::html_elements(doc, ".views-col:has(.views-field-field-model)")
  if (is.na(settings) || !length(cards)) stop("Not a DriveClean Specs & Trims page")
  query <- jsonlite::fromJSON(settings)$path$currentQuery
  text <- function(name) {
    rvest::html_element(cards, paste0(".views-field-field-", name, " .field-content")) |>
      rvest::html_text() |>
      str_squish()
  }
  # Plug-in hybrids show gasoline ratings in place of MPGe.
  ratings <- coalesce(text("combe"), text("highway08")) |>
    str_match("^(\\d+) City / (\\d+) Hwy / (\\d+) Comb$")
  tibble(
    year = as.integer(query$year), make = query$make, model = text("model"),
    driveclean_msrp_usd = as.numeric(na_if(str_remove_all(text("msrp"), "[$,]"), "-")),
    range = as.numeric(str_remove(text("electric-range"), " miles$")),
    city08 = as.numeric(ratings[, 2]), highway08 = as.numeric(ratings[, 3]),
    comb08 = as.numeric(ratings[, 4]),
    driveclean_url = str_glue(
      "https://driveclean.ca.gov/vehicle-specs-trims?make={URLencode(query$make)}",
      "&model={URLencode(query$model)}&year={query$year}&fuel={query$fuel}"
    ) |> as.character()
  )
}

# Accept a name only if EPA's range and all three ratings agree. The page gives
# charge-depleting miles for plug-in hybrids.
match_driveclean <- function(rows, epa, saved) {
  epa <- epa |>
    transmute(id, year, make, model, driveclean_model = str_squish(model),
              epa_range = if_else(atvType %in% "Plug-in Hybrid", as.numeric(rangeA), range),
              epa_city = city08, epa_highway = highway08, epa_comb = comb08)
  rows |>
    rename(driveclean_model = model) |>
    mutate(card = row_number()) |>
    left_join(epa, join_by(year, make, driveclean_model), relationship = "many-to-many") |>
    mutate(agrees = (range == epa_range | id %in% driveclean_reviewed) & city08 == epa_city &
             highway08 == epa_highway & comb08 == epa_comb) |>
    filter(coalesce(agrees, FALSE) | !any(agrees, na.rm = TRUE), .by = card) |>
    left_join(select(saved, id, saved_msrp_usd = driveclean_msrp_usd), join_by(id)) |>
    mutate(status = case_when(
      is.na(id) ~ "not_in_epa",
      n() > 1 ~ "ambiguous",
      id %in% driveclean_excluded ~ "excluded",
      is.na(driveclean_msrp_usd) ~ "no_price",
      is.na(agrees) ~ "check",
      !agrees ~ "ratings_differ",
      is.na(saved_msrp_usd) ~ "new",
      driveclean_msrp_usd == saved_msrp_usd ~ "same",
      .default = "changed"
    ), .by = card) |>
    select(status, id, year, make, model, driveclean_model, driveclean_msrp_usd, saved_msrp_usd,
           range, epa_range, comb08, epa_comb, driveclean_url)
}
