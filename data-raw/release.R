# Publish a data release. Run from the repository root:
#
#   Rscript data-raw/release.R             # check the files and write the manifest
#   Rscript data-raw/release.R --publish   # also create the GitHub release
#
# The version comes from the package data, which data-raw/package-data.R writes.
# Needs jsonlite, nanoparquet and the GitHub CLI (gh), signed in.
args <- commandArgs(trailingOnly = TRUE)
packaged <- new.env()
load("data/vehicles.rda", packaged)
load("data/trims.rda", packaged)
version <- attr(packaged$vehicles, "ovs_version")

files <- c("data-raw/output/vehicles.parquet", "data-raw/output/trims.parquet",
           "data-raw/dictionary.csv")
notes <- "data-raw/release-notes.md"
vehicles <- nanoparquet::read_parquet(files[1])
trims <- nanoparquet::read_parquet(files[2])
dictionary <- read.csv(files[3], colClasses = "character")

# Stop rather than publish something wrong.
columns <- c(paste("vehicles", names(vehicles)), paste("trims", names(trims)))
documented <- paste(dictionary$table, dictionary$variable)
same <- function(packaged, released) {
  isTRUE(all.equal(packaged, as.data.frame(released), check.attributes = FALSE)) &&
    identical(names(packaged), names(released)) &&
    identical(attr(packaged, "ovs_version"), version)
}
problems <- c(
  if (!same(packaged$vehicles, vehicles) || !same(packaged$trims, trims)) {
    "the package data are out of date, so run data-raw/package-data.R"
  },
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
