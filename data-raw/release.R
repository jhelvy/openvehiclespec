# Publish a data release. Run from the repository root:
#
#   Rscript data-raw/release.R             # check the files and write the manifest
#   Rscript data-raw/release.R --publish   # also create the GitHub release
#   Rscript data-raw/release.R --publish --version=2026.12.24.1
#
# Needs jsonlite, nanoparquet and the GitHub CLI (gh), signed in.
args <- commandArgs(trailingOnly = TRUE)
version <- sub("^--version=", "", grep("^--version=", args, value = TRUE))
if (length(version) == 0) version <- format(Sys.Date(), "%Y.%m.%d")
stopifnot(grepl("^[0-9]{4}\\.[0-9]{2}\\.[0-9]{2}(\\.[0-9]+)?$", version))

files <- c("data-raw/output/vehicles.parquet", "data-raw/output/trims.parquet",
           "data-raw/dictionary.csv")
notes <- "data-raw/release-notes.md"
vehicles <- nanoparquet::read_parquet(files[1])
trims <- nanoparquet::read_parquet(files[2])
dictionary <- read.csv(files[3], colClasses = "character")

# Stop rather than publish something wrong.
columns <- c(paste("vehicles", names(vehicles)), paste("trims", names(trims)))
documented <- paste(dictionary$table, dictionary$variable)
problems <- c(
  if (nrow(vehicles) == 0 || nrow(trims) == 0) "a table has no rows",
  if (anyNA(vehicles$id) || anyDuplicated(vehicles$id)) "vehicles: id is not a unique key",
  if (anyNA(trims$ovs_id) || anyDuplicated(trims$ovs_id)) "trims: ovs_id is not a unique key",
  if (!all(trims$id %in% vehicles$id)) "trims: some ids are missing from vehicles",
  if (!setequal(columns, documented) || anyDuplicated(documented)) {
    paste("dictionary.csv does not match the tables:",
          toString(c(setdiff(columns, documented), setdiff(documented, columns))))
  },
  if (any(grepl("TODO", readLines(notes)))) "release-notes.md is not filled in"
)
if (length(problems)) stop("Not releasable:\n  ", paste(problems, collapse = "\n  "))

info <- lapply(files, function(f) list(md5 = unname(tools::md5sum(f)), bytes = file.size(f)))
manifest <- list(
  version = version,
  rows = list(vehicles = nrow(vehicles), trims = nrow(trims)),
  files = setNames(info, basename(files))
)
manifest_file <- "data-raw/output/manifest.json"
jsonlite::write_json(manifest, manifest_file, auto_unbox = TRUE, pretty = TRUE)
message("Checked data version ", version, ": ", nrow(vehicles), " vehicles and ",
        nrow(trims), " trims")

if ("--publish" %in% args) {
  status <- system2("gh", c(
    "release", "create", paste0("data-", version), files, manifest_file,
    "--title", shQuote(paste("Data", version)), "--notes-file", notes, "--latest"
  ))
  if (status != 0) stop("gh release create failed")
}
