source("data-raw/code/listings.R")

# FuelEconomy.gov listing pages saved by the End of Term Web Archive, which
# crawls government sites. See https://eotarchive.org/data/.
archive_url <- "https://eotarchive.s3.amazonaws.com/"
listing_keys <- c(
  desktop = "gov,fueleconomy)/feg/find.do?action=sbs&id=",
  mobile = "gov,fueleconomy)/m/m.do?action=vehicles&id="
)

archive_request <- function(file, offset, length) {
  httr2::request(paste0(archive_url, file)) |>
    httr2::req_user_agent("OpenVehicleSpecs (https://github.com/jhelvy/ovs)") |>
    httr2::req_headers(Range = sprintf("bytes=%.0f-%.0f", offset, offset + length - 1)) |>
    httr2::req_timeout(60) |>
    httr2::req_retry(max_tries = 3)
}

# Return one raw vector per request, or NULL if it failed.
read_archive <- function(file, offset, length) {
  Map(archive_request, file, offset, length) |>
    unname() |>
    httr2::req_perform_parallel(on_error = "continue", max_active = 8, progress = FALSE) |>
    lapply(\(x) if (inherits(x, "httr2_response")) httr2::resp_body_raw(x))
}

# The summary gives the first key of every compressed block of the sorted
# index. The block before the first match can also hold matches.
index_blocks <- function(summary, prefix) {
  first <- which(startsWith(summary$key, prefix))
  before <- if (length(first)) first[1] - 1L else sum(summary$key < prefix)
  slice(summary, unique(c(max(before, 1L), first)))
}

parse_index <- function(lines, kind) {
  prefix <- listing_keys[[kind]]
  lines <- lines[startsWith(lines, prefix) & str_detect(lines, fixed('"status": "200"'))]
  field <- function(name) str_match(lines, str_c('"', name, '": "([^"]*)"'))[, 2]
  tibble(
    id = str_match(str_sub(lines, nchar(prefix) + 1L), "^(\\d+) ")[, 2] |> as.integer(),
    captured = str_match(lines, "^\\S+ (\\d{14}) ")[, 2], kind = kind, url = field("url"),
    file = field("filename"), offset = as.numeric(field("offset")),
    length = as.numeric(field("length"))
  ) |>
    filter(!is.na(id))
}

find_captures <- function(crawl) {
  base <- paste0("eot-index/collections/EOT-", crawl, "/indexes/")
  summary <- readr::read_tsv(
    paste0(archive_url, base, "cluster.summary"), quote = "", col_types = "ccdd",
    col_names = c("key", "file", "offset", "length"), progress = FALSE
  )
  lapply(names(listing_keys), function(kind) {
    blocks <- index_blocks(summary, listing_keys[[kind]])
    pages <- read_archive(paste0(base, blocks$file), blocks$offset, blocks$length)
    if (any(lengths(pages) == 0)) stop("Could not read the whole ", crawl, " index")
    lapply(pages, \(x) parse_index(str_split_1(rawToChar(memDecompress(x, "gzip")), "\n"), kind)) |>
      bind_rows()
  }) |>
    bind_rows()
}

# A record holds archive headers, the server's headers and the page.
read_record <- function(record) {
  bytes <- memDecompress(record, "gzip")
  blank <- grepRaw("\r\n\r\n", bytes, fixed = TRUE, all = TRUE)
  headers <- rawToChar(bytes[blank[1]:blank[2]])
  body <- bytes[-seq_len(blank[2] + 3L)]
  if (str_detect(headers, regex("transfer-encoding: *chunked", ignore_case = TRUE))) body <- join_chunks(body)
  if (identical(body[1:2], as.raw(c(0x1f, 0x8b)))) body <- memDecompress(body, "gzip")
  iconv(rawToChar(body), "UTF-8", "UTF-8", sub = "")
}

join_chunks <- function(body) {
  chunks <- list()
  repeat {
    end <- grepRaw("\r\n", body, fixed = TRUE)
    size <- strtoi(str_extract(rawToChar(body[seq_len(end - 1L)]), "^[0-9a-fA-F]+"), 16L)
    if (is.na(size)) stop("Unreadable chunk")
    if (size == 0L) return(do.call(c, chunks))
    chunks <- c(chunks, list(body[end + 1L + seq_len(size)]))
    body <- body[-seq_len(end + 3L + size)]
  }
}

# The desktop page compares cars in columns. Accept only a page for one car.
# It is not used for plug-ins, whose page also reports electric efficiency.
parse_desktop_listing <- function(html, vehicle) {
  doc <- rvest::read_html(charToRaw(html), encoding = "UTF-8")
  text <- function(css) str_squish(rvest::html_text2(rvest::html_elements(doc, css)))
  titles <- text("div.allTabs th.sbsCellHeader[scope=col]") |>
    str_remove("^X ") |>
    str_remove(" ?Emissions Modified$")
  if (!identical(titles, with(vehicle, str_squish(paste(year, make, model))))) {
    stop("Missing or ambiguous vehicle heading")
  }
  price <- text("div.allTabs div.msrp")
  combined <- str_extract(text("#tab1 td.combinedMPG")[1], "\\d+$")
  unit <- if (vehicle$powertrain == "fcev") "mpge" else "mpg"
  listing_fields(str_squish(paste(str_c(price, collapse = " "), "EPA Fuel Economy Combined:",
                                  combined, unit)), vehicle)
}

# Plug-in pages in the archive add nothing to the reviewed listings.
archive_targets <- function(vehicles) {
  filter(vehicles, year >= 2010, !powertrain %in% c("bev", "phev"),
         is.na(msrp_min_usd), is.na(listed_msrp_usd))
}

# Read the newest page for each vehicle. Try an older one only if the newest
# cannot be read or describes another configuration.
collect_archived <- function(vehicles, captures, read = read_archive, tries = 3L) {
  queue <- captures |>
    filter(id %in% vehicles$id) |>
    distinct(id, captured, .keep_all = TRUE) |>
    arrange(id, desc(captured)) |>
    mutate(try = row_number(), .by = id) |>
    filter(try <= tries)
  results <- list()
  done <- integer()
  for (i in seq_len(tries)) {
    pages <- filter(queue, try == i, !id %in% done)
    if (!nrow(pages)) next
    records <- read(pages$file, pages$offset, pages$length)
    results[[i]] <- lapply(seq_len(nrow(pages)), function(k) {
      vehicle <- vehicles[vehicles$id == pages$id[k], ]
      parse <- if (pages$kind[k] == "mobile") parse_listing else parse_desktop_listing
      row <- tryCatch(parse(read_record(records[[k]]), vehicle), error = \(e) NULL)
      if (!is.null(row)) bind_cols(row, select(pages[k, ], captured, url, file, offset, length))
    }) |>
      bind_rows()
    done <- c(done, results[[i]]$id)
  }
  bind_rows(results)
}
