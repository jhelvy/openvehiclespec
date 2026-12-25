library(dplyr)
library(stringr)

# The published file to compare with is a commit, so rebuilding cannot move it.
read_previous <- function(name, path = "data-raw/previous-release.txt") {
  if (!file.exists(path)) return(NULL)
  commit <- readLines(path)
  stopifnot(length(commit) == 1L, str_detect(commit, "^[0-9a-f]{40}$"))
  files <- suppressWarnings(
    system2("git", c("ls-tree", "--name-only", commit, "data/", "data-raw/output/"),
            stdout = TRUE, stderr = FALSE)
  )
  if (!length(files)) {
    stop("Cannot read the previous release ", commit, ". Fetch it with git, or delete ", path,
         " to report a first release.")
  }
  # Releases before the move to an R package kept the files in data/.
  file <- intersect(str_c(c("data-raw/output/", "data/"), name, ".parquet"), files)
  if (!length(file)) return(NULL)
  tmp <- tempfile(fileext = ".parquet")
  on.exit(unlink(tmp))
  stopifnot(system2("git", c("show", str_c(commit, ":", file)), stdout = tmp) == 0)
  arrow::read_parquet(tmp, mmap = FALSE)
}

md_table <- function(data) {
  if (nrow(data) == 0) return("None.")
  number <- vapply(data, is.numeric, logical(1))
  cells <- lapply(data, function(x) {
    if (is.numeric(x)) x <- format(x, big.mark = ",", trim = TRUE, scientific = FALSE)
    x <- str_replace_all(as.character(x), fixed("|"), "\\|")
    if_else(is.na(x) | x == "NA", "", x)
  })
  row <- function(x) str_c("| ", str_c(x, collapse = " | "), " |")
  c(row(names(data)), row(if_else(number, "---:", "---")),
    str_c("| ", do.call(str_c, c(unname(cells), sep = " | ")), " |"))
}

coverage <- function(vehicles, by) {
  vehicles |>
    summarise(
      Records = n(),
      Price = sum(!is.na(msrp_min_usd) | !is.na(listed_msrp_usd)),
      `MSRP or interval` = sum(!is.na(msrp_min_usd)),
      `Total range, plug-ins` = sum(!is.na(total_range_mi)),
      `Charge-depleting range` = sum(!is.na(charge_depleting_range_mi)),
      `All-electric range` = sum(!is.na(all_electric_range_mi)),
      `Fuel range, others` = sum(!is.na(carsheet_range_mi)),
      Horsepower = sum(!is.na(carsheet_horsepower)),
      `Battery kWh` = sum(!is.na(evcompare_battery_kwh) | !is.na(afdc_battery_kwh)),
      .by = all_of(by)
    ) |>
    arrange(.data[[by]])
}

# Missing on both sides is unchanged. Compare text so a new type cannot fail.
field_changes <- function(old, new, fields) {
  old <- old[match(new$id, old$id), ]
  fields <- fields[!vapply(fields, function(f) identical(old[[f]], new[[f]]), logical(1))]
  empty <- tibble(id = integer(), field = character(), before = character(), after = character())
  lapply(fields, function(field) {
    before <- as.character(old[[field]])
    after <- as.character(new[[field]])
    changed <- coalesce(before != after, is.na(before) != is.na(after))
    tibble(id = new$id[changed], field = field, before = before[changed], after = after[changed])
  }) |>
    bind_rows(empty)
}

compare_releases <- function(old, new, epa_fields) {
  shared <- filter(new, id %in% old$id)
  epa <- field_changes(old, shared, intersect(epa_fields, names(old)))
  derived <- field_changes(old, shared, setdiff(intersect(names(new), names(old)), epa_fields))
  list(
    added = filter(new, !id %in% old$id), removed = filter(old, !id %in% new$id), epa = epa,
    # The same EPA record can only change through new evidence or matching rules.
    rules = filter(derived, !id %in% epa$id), revised = filter(derived, id %in% epa$id),
    new_fields = setdiff(names(new), names(old)), dropped_fields = setdiff(names(old), names(new))
  )
}

count_changes <- function(changes) {
  changes |>
    summarise(Gained = sum(is.na(before)), Lost = sum(is.na(after)),
              Changed = sum(!is.na(before) & !is.na(after)), .by = field) |>
    rename(Field = field)
}

vehicle_label <- function(vehicles) {
  transmute(vehicles, id, ID = as.character(id), Vehicle = str_c(year, make, model, sep = " "))
}

money <- function(low, high = low) {
  dollars <- function(x) str_c("$", format(x, big.mark = ",", trim = TRUE, scientific = FALSE))
  if_else(low == high, dollars(low), str_c(dollars(low), "–", dollars(high)))
}

change_section <- function(changes, vehicles) {
  if (is.null(changes)) return("This is the first release, so there is nothing to compare.")
  prices <- c("msrp_min_usd", "msrp_max_usd", "listed_msrp_usd", "electric_range_mi",
              "all_electric_range_mi")
  detail <- bind_rows(changes$rules, changes$revised) |>
    filter(field %in% prices, !is.na(before)) |>
    inner_join(vehicle_label(vehicles), join_by(id)) |>
    arrange(id, field) |>
    transmute(ID, Vehicle, Field = field, Before = before, After = coalesce(after, "missing"))
  names_of <- function(x) if (length(x)) str_c("`", x, "`", collapse = ", ") else "none"
  c(
    "### EPA population", "",
    str_c("- New EPA IDs: ", nrow(changes$added)),
    str_c("- Removed EPA IDs: ", nrow(changes$removed)),
    str_c("- IDs with revised EPA fields: ", n_distinct(changes$epa$id)), "",
    "### Evidence and matching rules", "",
    str_c("Values added to EPA records that did not change. New fields: ",
          names_of(changes$new_fields), ". Dropped fields: ", names_of(changes$dropped_fields), "."), "",
    md_table(count_changes(changes$rules)), "",
    "### Values on revised EPA records", "",
    md_table(count_changes(changes$revised)), "",
    "### Lost or changed prices and electric ranges", "",
    md_table(detail)
  )
}

