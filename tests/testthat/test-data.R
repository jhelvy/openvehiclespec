test_that("the packaged tables have unique keys that join", {
  expect_identical(anyDuplicated(vehicles$id), 0L)
  expect_identical(anyDuplicated(trims$ovs_id), 0L)
  expect_true(all(trims$id %in% vehicles$id))
  expect_false(anyNA(trims$msrp_usd))
})

test_that("the packaged tables are plain data frames from one data version", {
  expect_identical(class(vehicles), "data.frame")
  expect_identical(class(trims), "data.frame")
  expect_match(attr(vehicles, "ovs_version"), "^[0-9]{4}\\.[0-9]{2}\\.[0-9]{2}")
  expect_identical(attr(vehicles, "ovs_version"), attr(trims, "ovs_version"))
})
