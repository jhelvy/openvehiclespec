test_that("latest is downloaded, cached and labelled", {
  root <- local_release()
  add_release(root, "2026.01.01", data.frame(year = 2025:2026))
  expect_message(x <- ovs_data(), "Downloading")
  expect_equal(x$year, 2025:2026)
  expect_equal(attr(x, "ovs_version"), "2026.01.01")
  expect_silent(ovs_data())
  expect_equal(ovs_dictionary(quiet = TRUE)$variable, "year")
})

test_that("the two tables are chosen by name and share a version", {
  root <- local_release()
  add_release(root, "2026.01.01", data.frame(id = 1L),
              trims = data.frame(ovs_id = "OVS-000001", id = 1L))
  expect_named(ovs_data(quiet = TRUE), "id")
  trims <- ovs_data("trims", quiet = TRUE)
  expect_equal(trims$ovs_id, "OVS-000001")
  expect_equal(attr(trims, "ovs_version"), "2026.01.01")
  expect_setequal(list.files(file.path(root, "cache", "latest", "2026.01.01")),
                  c("vehicles.parquet", "trims.parquet"))
  expect_error(ovs_data("prices"), "should be one of")
})

test_that("a new release replaces the old latest but not pinned versions", {
  root <- local_release()
  add_release(root, "2026.01.01", data.frame(year = 1L))
  ovs_data(quiet = TRUE)
  ovs_data(version = "2026.01.01", quiet = TRUE)
  add_release(root, "2026.02.01", data.frame(year = 2L))
  expect_equal(ovs_data(quiet = TRUE)$year, 2L)
  expect_equal(ovs_data(version = "2026.01.01", quiet = TRUE)$year, 1L)
  expect_equal(list.files(file.path(root, "cache", "latest")), "2026.02.01")
})

test_that("offline use falls back to the cache, or fails clearly", {
  root <- local_release()
  expect_error(ovs_data(), "no cached copy")
  add_release(root, "2026.01.01", data.frame(year = 1L))
  ovs_data(quiet = TRUE)
  unlink(file.path(root, "latest"), recursive = TRUE)
  ovs_state$manifest <- NULL
  expect_message(x <- ovs_data(), "using cached version 2026.01.01")
  expect_equal(x$year, 1L)
})

test_that("damaged downloads are rejected and not cached", {
  root <- local_release()
  add_release(root, "2026.01.01", data.frame(year = 1L))
  cat("junk", file = file.path(root, "download", "data-2026.01.01", "vehicles.parquet"))
  expect_error(ovs_data(quiet = TRUE), "damaged")
  expect_equal(list.files(file.path(root, "cache", "latest", "2026.01.01")), character())
})

test_that("versions are validated, listed and cleared", {
  root <- local_release()
  expect_error(ovs_data(version = "newest"), "must be")
  expect_error(ovs_cache_clear("../.."), "must be")
  writeLines(
    '[{"tag_name":"v0.1.0"},{"tag_name":"data-2026.01.01"},{"tag_name":"data-2026.01.01.2"}]',
    file.path(root, "releases.json")
  )
  expect_equal(ovs_versions(), c("2026.01.01.2", "2026.01.01"))
  add_release(root, "2026.01.01", data.frame(year = 1L))
  ovs_data(quiet = TRUE)
  ovs_cache_clear()
  expect_equal(list.files(file.path(root, "cache", "latest")), character())
})