trim_coverage <- function(vehicles, trims, by) {
  vehicles |>
    select(id, all_of(by)) |>
    left_join(mutate(trims, listed = TRUE), join_by(id)) |>
    summarise(
      Vehicles = n_distinct(id), `With trims` = n_distinct(id[!is.na(listed)]),
      Trims = sum(!is.na(listed)), Horsepower = sum(!is.na(horsepower)),
      `Curb weight` = sum(!is.na(curb_weight_lbs)), `Battery kWh` = sum(!is.na(battery_kwh)),
      .by = all_of(by)
    ) |>
    arrange(.data[[by]])
}

trim_changes <- function(trims, previous) {
  if (is.null(previous)) return("The previous release has no trims file.")
  shared <- inner_join(previous, trims, join_by(ovs_id), suffix = c(".old", ".new"))
  c(
    str_c("- New trims: ", sum(!trims$ovs_id %in% previous$ovs_id)),
    str_c("- Trims no longer listed: ", sum(!previous$ovs_id %in% trims$ovs_id)),
    str_c("- Changed MSRPs: ", sum(shared$msrp_usd.old != shared$msrp_usd.new))
  )
}

quality_report <- function(vehicles, trims, previous, previous_trims, epa_fields) {
  changes <- if (!is.null(previous)) compare_releases(previous, vehicles, epa_fields)
  plugins <- filter(vehicles, powertrain %in% c("bev", "phev"))
  unpriced <- plugins |> filter(is.na(match_method)) |> arrange(make, year, id)
  waiting <- if (is.null(changes)) vehicles[0, ] else filter(changes$added, is.na(match_method))
  ambiguous <- filter(vehicles, carsheet_n > 1, is.na(carsheet_trim))
  widest <- ambiguous |>
    filter(msrp_source == "carsheet") |>
    mutate(spread = msrp_max_usd - msrp_min_usd) |>
    arrange(desc(spread), id) |>
    head(20)
  observations <- price_observations(vehicles) |>
    mutate(price = str_c(source, " ", money(low, high))) |>
    summarise(Prices = str_c(price, collapse = ", "), .by = id)
  conflicts <- vehicles |> filter(msrp_conflict) |> arrange(make, year, id)
  ranges <- vehicles |> filter(range_conflict) |> arrange(make, year, id)

  c(
    "# Data quality report", "",
    "Generated by [data-raw/code/build.R](code/build.R). Do not edit. The [dictionary](dictionary.csv)",
    "defines each field.", "",
    str_c("The file has ", format(nrow(vehicles), big.mark = ","), " EPA records and ",
          ncol(vehicles), " columns. ", format(nrow(plugins), big.mark = ","), " records are plug-ins and ",
          nrow(unpriced), " of those have no price."), "",
    "## Changes since the previous release", "", change_section(changes, vehicles), "",
    "### Trims", "", trim_changes(trims, previous_trims), "",
    "## New EPA IDs awaiting matches", "",
    str_c(nrow(waiting), " new records have no price."), "",
    md_table(select(vehicle_label(waiting), -id)), "",
    "## Coverage by powertrain", "", md_table(rename(coverage(vehicles, "powertrain"), Powertrain = 1)), "",
    "## Coverage by model year", "",
    md_table(coverage(mutate(vehicles, `Model year` = as.character(year)), "Model year")), "",
    "## Coverage by make", "", md_table(rename(coverage(vehicles, "make"), Make = 1)), "",
    "## Trims by powertrain", "",
    str_c("[trims.parquet](output/trims.parquet) has ", format(nrow(trims), big.mark = ","), " trims for ",
          format(n_distinct(trims$id), big.mark = ","), " vehicles. Every trim has an MSRP."), "",
    md_table(rename(trim_coverage(vehicles, trims, "powertrain"), Powertrain = 1)), "",
    "## Trims by model year", "",
    md_table(trim_coverage(mutate(vehicles, `Model year` = as.character(year)), trims, "Model year")), "",
    "## Match quality by powertrain", "",
    md_table(vehicles |> filter(!is.na(match_method)) |>
               count(Powertrain = powertrain, Method = match_method, Quality = match_quality,
                     name = "Records")), "",
    "## Ambiguous CarSheet links", "",
    str_c(format(nrow(ambiguous), big.mark = ","), " records match several CarSheet trims. ",
          "The 20 widest selected intervals follow."), "",
    md_table(count(ambiguous, Powertrain = powertrain, name = "Records")), "",
    md_table(widest |> inner_join(vehicle_label(widest), join_by(id)) |>
               transmute(ID, Vehicle, Trims = carsheet_n, MSRP = money(msrp_min_usd, msrp_max_usd))), "",
    "## Unexplained price differences", "",
    md_table(vehicle_label(conflicts) |> inner_join(observations, join_by(id)) |> select(-id)), "",
    "## Range conflicts", "",
    "These EPA listings report more electric-only miles than charge-depleting miles.", "",
    md_table(select(vehicle_label(ranges), -id)), "",
    "## Plug-ins without a price", "", md_table(select(vehicle_label(unpriced), -id))
  )
}
