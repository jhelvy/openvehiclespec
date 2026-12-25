# Building and releasing the data

This folder holds everything that builds the data. It is not part of the R package,
which gets the finished tables in `data/`.

| Path | Holds |
| --- | --- |
| [code/](code/) | Build scripts |
| [tests/](tests/) | Tests of the build and its output |
| [output/](output/) | The two data files |
| [matching.md](matching.md) | Matching rules and every reviewed decision |
| [package-data.R](package-data.R) | Puts the tables and their help pages in the R package |
| [release.R](release.R) | Checks and publishes a data release |
| [quality-report.md](quality-report.md) | Report written by each build |
| Other files | Saved sources, reviews and the trim ID registry |

## Rebuild and test

Use R 4.3 or later and dplyr 1.1 or later. Install the packages once.

```r
install.packages(c("arrow", "dplyr", "jsonlite", "readr", "stringr", "httr2",
                   "rvest", "xml2", "testthat"))
```

Run these commands from the repository root. The saved inputs are sufficient
for both commands offline.

```sh
Rscript data-raw/code/build.R
Rscript data-raw/tests/test.R
```

The build writes a temporary Parquet file, reads it back and checks every EPA
column before replacing [data-raw/output/vehicles.parquet](output/vehicles.parquet).
It adds IDs for new trims to the [registry](ovs-registry.csv) and writes
[data-raw/output/trims.parquet](output/trims.parquet). It then writes the [quality report](quality-report.md), which lists
coverage by powertrain, model year and make, ambiguous links, unexplained
conflicts, plug-ins without a price and changes since the previous release.

The report compares with the published file at the commit in
[previous-release.txt](previous-release.txt), read from the local
git history. Rebuilding never moves that baseline, so identical inputs give
an identical report. After publishing a release, replace the hash with the
commit that was published. Delete the file to report a first release or to
build outside a git clone. EPA additions, removals and revisions are listed
apart from changes on EPA records that stayed the same.

The tests cover duplicate IDs, trim conflicts, body styles, cross-year matches,
source precedence, fuel-specific range and preservation of the EPA records.

## Refresh the data

