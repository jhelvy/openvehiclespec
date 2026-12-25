library(testthat)
source("data-raw/code/archive.R")

saab <- tibble(id = 31193L, year = 2012L, make = "Saab", model = "9-3 Sedan AWD",
               powertrain = "gasoline", comb08 = 22)
desktop <- paste0(
  "<div class='allTabs'><table><tr><th class='sbsCellHeader' scope='col'><div>X</div>\n2012\nSaab\n",
  "9-3 Sedan AWD</th></tr><tr><td><div class='msrp'>MSRP: $32,395 - $37,115</div></td></tr></table></div>",
  "<div id='tab1'><table><tr><td class='combinedMPG'><span>Combined MPG:</span>22</td></tr></table></div>"
)
unpriced <- sub("MSRP: .*?</div>", "</div>", desktop)
record <- function(html, headers = "Content-Type: text/html", body = charToRaw(html)) {
  head <- charToRaw(paste0("WARC/1.0\r\nWARC-Type: response\r\n\r\nHTTP/1.1 200 OK\r\n", headers, "\r\n\r\n"))
  memCompress(c(head, body), "gzip")
}
capture <- function(id, captured, offset, kind = "desktop") {
  tibble(id = id, captured = captured, kind = kind, url = "u", file = "f", offset = offset, length = 1)
}

test_that("a desktop page supplies a price only for the exact configuration", {
  row <- parse_desktop_listing(desktop, saab)
  expect_equal(row$epa_listing_min_usd, 32395)
  expect_equal(row$epa_listing_max_usd, 37115)
  expect_true(is.na(row$epa_listing_electric_mi))
  one <- parse_desktop_listing(sub(" - \\$37,115", "", desktop), saab)
  expect_equal(one$epa_listing_max_usd, 32395)
  modified <- sub("AWD</th>", "AWD<div>Emissions Modified</div></th>", desktop)
  expect_equal(parse_desktop_listing(modified, saab)$epa_listing_min_usd, 32395)
  expect_true(is.na(parse_desktop_listing(unpriced, saab)$epa_listing_min_usd))
  expect_error(parse_desktop_listing(sub("9-3 Sedan", "9-3 Wagon", desktop), saab))
  expect_error(parse_desktop_listing(sub("</span>22", "</span>23", desktop), saab))
  expect_error(parse_desktop_listing(paste(desktop, desktop), saab))
  expect_error(parse_desktop_listing(sub("37,115", "TBD", desktop), saab))
})

test_that("archive records are read whether plain, compressed or sent in chunks", {
  expect_equal(read_record(record(desktop)), desktop)
  zipped <- tempfile()
  con <- gzfile(zipped, "wb")
  writeBin(charToRaw(desktop), con)
  close(con)
  body <- readBin(zipped, "raw", file.size(zipped))
  expect_equal(read_record(record("", "Content-Encoding: gzip", body)), desktop)
  chunked <- charToRaw("5\r\nhello\r\n6;x=1\r\n world\r\n0\r\n\r\n")
  expect_equal(read_record(record("", "Transfer-Encoding: chunked", chunked)), "hello world")
  expect_error(read_record(record("", "Transfer-Encoding: chunked", charToRaw("zz\r\nhello\r\n"))), "chunk")
})

test_that("index lines give successful captures of single vehicles", {
  line <- function(key, status = "200") {
    paste0(listing_keys[["desktop"]], key, ' 20250412011417 {"url": "https://x", "status": "', status,
           '", "length": "13842", "offset": "6130139584", "filename": "a.warc.gz"}')
  }
  lines <- c(line("31193"), line("31193", "404"), line("31193&id=2"), "gov,other)/ 2025")
  out <- parse_index(lines, "desktop")
  expect_equal(out$id, 31193L)
  expect_equal(out$captured, "20250412011417")
  expect_equal(out$offset, 6130139584)
  summary <- tibble(key = c("a", "b", "c1", "c2", "d"))
  expect_equal(index_blocks(summary, "c")$key, c("b", "c1", "c2"))
  expect_equal(index_blocks(summary, "bb")$key, "b")
})

test_that("the newest readable page wins and older ones are tried only after a failure", {
  other <- sub("Saab", "Volvo", desktop)
  older <- sub("32,395", "30,000", desktop)
  read_from <- function(pages) function(file, offset, length) lapply(offset, \(i) record(pages[[i]]))
  captures <- bind_rows(capture(31193L, "2016", 1), capture(31193L, "2024", 2), capture(1L, "2024", 9))
  run <- function(...) collect_archived(saab, captures, read_from(list(...)))
  expect_equal(run(older, desktop)$epa_listing_min_usd, 32395)
  expect_equal(run(older, other)$epa_listing_min_usd, 30000)
  expect_equal(run(older, other)$captured, "2016")
  expect_true(is.na(run(older, unpriced)$epa_listing_min_usd))
  expect_equal(nrow(run(other, other)), 0)
  offline <- function(file, offset, length) vector("list", length(offset))
  expect_equal(nrow(collect_archived(saab, captures, offline)), 0)
})

test_that("range requests ask for exact bytes and report failures as NULL", {
  out <- httr2::with_mocked_responses(function(req) {
    expect_equal(req$headers$Range, "bytes=6130139584-6130139593")
    httr2::response(body = charToRaw("x"))
  }, read_archive("a.warc.gz", 6130139584, 10))
  expect_equal(out, list(charToRaw("x")))
})

test_that("archived prices fill gaps only and keep a link to the saved page", {
  log <- readr::read_csv("data-raw/epa-listings-archive.csv", col_types = "icccdd")
  listings <- readr::read_csv("data-raw/epa-listings.csv", show_col_types = FALSE)
  out <- arrow::read_parquet("data-raw/output/vehicles.parquet") |> filter(id %in% log$id)
  expect_false(anyDuplicated(log$id) > 0)
  expect_equal(nrow(out), nrow(log))
  expect_false(anyNA(filter(listings, id %in% log$id)$epa_listing_min_usd))
  expect_true(all(str_detect(log$url, paste0("fueleconomy\\.gov/.*id=", log$id, "$"))))
  expect_true(all(out$year >= 2010 & !out$powertrain %in% c("bev", "phev")))
  # These pages show the price of a conversion package or a cheaper version.
  wrong <- c(30042, 38564, 38565, 39920, 44055, 44056)
  expect_setequal(archive_targets(out)$id, wrong)
  expect_false(anyNA(filter(out, id %in% wrong)$epa_listing_min_usd))
  expect_true(all(filter(out, !id %in% wrong)$msrp_source == "epa_listing"))
  saab <- filter(out, id == 31193)
  expect_equal(c(saab$msrp_min_usd, saab$msrp_max_usd), c(32395, 37115))
})
