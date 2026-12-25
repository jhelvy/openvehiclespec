# Internal helpers: where releases live, and how files are fetched and cached.
#
# A data release is a GitHub release tagged data-YYYY.MM.DD with three assets:
# vehicles.parquet, trims.parquet, dictionary.csv and manifest.json.

ovs_base_url <- "https://github.com/jhelvy/openvehiclespec/releases"
ovs_api_url <- "https://api.github.com/repos/jhelvy/openvehiclespec/releases?per_page=100"

# Remembers the latest manifest for this session.
ovs_state <- new.env(parent = emptyenv())

ovs_cache_dir <- function() {
  getOption("ovs.cache_dir", tools::R_user_dir("ovs", "cache"))
}

ovs_asset_url <- function(file, version = "latest") {
  base <- getOption("ovs.base_url", ovs_base_url)
  if (identical(version, "latest")) {
    paste0(base, "/latest/download/", file)
  } else {
    paste0(base, "/download/data-", version, "/", file)
  }
}

ovs_is_version <- function(x) {
  grepl("^[0-9]{4}\\.[0-9]{2}\\.[0-9]{2}(\\.[0-9]+)?$", x)
}

ovs_check_version <- function(version) {
  ok <- is.character(version) && length(version) == 1 && !is.na(version) &&
    ovs_is_version(version)
  if (!ok) {
    stop(
      "`version` must be \"latest\" or a data version like \"2026.12.24\". ",
      "See ovs_versions().",
      call. = FALSE
    )
  }
}

ovs_sort_versions <- function(x) {
  x[order(numeric_version(x), decreasing = TRUE)]
}

ovs_download <- function(url, dest) {
  old <- options(timeout = max(300, getOption("timeout")))
  on.exit(options(old), add = TRUE)
  status <- tryCatch(
    suppressWarnings(utils::download.file(url, dest, mode = "wb", quiet = TRUE)),
    error = function(e) 1L
  )
  if (!identical(as.integer(status), 0L)) {
    stop("Could not download ", url, call. = FALSE)
  }
  invisible(dest)
}

ovs_manifest <- function(version = "latest") {
  tmp <- tempfile(fileext = ".json")
  on.exit(unlink(tmp), add = TRUE)
  ovs_download(ovs_asset_url("manifest.json", version), tmp)
  out <- jsonlite::fromJSON(tmp, simplifyVector = FALSE)
  ovs_check_version(out$version)
  out
}

# Returns list(path, version) for one release file, downloading if needed.
ovs_fetch <- function(file, version = "latest", refresh = FALSE, quiet = FALSE) {
  latest <- identical(version, "latest")
  manifest <- NULL

  if (latest) {
    if (refresh) ovs_state$manifest <- NULL
    if (is.null(ovs_state$manifest)) {
      ovs_state$manifest <- tryCatch(ovs_manifest(), error = function(e) NULL)
    }
    manifest <- ovs_state$manifest
    if (is.null(manifest)) {
      return(ovs_newest_cached(file))
    }
    version <- manifest$version
  } else {
    ovs_check_version(version)
  }

  kind_dir <- file.path(ovs_cache_dir(), if (latest) "latest" else "pinned")
  path <- file.path(kind_dir, version, file)

  if (refresh || !file.exists(path)) {
    if (is.null(manifest)) manifest <- ovs_manifest(version)
    if (!quiet) message("Downloading ", file, " (data version ", version, ")")
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)

    # Download beside the target, verify, then move into place, so an
    # interrupted download never leaves a broken file in the cache.
    tmp <- tempfile("download-", tmpdir = dirname(path))
    on.exit(unlink(tmp), add = TRUE)
    ovs_download(ovs_asset_url(file, version), tmp)
    if (!identical(unname(tools::md5sum(tmp)), manifest$files[[file]]$md5)) {
      stop("The download of ", file, " is damaged. Please try again.",
           call. = FALSE)
    }
    if (file.exists(path)) unlink(path)
    if (!file.rename(tmp, path)) {
      stop("Could not write to the cache folder ", dirname(path), call. = FALSE)
    }

    if (latest) {
      old <- setdiff(list.files(kind_dir), version)
      unlink(file.path(kind_dir, old), recursive = TRUE)
    }
  }

  list(path = path, version = version)
}

# Offline fallback for version = "latest".
ovs_newest_cached <- function(file) {
  paths <- list.files(
    ovs_cache_dir(), pattern = paste0("^", file, "$"),
    recursive = TRUE, full.names = TRUE
  )
  versions <- basename(dirname(paths))
  keep <- ovs_is_version(versions)
  if (!any(keep)) {
    stop(
      "Could not reach the data release, and there is no cached copy. ",
      "Check your internet connection.",
      call. = FALSE
    )
  }
  newest <- ovs_sort_versions(versions[keep])[1]
  message("Could not check for a new release; using cached version ", newest)
  list(path = paths[match(newest, versions)], version = newest)
}
