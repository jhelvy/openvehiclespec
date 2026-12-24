read_epa <- function(path) {
  data <- readr::read_csv(
    path,
    col_types = readr::cols(
      id = "i", year = "i", cylinders = "i", tCharger = "c", rangeA = "c"
    ),
    guess_max = Inf, trim_ws = FALSE
  )
  readr::stop_for_problems(data)
  stopifnot(
    all(c("id", "year", "model", "make", "atvType", "rangeA", "phevComb") %in% names(data)),
    !anyNA(data$id), !anyDuplicated(data$id), !anyNA(data$year), min(data$year) == 1984
  )
  data
}

# Preserve the fields used for matching and for the public data file.
extract_evcompare <- function(feed) {
  stopifnot(feed$license == "CC0-1.0", feed$count > 0, nrow(feed$models) == feed$count)
  feed$models <- dplyr::transmute(
    feed$models, id, make, model, modelYear, trim, drivetrain, msrp,
    epaMiles = range$epaMiles, source = range$source,
    epaWindowSticker = links$epaWindowSticker,
    usableKwh = battery$usableKwh, maxDcKw = charging$maxDcKw
  )
  feed[c("generatedAt", "license", "count", "models")]
}

# The dual-motor Polestar 3 carries the single motor's price. Drop it until the
# feed corrects it.
read_evcompare <- function() {
  feed <- jsonlite::read_json("data-raw/evcompare.json", simplifyVector = TRUE)
  wrong <- feed$models$id == "polestar-3-2025-long-range-dual-motor-awd" &
    feed$models$msrp %in% 67500
  feed$models$msrp[wrong] <- NA
  feed
}
