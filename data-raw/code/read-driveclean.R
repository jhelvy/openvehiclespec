# Add prices from DriveClean "Specs & Trims" pages saved in data-raw/driveclean/.
source("data-raw/code/sources.R")
source("data-raw/code/listings.R")
source("data-raw/code/driveclean.R")
files <- list.files("data-raw/driveclean", "\\.html?$", full.names = TRUE)
if (!length(files)) stop("Save pages from a browser to data-raw/driveclean/ first")
path <- "data-raw/driveclean.csv"
saved <- readr::read_csv(path, show_col_types = FALSE)
rows <- lapply(files, function(file) read_driveclean(readr::read_file(file))) |>
  bind_rows() |>
  distinct() |>
  match_driveclean(read_epa("data-raw/vehicles.csv"), saved)
print(count(rows, make, year, status), n = Inf)
review <- filter(rows, !status %in% c("new", "same"))
if (nrow(review)) print(as.data.frame(select(review, -driveclean_url)), row.names = FALSE)
new <- filter(rows, status == "new") |> select(all_of(names(saved)))
if (nrow(new)) write_listings(rows_insert(saved, new, by = "id"), path)
message("Added ", nrow(new), " prices to ", path)