FuelEconomy.gov [reports weekly updates](https://www.fueleconomy.gov/feg/printGuides.shtml)
for Find a Car and its web services. This repository uses manual refreshes.
Run the EPA step weekly and the independent EV Compare step when its feed changes.

```sh
Rscript data-raw/code/refresh.R epa
Rscript data-raw/code/refresh.R evcompare
Rscript data-raw/code/build.R
Rscript data-raw/tests/test.R
```

The EPA step downloads the [uncompressed CSV](https://www.fueleconomy.gov/feg/epadata/vehicles.csv).
It stops if the download lacks required fields, duplicates IDs, has fewer rows
or ends earlier than the saved copy. Review legitimate deletions manually.
If the service returns a maintenance page, keep the previous snapshot.
The EV Compare step selects fields from the feed's `models` array.
To replace CarSheet, copy the scraper's `data-raw/data.parquet` and
`data-raw/columns.csv` to [carsheet.parquet](carsheet.parquet) and
[carsheet-columns.csv](carsheet-columns.csv) here.

Update DriveClean, AFDC, InsideEVs, Cars.com, CarGurus and manufacturer prices
manually, using the pages linked in the [source list](../vignettes/sources.qmd).
Use the [saved-page reader](#add-driveclean-prices) for DriveClean.
Keep one row per EPA ID in each file except for manufacturer prices, which
use one per ID and trim. The build rejects duplicate or stale keys. Review
any revised EPA values and resolve mismatches in the extracts before rebuilding.
The two refresh commands leave these extracts and the individual listings untouched.

In [manual-values.csv](manual-values.csv), keep one observation per
EPA ID and field. Leave `ovs_id` and `trim` blank. Prices that identify a trim go in
[manufacturer.csv](manufacturer.csv) when a manufacturer publishes them.
The build accepts only `listed_msrp_usd` in USD and `battery_pack` in Ah.
It fills gaps, retains matching automated values and stops on disagreements.

In [price-review.csv](price-review.csv), keep one explanation per
EPA ID. Use `destination`, `price_date`, `options` or `trim` and link the
evidence. If a source price changes, recheck the entry and update the
observed prices. Delete it if the prices now agree. Leave unexplained
differences out so they stay flagged.

For each update, review the [quality report](quality-report.md), record source
dates in the [sources page](../vignettes/sources.qmd) and counts in the
[coverage page](../vignettes/quality.qmd), and update
[dictionary.csv](dictionary.csv) if a column changes. Keep the inputs and
output together. When changing a match rule, add a test for the affected case and
document the reason in [matching.md](matching.md).

## Collect individual EPA listings

The [web service field list](https://fueleconomy.gov/feg/ws/) describes
charge-depleting distance. We found MSRP and separate electric-only miles
on the [mobile vehicle pages](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=32484).
The [collector](code/collect-listings.R) reads the current EPA CSV directly.
Run one scope at a time. The optional number limits new requests to 100 by
default, at most one per second.

```sh
Rscript data-raw/code/collect-listings.R pilot 5
Rscript data-raw/code/collect-listings.R bev-review 100
Rscript data-raw/code/collect-listings.R plugins 100
Rscript data-raw/code/collect-listings.R all 100
```

`pilot` selects the original 84 IDs from the [review log](epa-listings-review.csv).
`bev-review` rechecks the 553 reviewed BEV IDs on the mobile site, including
those originally checked on desktop. The collector requires the archived
combined MPGe and all-electric miles to match before accepting a BEV price.
`plugins` selects all BEVs and PHEVs. `all` selects every powertrain from
[model year 2010 onward](https://www.fueleconomy.gov/feg/powerSearch.jsp),
when the site starts reporting MSRP.

Review `.cache/epa-listings/last-run.csv` after each batch. The local cache
stores each successful page with its EPA ID, URL, retrieval date, status and
EPA `modifiedOn` value. Reruns skip cached IDs until that value changes.
Remove an ID's cache file to recheck a listing independently of EPA revisions.
The first live run also checks IDs collected from indexed pages.

- `saved` adds evidence to [epa-listings.csv](epa-listings.csv).
  `no_fields` means a matching page had no usable price or electric-only
  range. A note identifies any range withheld because it exceeds blended miles.
- `review` keeps the earlier row when evidence changes or disappears.
  Compare the linked page with the extract and document any correction.
- `failed` leaves earlier evidence intact. Three consecutive failures stop
  the batch. Unresolved requests are retried on the next run.

Check the extract before running the offline build and tests. The collector
does not modify the public Parquet file.

### Archived listings

When the site is down, copies of its pages are in the
[End of Term Web Archive](https://eotarchive.org/data/). This fills prices that are
missing after a build, for vehicles from model year 2010 onward other than plug-ins:

```sh
Rscript data-raw/code/collect-archived-listings.R
```

It takes about two minutes and adds rows to [epa-listings.csv](epa-listings.csv) and
[epa-listings-archive.csv](epa-listings-archive.csv), which records the page behind each
price. It never changes an existing row. Look for implausible prices, then build and test.
See the [review](matching.md#archived-epa-listings-on-december-25-2026).

## Add DriveClean prices

DriveClean's Specs & Trims pages list every version of a model for one year.
The site refuses scripts, and its [robots.txt](https://driveclean.ca.gov/robots.txt)
turns away AI crawlers, so save the pages from a browser. Choose "Webpage, HTML
Only" and put the files in `data-raw/driveclean/`. File names do not matter.
Git ignores the folder.

```sh
Rscript data-raw/code/read-driveclean.R
```

The [reader](code/read-driveclean.R) accepts a price only if the year, make, name,
range and all three MPGe ratings match one EPA ID. It adds `new` prices to
[driveclean.csv](driveclean.csv), leaves existing rows alone and prints
the others for review.

- `changed` has a different price in the extract.
- `ratings_differ`, `ambiguous` and `not_in_epa` do not match one EPA ID.
- `check` matches by name but shows ratings in another format.
- `no_price` has no MSRP. `excluded` was rejected in a [review](matching.md). The IDs are
  in [driveclean.R](code/driveclean.R).

Plug-in hybrids show gasoline MPG and charge-depleting miles, so compare those
instead. The December 24, 2026 review covered 31 pages and accepted 101 new prices.

- **Ranges that differ.** Accept the 2024 Hummer EV Pickup (46951) and SUV with MT
  tires (46954), 2025 bZ4X Limited AWD (49129), 2024 S60 (47503), 2025 Urus
  (49004) and single-motor 2025 Polestar 3s (48724–48726). Name and ratings match, and no sibling with those ratings has another
  price. DriveClean swaps the Hummer ranges between the standard and 2M20 versions
  and repeats the dual-motor ranges on the single-motor Polestars.
- **Delivery.** The 2025 Ariya FWD 63 kWh (48721) is $1,390 above EV Compare while
  its siblings are not. The 2024 Fiat 500e All Season (47817) is $1,595 above
  the 500e. Both may include delivery. The [price review](price-review.csv) confirms this for the Ariya.
- **Polestar 3.** EV Compare gives the dual-motor 48409 $67,500, which is the
  [single motor's starting price](https://www.carscoops.com/2024/12/entry-level-polestar-3-combines-rwd-with-67500-price-tag/).
  The build drops that price and uses DriveClean's $76,000. The Performance Pack
  (48411) differs by [Polestar's $1,400 delivery fee](https://insideevs.com/news/712141/polestar3-new-pricing-more-range/).
- **Robotaxi.** Exclude the $42,600 on the Ioniq 5 Robo taxi (49092). It was never a
  retail trim.
- **No price.** The page is blank for the 2025 Celestiq (49067), VF 7 Plus (49085)
  and three SF90s (48660–48662).

## Keep trim IDs stable

The [registry](ovs-registry.csv) assigns each `ovs_id` from the EPA ID
and trim name. Row order, prices, new sources, capitalization and punctuation
never change it. IDs are never reused. A trim that drops out keeps its ID in
case the evidence returns. If a new name appears while another goes missing on
the same vehicle, the build stops. Correct `trim` in the registry to keep the
ID after a rename. For a split or merge, fill in `retired` with the date and,
after the next build, `successors` with the new IDs separated by a vertical bar.

## Preview the website

altdoc assembles the site from the README, `vignettes/`, the help pages and
[quarto_website.yml](../altdoc/quarto_website.yml). In R, from the project root:

```r
install.packages(c("altdoc", "cowplot", "dplyr", "DT", "ggplot2"))  # once
devtools::install()  # after changing functions or data
altdoc::render_docs()
altdoc::preview_docs()
```

Run `render_docs()` again after an edit. There is no Quarto project in the
root, so `quarto preview` does not work there. Git ignores the two folders
altdoc writes, `_quarto/` and `docs/`. Never edit them, because each render
replaces them.

## Publish a release

1. Rebuild and review the quality report.
2. Run `Rscript data-raw/package-data.R` and `devtools::document()`. This sets the
   version, which is today's date unless you add `--version=2026.12.24`.
3. Run the tests.
4. Edit [release-notes.md](release-notes.md) and [NEWS.md](../NEWS.md). Say if a
   column was renamed or removed.
5. Check the files with `Rscript data-raw/release.R`.
6. Commit and push to `main`.
7. Publish with `Rscript data-raw/release.R --publish`.
8. Put the published commit in [previous-release.txt](previous-release.txt).

The new release becomes GitHub's latest, so `ovs_data()` and the download links
point to it. Never replace the files in a published release. Publish a new
version instead. For a second one that day, give `package-data.R` a version such
as `2026.12.24.1`.

Create releases of the R package with `gh release create v0.1.0 --latest=false`.
Otherwise every link to the latest data breaks.
