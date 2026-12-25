library(dplyr)
library(stringr)

# Mobile comparisons repeat the heading for each car. Never search the whole
# page for a price, even when the requested model appears first.
parse_listing <- function(html, vehicle) {
  doc <- rvest::read_html(charToRaw(html), encoding = "UTF-8")
  headings <- rvest::html_elements(doc, "h2")
  titles <- rvest::html_text2(headings) |>
    str_remove("Delete vehicle\\s*$") |>
    str_squish()
  target <- with(vehicle, str_squish(paste(year, make, model)))
  index <- which(titles == target)
  if (length(index) != 1L) stop("Missing or ambiguous vehicle heading")
  xml2::xml_add_sibling(headings, "p", "|||", .where = "before")
  sections <- str_split_1(rvest::html_text2(doc), fixed("|||"))
  listing_fields(str_squish(sections[index + 1L]), vehicle)
}

listing_fields <- function(section, vehicle) {
  unit <- if (vehicle$powertrain %in% c("bev", "fcev")) "mpge" else "mpg"
  stopifnot(str_count(section, "EPA Fuel Economy") == 1L,
            str_detect(section, paste0("Combined: *", vehicle$comb08, " ", unit, "\\b")))
  if (vehicle$powertrain == "bev") {
    # The archive supplies BEV miles. Use the listing distance to verify the variant.
    stopifnot(str_count(section, "All-Electric Range") == 1L,
              str_detect(section, paste0("All-Electric Range: *", vehicle$range, " miles\\b")))
  }
  low <- high <- electric <- NA_real_
  if (str_detect(section, "MSRP")) {
    dollars <- "\\$([1-9]\\d{0,2}(?:,\\d{3})+|[1-9]\\d+)"
    pattern <- str_c("MSRP: *", dollars, "(?: *[-–] *", dollars, ")? *EPA Fuel Economy")
    prices <- str_match(section, pattern)[1, 2:3] |>
      str_remove_all(",") |>
      as.numeric()
    low <- prices[1]
    high <- coalesce(prices[2], low)
    stopifnot(str_count(section, "MSRP") == 1L, low <= high)
  }
  if (vehicle$powertrain == "phev") {
    stopifnot(str_detect(section, paste0("Total Range: *", vehicle$range, " miles\\b")))
    blended <- str_detect(section, "Blended Gasoline/Electric Range")
    if (blended) {
      miles <- str_match(section, "Blended Gasoline/Electric Range: *(\\d+) miles")[1, 2]
      stopifnot(miles == vehicle$rangeA)
    }
    if (str_detect(section, "(?<![-/])Electric Range")) {
      pattern <- "(?<![-/])Electric Range: *(?:0 *[-–] *)?(\\d+) miles"
      electric <- as.numeric(str_match(section, pattern)[1, 2])
      stopifnot(!is.na(electric), str_count(section, pattern) == 1L)
    }
  }
  row <- vehicle |>
    select(id, year, make, model) |>
    mutate(epa_listing_min_usd = low, epa_listing_max_usd = high,
           epa_listing_electric_mi = electric)
  # Keep a supported price even if the two published ranges conflict.
  if (!is.na(electric) && electric > as.numeric(vehicle$rangeA)) {
    row$epa_listing_electric_mi <- NA_real_
    attr(row, "detail") <- "Withheld electric-only range above charge-depleting range"
  }
  row
}

fetch_listing <- function(url) {
  httr2::request(url) |>
    httr2::req_user_agent("OpenVehicleSpecs (https://github.com/jhelvy/openvehiclespec)") |>
    httr2::req_throttle(capacity = 1, fill_time_s = 1) |>
    httr2::req_timeout(30) |>
    httr2::req_perform() |>
    httr2::resp_body_string()
}

write_listings <- function(rows, path) {
  tmp <- tempfile(tmpdir = dirname(path))
  writeLines(paste(names(rows), collapse = ","), tmp)
  write.table(arrange(rows, id), tmp, append = TRUE, col.names = FALSE,
              row.names = FALSE, sep = ",", na = "", qmethod = "double")
  stopifnot(file.rename(tmp, path))
}

collect_listings <- function(vehicles, path, cache, fetch = fetch_listing, limit = Inf) {
  dir.create(cache, recursive = TRUE, showWarnings = FALSE)
  old <- readr::read_csv(path, col_types = "iiccddd")
  readr::stop_for_problems(old)
  stopifnot(!anyDuplicated(old$id), !anyDuplicated(vehicles$id))
  changes <- vector("list", nrow(vehicles))
  log <- tibble(
    id = vehicles$id,
    url = paste0("https://www.fueleconomy.gov/m/m.do?action=vehicles&id=", id),
    status = NA_character_, detail = NA_character_
  )
  requests <- failures <- 0L
  for (i in seq_len(nrow(vehicles))) {
    if (requests >= limit || failures >= 3L) break
    v <- vehicles[i, ]
    file <- file.path(cache, paste0(v$id, ".json"))
    previous <- old[old$id == v$id, ]
    if (file.exists(file)) {
      entry <- jsonlite::read_json(file)
      if (identical(entry$modifiedOn, v$modifiedOn) &&
          (nrow(previous) || entry$status == "no_fields")) {
        log$status[i] <- "cached"
        next
      }
    }
    requests <- requests + 1L
    row <- tryCatch({
      html <- fetch(log$url[i])
      parse_listing(html, v)
    }, error = identity)
    if (inherits(row, "error")) {
      log$status[i] <- "failed"
      log$detail[i] <- conditionMessage(row)
      failures <- failures + 1L
      next
    }
    failures <- 0L
    if (!is.null(attr(row, "detail"))) log$detail[i] <- attr(row, "detail")
    if (nrow(previous) && any(!is.na(previous) & (is.na(row) | previous != row))) {
      log$status[i] <- "review"
      log$detail[i] <- "Existing evidence changed or disappeared"
      next
    }
    if (is.na(row$epa_listing_min_usd) && is.na(row$epa_listing_electric_mi)) {
      log$status[i] <- "no_fields"
    } else {
      log$status[i] <- "saved"
      changes[[i]] <- row
    }
    tmp <- tempfile(tmpdir = cache)
    jsonlite::write_json(
      list(id = v$id, url = log$url[i], retrieved = Sys.Date(), status = log$status[i],
           modifiedOn = v$modifiedOn, html = html), tmp, auto_unbox = TRUE
    )
    stopifnot(file.rename(tmp, file))
  }
  updates <- bind_rows(changes)
  if (nrow(updates)) write_listings(rows_upsert(old, updates, by = "id"), path)
  filter(log, !is.na(status))
}

listing_targets <- function(vehicles, scope) {
  switch(scope,
    pilot = ,
    "bev-review" = {
      reviewed <- readr::read_csv("data-raw/epa-listings-review.csv", show_col_types = FALSE) |>
        filter(batch == .env$scope)
      stopifnot(nrow(reviewed) > 0, all(reviewed$id %in% vehicles$id))
      filter(vehicles, id %in% reviewed$id)
    },
    plugins = filter(vehicles, powertrain %in% c("phev", "bev")),
    all = filter(vehicles, year >= 2010),
    stop("Choose pilot, bev-review, plugins or all")
  )
}
