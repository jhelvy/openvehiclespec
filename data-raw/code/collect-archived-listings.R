# Fill missing prices from FuelEconomy.gov listings in the End of Term Web
# Archive. Run after a build, then build again:
#
#   Rscript data-raw/code/collect-archived-listings.R
source("data-raw/code/archive.R")
path <- "data-raw/epa-listings.csv"
log_path <- "data-raw/epa-listings-archive.csv"
saved <- readr::read_csv(path, col_types = "iiccddd")
targets <- arrow::read_parquet("data-raw/output/vehicles.parquet") |>
  archive_targets() |>
  filter(!id %in% saved$id)
captures <- bind_rows(lapply(c("2012", "2016", "2020", "2024"), find_captures))
pages <- collect_archived(targets, captures)
found <- filter(pages, !is.na(epa_listing_min_usd))
message(nrow(targets), " vehicles without a price, ", sum(targets$id %in% captures$id), " archived, ",
        nrow(pages), " read, ", nrow(found), " with a price")

write_listings(rows_insert(saved, select(found, all_of(names(saved))), by = "id"), path)
log <- if (file.exists(log_path)) readr::read_csv(log_path, col_types = "icccdd")
found |>
  select(id, captured, url, file, offset, length) |>
  bind_rows(log) |>
  arrange(id) |>
  mutate(across(c(offset, length), \(x) format(x, scientific = FALSE, trim = TRUE))) |>
  readr::write_csv(log_path)
