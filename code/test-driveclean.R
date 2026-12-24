library(testthat)
source("code/driveclean.R")

dc_vehicle <- function(id, msrp = 81650, model = "Air &amp; Co", fuel = "Battery-Electric") {
  field <- function(name, value) {
    sprintf('<div class="field field--name-field-%s"><div>label</div>%s</div>', name, value)
  }
  item <- function(value) sprintf('<div class="field__item">%s</div>', value)
  paste0(
    '<article class="node"><h2><a href="/node/9', id, '" rel="bookmark">Title</a></h2>',
    field("id", item(id)), field("year", item('<a href="/taxonomy/term/1">2027</a>')),
    field("make", item("Lucid")), field("model", item(model)),
    field("make-model", item("Another model")), field("fueltype", item(fuel)),
    if (!is.na(msrp)) {
      field("msrp", sprintf('<div content="%s" class="field__item">$%s</div>', msrp, msrp))
    },
    field("electric-range", item(396)), field("total-range", item(396)), "</article>"
  )
}
dc_next <- '<a href="/taxonomy/term/34978?page=1" rel="next">Next</a>'
dc_robots <- "User-agent: ClosedBot\nDisallow: /\n\nUser-agent: *\nAllow: /core/*.css$\nDisallow: /admin/"

test_that("each vehicle supplies its own ID, name, price and page", {
  rows <- parse_driveclean(paste0(dc_vehicle(50850), dc_vehicle(49677, NA), dc_vehicle(49676, 0)))
  expect_equal(rows$id, c(50850L, 49677L, 49676L))
  expect_equal(rows$driveclean_msrp_usd, c(81650, NA, NA))
  expect_equal(unique(rows$model), "Air & Co")
  expect_equal(unique(rows$year), 2027L)
  expect_equal(rows$electric_range_mi[1], 396)
  expect_equal(rows$driveclean_url[1], "https://driveclean.ca.gov/node/950850")
  expect_error(parse_driveclean("<p>Access denied</p>"), "No vehicles")
  expect_error(parse_driveclean(dc_vehicle("unknown")), "ID")
})

test_that("robots.txt rules for all crawlers are respected", {
  path <- "/taxonomy/term/34978?page=2"
  allowed <- function(rules) driveclean_allowed(rules, path)
  expect_true(allowed(dc_robots))
  expect_true(allowed("User-agent: *\nDisallow:"))
  expect_false(allowed("User-agent: *\nDisallow: /"))
  expect_false(allowed("User-agent: *\r\nCrawl-delay: 5\r\nDisallow: /taxonomy/ # lists"))
  expect_false(allowed("User-agent: *\nDisallow: /*?page="))
  expect_false(allowed("User-agent: OtherBot\nUser-agent: *\nDisallow: /taxonomy/"))
  expect_true(allowed("User-agent: *\nDisallow: /admin\nUser-agent: OtherBot\nDisallow: /"))
  expect_true(allowed("User-agent: *\nDisallow: /taxonomy/term/34978$"))
})

test_that("saved pages are reused and the page limit counts requests", {
  cache <- tempfile()
  calls <- character()
  fetch <- function(url) {
    calls <<- c(calls, url)
    if (str_detect(url, "robots")) return(dc_robots)
    if (str_detect(url, "page=0")) paste0(dc_vehicle(2), dc_next) else paste0(dc_vehicle(2), dc_vehicle(1))
  }
  first <- collect_driveclean("bev", cache, fetch, limit = 1)
  expect_equal(first$id, 2L)
  expect_false(attr(first, "complete"))
  both <- collect_driveclean("bev", cache, fetch, limit = 1)
  expect_equal(both$id, c(2L, 1L))
  expect_true(attr(both, "complete"))
  expect_equal(sum(str_detect(calls, "page=0")), 1L)
  collect_driveclean("bev", cache, fetch, limit = 0)
  expect_equal(sum(str_detect(calls, "taxonomy")), 2L)
  expect_error(collect_driveclean("steam", cache, fetch))
})

test_that("a refusal stops the run and saves nothing", {
  cache <- tempfile()
  blocked <- function(url) if (str_detect(url, "robots")) "User-agent: *\nDisallow: /" else stop("fetched")
  expect_error(collect_driveclean("bev", cache, blocked), "robots.txt")
  denied <- function(url) if (str_detect(url, "robots")) dc_robots else "<p>Access denied</p>"
  expect_error(collect_driveclean("bev", cache, denied), "No vehicles")
  expect_length(list.files(cache), 0L)
})

test_that("each price is compared with the EPA row and the accepted extract", {
  epa <- tibble(id = 1:5, year = 2027L, make = "Lucid", model = c(rep("Air", 4), "Gravity"))
  saved <- tibble(id = 1:2, driveclean_msrp_usd = c(100, 100))
  rows <- tibble(id = 1:6, year = 2027L, make = "Lucid", model = "Air",
                 driveclean_msrp_usd = c(100, 110, 120, NA, 100, 100))
  expect_equal(
    review_driveclean(rows, epa, saved)$status,
    c("same", "changed", "new", "no_price", "name_differs", "not_in_epa")
  )
})

test_that("the download identifies itself as a script and stops on a refusal", {
  agent <- NULL
  reply <- function(status) {
    function(req) {
      agent <<- req$options$useragent
      httr2::response(status, body = charToRaw("page"))
    }
  }
  url <- "https://driveclean.ca.gov/robots.txt"
  httr2::with_mocked_responses(reply(200), expect_equal(fetch_driveclean(url), "page"))
  expect_match(agent, "script")
  httr2::with_mocked_responses(reply(403), expect_error(fetch_driveclean(url), "403"))
})
