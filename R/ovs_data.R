#' Download a version of the Open Vehicle Specs data
#'
#' The package already includes one version as [vehicles] and [trims]. This
#' downloads a table from another release the first time it is needed, caches it,
#' and returns it as a data frame.
#'
#' @details
#' There are two tables:
#'
#' * `"vehicles"` has one row per EPA vehicle ID, `id`. It holds every
#'   'fueleconomy.gov' field, plus prices, driving range and match evidence.
#' * `"trims"` has one row per retail trim, `ovs_id`. It holds only what differs
#'   by trim, such as name, price and horsepower. Join it to the vehicles by `id`.
#'
#' `version = "latest"` checks once per R session for a newer data release. With
#' no connection, the most recent cached copy is used and a message says so.
#' For work that must be reproducible, pin a version such as `"2026.12.24"`.
#'
#' Variables are described by [ovs_dictionary()], which is released together
#' with the data and so always matches the version you load.
#'
#' Files are stored in `tools::R_user_dir("ovs", "cache")`. Set
#' `options(ovs.cache_dir = )` to use another folder, and [ovs_cache_clear()]
#' to delete them. When a new latest release is downloaded, the previous latest
#' copy is removed; pinned versions are kept.
#'
#' @param table `"vehicles"` or `"trims"`.
#' @param version `"latest"`, or a data version from [ovs_versions()].
#' @param refresh If `TRUE`, check for a new release and download again.
#' @param quiet If `TRUE`, do not show download messages.
#'
#' @return A data frame. The data version is in `attr(x, "ovs_version")`.
#' @export
#' @examples
#' \dontrun{
#' library(dplyr)
#'
#' vehicles <- ovs_data()
#' attr(vehicles, "ovs_version")
#'
#' # Add the vehicle to each trim
#' trims <- ovs_data("trims")
#' trims |>
#'   left_join(vehicles |> select(id, year, make, model), by = "id")
#'
#' # Pin a version so results do not change
#' vehicles <- ovs_data(version = "2026.12.24")
#' }
ovs_data <- function(table = c("vehicles", "trims"), version = "latest",
                     refresh = FALSE, quiet = FALSE) {
  table <- match.arg(table)
  file <- ovs_fetch(paste0(table, ".parquet"), version, refresh, quiet)
  out <- as.data.frame(nanoparquet::read_parquet(file$path))
  attr(out, "ovs_version") <- file$version
  out
}

#' Data dictionary for the Open Vehicle Specs data
#'
#' @inheritParams ovs_data
#' @return A data frame with one row per variable in each table: `table`,
#'   `variable`, `type`, `unit`, `description` and `source`.
#' @export
#' @examples
#' \dontrun{
#' ovs_dictionary()
#' }
ovs_dictionary <- function(version = "latest", refresh = FALSE, quiet = FALSE) {
  file <- ovs_fetch("dictionary.csv", version, refresh, quiet)
  out <- utils::read.csv(file$path, colClasses = "character", na.strings = "")
  attr(out, "ovs_version") <- file$version
  out
}

#' List available data versions
#'
#' @return A character vector of data versions, newest first.
#' @export
#' @examples
#' \dontrun{
#' ovs_versions()
#' }
ovs_versions <- function() {
  url <- getOption("ovs.api_url", ovs_api_url)
  tmp <- tempfile(fileext = ".json")
  on.exit(unlink(tmp), add = TRUE)
  ovs_download(url, tmp)
  tags <- as.character(jsonlite::fromJSON(tmp)$tag_name)
  versions <- sub("^data-", "", tags[startsWith(tags, "data-")])
  ovs_sort_versions(versions[ovs_is_version(versions)])
}

#' Delete cached data files
#'
#' @param version A data version to delete, or `NULL` for everything.
#' @return The cache folder, invisibly.
#' @export
#' @examples
#' \dontrun{
#' ovs_cache_clear()
#' }
ovs_cache_clear <- function(version = NULL) {
  root <- ovs_cache_dir()
  if (is.null(version)) {
    dirs <- file.path(root, c("latest", "pinned"))
  } else {
    ovs_check_version(version)
    dirs <- file.path(root, c("latest", "pinned"), version)
  }
  unlink(dirs, recursive = TRUE)
  ovs_state$manifest <- NULL
  invisible(root)
}
