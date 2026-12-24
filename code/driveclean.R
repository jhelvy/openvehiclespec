library(dplyr)
library(stringr)

# DriveClean's own fuel type lists, newest vehicles first.
driveclean_fuels <- c(bev = 34978, phev = 34977, hybrid = 41693, gasoline = 34974)

parse_driveclean <- function(html) {
  cards <- rvest::read_html(charToRaw(html), encoding = "UTF-8") |>
    rvest::html_elements("article")
  if (!length(cards)) stop("No vehicles found. The site may have refused the request or changed.")
  field <- function(name) {
    rvest::html_element(cards, paste0(".field--name-field-", name, " .field__item"))
  }
  text <- function(name) str_squish(rvest::html_text2(field(name)))
  rows <- tibble(
    id = suppressWarnings(as.integer(text("id"))), year = as.integer(text("year")),
    make = text("make"), model = text("model"), fuel = text("fueltype"),
    driveclean_msrp_usd = na_if(as.numeric(rvest::html_attr(field("msrp"), "content")), 0),
    electric_range_mi = as.numeric(text("electric-range")),
    total_range_mi = as.numeric(text("total-range")),
    driveclean_url = paste0(
      "https://driveclean.ca.gov",
      rvest::html_attr(rvest::html_element(cards, "h2 a"), "href")
    )
  )
  if (anyNA(rows$id)) stop("Vehicle without an EPA ID")
  rows
}

# Check the rules that apply to every crawler. Ignoring Allow lines errs on the
# side of stopping.
driveclean_allowed <- function(robots, path) {
  lines <- str_split_1(robots, "\r?\n") |> str_remove("#.*") |> str_squish()
  lines <- lines[lines != ""]
  agent <- str_match(lines, regex("^user-agent: *(.*)$", ignore_case = TRUE))[, 2]
  starts <- !is.na(agent) & is.na(lag(agent))
  group <- cumsum(starts)
  rules <- lines[group %in% group[agent %in% "*"]] |>
    str_match(regex("^disallow: *(.+)$", ignore_case = TRUE))
  rules <- rules[!is.na(rules[, 2]), 2]
  patterns <- str_replace_all(rules, "([.?+()\\[\\]{}|\\\\^])", "\\\\\\1") |>
    str_replace_all(fixed("*"), ".*")
  !any(str_detect(path, str_c("^", patterns)))
}

fetch_driveclean <- function(url) {
  httr2::request(url) |>
    httr2::req_user_agent("R httr2 script for vehicle price research") |>
    httr2::req_throttle(capacity = 1, fill_time_s = 5) |>
    httr2::req_timeout(60) |>
    httr2::req_perform() |>
    httr2::resp_body_string()
}

# Save each page so that an interrupted run continues where it stopped.
collect_driveclean <- function(fuels, cache, fetch = fetch_driveclean, limit = Inf) {
  stopifnot(fuels %in% names(driveclean_fuels))
  dir.create(cache, recursive = TRUE, showWarnings = FALSE)
  robots <- fetch("https://driveclean.ca.gov/robots.txt")
  rows <- list()
  requests <- 0L
  complete <- TRUE
  for (fuel in fuels) {
    page <- 0L
    repeat {
      file <- file.path(cache, sprintf("%s-%04d.html", fuel, page))
      if (file.exists(file)) {
        html <- readr::read_file(file)
        parsed <- parse_driveclean(html)
      } else {
        if (requests >= limit) {
          complete <- FALSE
          break
        }
        path <- paste0("/taxonomy/term/", driveclean_fuels[[fuel]], "?page=", page)
        if (!driveclean_allowed(robots, path)) stop("robots.txt does not allow ", path)
        requests <- requests + 1L
        html <- fetch(paste0("https://driveclean.ca.gov", path))
        parsed <- parse_driveclean(html)
        readr::write_file(html, file)
      }
      rows <- c(rows, list(parsed))
      if (!str_detect(html, 'rel="next"')) break
      page <- page + 1L
    }
  }
  # The list can shift between requests and repeat a vehicle.
  out <- distinct(bind_rows(rows), id, .keep_all = TRUE)
  attr(out, "complete") <- complete
  out
}

review_driveclean <- function(rows, epa, saved) {
  rows |>
    left_join(select(epa, id, epa_year = year, epa_make = make, epa_model = model), join_by(id)) |>
    left_join(select(saved, id, saved_msrp_usd = driveclean_msrp_usd), join_by(id)) |>
    mutate(status = case_when(
      is.na(epa_year) ~ "not_in_epa",
      year != epa_year | make != epa_make | model != epa_model ~ "name_differs",
      is.na(driveclean_msrp_usd) ~ "no_price",
      is.na(saved_msrp_usd) ~ "new",
      driveclean_msrp_usd == saved_msrp_usd ~ "same",
      .default = "changed"
    )) |>
    select(-epa_year)
}
