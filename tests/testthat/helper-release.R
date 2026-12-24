# Builds fake releases on disk and points the package at them through file://
# URLs, so the tests exercise the real download code without a network.
local_release <- function(env = parent.frame()) {
  root <- tempfile("ovs-release-")
  dir.create(root)
  old <- options(
    ovs.base_url = paste0("file://", root),
    ovs.api_url = paste0("file://", root, "/releases.json"),
    ovs.cache_dir = file.path(root, "cache")
  )
  ovs_state$manifest <- NULL
  do.call(on.exit, list(bquote({
    options(.(old))
    unlink(.(root), recursive = TRUE)
  }), add = TRUE), envir = env)
  root
}

add_release <- function(root, version, data, trims = data.frame(ovs_id = "OVS-000001")) {
  tag_dir <- file.path(root, "download", paste0("data-", version))
  latest_dir <- file.path(root, "latest", "download")
  dir.create(tag_dir, recursive = TRUE)
  dir.create(latest_dir, recursive = TRUE, showWarnings = FALSE)
  nanoparquet::write_parquet(data, file.path(tag_dir, "vehicles.parquet"))
  nanoparquet::write_parquet(trims, file.path(tag_dir, "trims.parquet"))
  dict <- data.frame(table = "vehicles", variable = names(data), type = "x", unit = "",
                     description = "d", source = "s")
  utils::write.csv(dict, file.path(tag_dir, "dictionary.csv"), row.names = FALSE)
  files <- c("vehicles.parquet", "trims.parquet", "dictionary.csv")
  md5 <- lapply(files, function(f) list(md5 = unname(tools::md5sum(file.path(tag_dir, f)))))
  manifest <- list(version = version, files = stats::setNames(md5, files))
  jsonlite::write_json(manifest, file.path(tag_dir, "manifest.json"), auto_unbox = TRUE)
  file.copy(list.files(tag_dir, full.names = TRUE), latest_dir, overwrite = TRUE)
  ovs_state$manifest <- NULL
}
