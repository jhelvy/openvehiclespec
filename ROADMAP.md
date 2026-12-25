# Open Vehicle Specs harmonization roadmap

Keep FuelEconomy.gov as the backbone, publish one file per EPA vehicle and one
per retail trim, and make each added value traceable to its source. The
[sources page](vignettes/sources.qmd) describes the current data. This plan describes proposed changes.

**Steps 2–8 and 10 are complete.** Step 9 stays open for the remaining
gaps, and step 1 still needs live EPA access.
Work through one step at a time. Check it off after
testing the change, reviewing the affected EPA IDs and documenting the
decision in [matching.md](data-raw/matching.md). Keep one row per EPA ID in the vehicle file and one
per retail trim in the trims file.
Reserve individual web lookups for the gaps left at the end.

## Baseline for comparing builds

The December 22, 2026 review used the August 13, 2025 EPA archive. It has
48,671 configurations and 126 output columns. Only 10 configurations are
from model year 2026. Recalculate these counts after refreshing the archive.

| EPA configurations | Total | MSRP or interval | Listed price only | No price |
| --- | ---: | ---: | ---: | ---: |
| Battery electric (BEV) | 1,107 | 531 | 238 | 338 |
| Plug-in hybrid (PHEV) | 404 | 273 | 30 | 101 |
| All plug-ins | 1,511 | 804 | 268 | 439 |

Counting listed prices gives 70.9% plug-in coverage. All 404 PHEVs have
charge-depleting distance, but only 140 have an identified electric-only
upper bound. Of the 264 missing that bound, 84 also lack a price.
Start there when collecting individual EPA listings.

For each change, compare builds on the same inputs before refreshing sources.
Record gains, losses and changed values separately. Add a test for a match
we want and a similar one we should reject. Run the [offline build and
tests](data-raw/README.md#rebuild-and-test) and verify that all original EPA fields
survive. Count distinct EPA IDs throughout so a future trim split cannot
inflate coverage.

## Execution checklist

### 1. Collect individual FuelEconomy.gov listings

- [x] Add a [repeatable collector](data-raw/README.md#collect-individual-epa-listings) and test the original 84 PHEVs missing both fields.
- [x] Review the remaining PHEV gaps and record the [source pages and exceptions](data-raw/epa-listings-review.csv).
- [x] Review the 553 BEVs from model year 2010 onward without MSRP bounds.
- [x] Expand to the other powertrains with archived listings.
- [ ] Verify live HTML against the pilot, the BEV review and the archived listings.

**December 22, 2026 progress.** The [PHEV review](data-raw/matching.md#phev-listing-review-on-december-22-2026)
expanded the extract from 156 to 462 IDs. The archived EPA rows and all
previously populated values stayed unchanged. Direct requests failed at DNS
resolution. An offline replay using indexed text reproduced the updated
extract and skipped all 318 cached requests on the second run.

| PHEV coverage | Baseline | After pilot | After review |
| --- | ---: | ---: | ---: |
| Any price | 303 | 356 | 368 |
| Electric-only upper bound | 140 | 220 | 387 |
| Missing both | 84 | 0 | 0 |

Of the 17 unresolved electric-only ranges, 16 exceed the reported blended
distance and one listing was unavailable. Recheck these on a fresh EPA
archive. After the PHEV review, 374 plug-in price gaps remained, including 338 BEVs.

The [BEV review](data-raw/matching.md#bev-listing-review-on-december-22-2026) added
127 EPA prices or intervals, bringing the extract to 589 IDs. It filled
84 gaps and added bounds alongside 43 existing listed prices. No populated
values changed. An offline replay of 518 indexed mobile sections skipped
all 518 on the second pass. We reviewed 34 desktop listings separately.
Rivian ID 47477 still needs a verifiable listing.

| BEV coverage | Before review | After review |
| --- | ---: | ---: |
| MSRP or interval | 531 | 658 |
| Listed price only | 238 | 195 |
| No price | 338 | 254 |

Plug-in price coverage rose from 75.2% to 80.8%. The remaining 290 gaps
include 254 BEVs and 36 PHEVs. Direct downloads still fail at DNS resolution.

On December 24, 2026 FuelEconomy.gov resolved again but returned a 503
maintenance page for listings, the CSV download and web services. Retry
`Rscript data-raw/code/collect-listings.R pilot 5` once the site is back.

On December 25, 2026 we read [archived copies](data-raw/matching.md#archived-epa-listings-on-december-25-2026)
of the listings instead. They filled 4,493 prices for other powertrains, so 92% of
vehicles from 2010 onward now have one. What remains is the live check and the
listings that had no archived page or price.

First check for a bulk source or documented endpoint with MSRP bounds and
electric-only range. If needed, fetch [individual pages by EPA ID](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=32484).
Pilot the 84 PHEVs missing both fields, then cover the remaining plug-ins
and other powertrains. Keep collection separate from the offline build.

Cache successful responses locally with URL, EPA ID, retrieval date and
status. Request new, failed or revised records on later runs. Check the
year, make and model in the correct vehicle section, especially on comparison
pages. Distinguish a missing field from a failed request. Retain the last
good extract during outages.

**Check** that a second run skips unchanged pages, a maintenance page cannot
erase good data and the output distinguishes a single price, an interval
and no published price. Compare the pilot with the saved listings.

### 2. Separate engine configurations before combining trim prices

- [x] Test city, highway and combined MPG together on gasoline, diesel and non-plug-in hybrid matches.

The MPG-only rule flagged 3,683 IDs. The [engine review](data-raw/matching.md#carsheet-engine-review)
kept 31 links where engine evidence could not support the exclusion. The
final rule removed 9,339 links while retaining every previously matched
EPA ID and CarSheet trim. Ties and trims without an exact match remain
eligible. Check the review examples before relaxing these safeguards.

| Powertrain | IDs with fewer candidates | Narrower MSRP bounds | Narrower by at least $5,000 | Newly single price |
| --- | ---: | ---: | ---: | ---: |
| Gasoline | 3,619 | 3,384 | 1,688 | 1,495 |
| Diesel | 10 | 8 | 0 | 4 |
| Non-plug-in hybrid | 41 | 32 | 13 | 10 |
| Total | 3,670 | 3,424 | 1,701 | 1,509 |

The [2024 Dodge Durango AWD, ID 47425](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=47425)
now spans $53,270–$59,770. The SRT trims stay with 47426 and 47427.
Across the file, 1,679 lower bounds rose and 2,010 upper bounds fell.
Agreement among remaining candidates supplied 1,524 trim labels, 2,530
horsepower values, 1,814 curb weights and 3,015 CarSheet ranges. No
populated fields became missing. All EPA fields and plug-in rows stayed
unchanged. A narrower interval alone cannot establish accuracy.

### 3. Use the right PHEV range during matching

- [x] Bring EPA listing distances into candidate selection before summarizing CarSheet trims.

The [PHEV range rule](data-raw/matching.md#phev-range-matching) added 38 CarSheet
trims across 15 IDs without dropping any links. Each new trim also matched
EPA combined gasoline MPG. CarSheet coverage rose from 234 to 248 PHEVs.
Exact listing distances now handle the 2012 Prius Plug-in and 2018–2021
Clarity without ID-specific mileage exceptions. All selected EPA distances
stayed unchanged, including the 17 unknown electric-only values.

| EPA ID | Change in selected MSRP |
| ---: | --- |
| 42647 | The 2021 BMW 745e xDrive gained a $95,900 price. |
| 44268 | The 2022 XC60 T8 upper bound rose from $61,750 to $69,500. |
| 46629 | The 2023 XC60 T8 went from a single $74,150 Polestar Engineered trim to six candidates spanning $57,200–$74,150. |

The other 12 IDs switched from EPA listing prices to identical CarSheet
bounds. The 2023 XC60 lost its single trim label and CarSheet distance
because the trims disagree. No price coverage was lost. Plug-in price
coverage rose to 1,222 of 1,511 (80.9%), leaving 254 BEVs and 35 PHEVs
without a price. All non-PHEV records stayed unchanged.

### 4. Record reviewed matches in a crosswalk

- [x] Create [data-raw/crosswalk.csv](data-raw/crosswalk.csv) for decisions about which source records belong to which vehicles.

The [CarSheet crosswalk](data-raw/matching.md#reviewed-carsheet-links) replaces the
hardcoded PHEV exceptions with 61 included links for 35 EPA IDs and four
exclusions for the ELR Sport and Prius Prime variants. The offline rebuild
produced a byte-for-byte identical Parquet file. Tests verify every active
decision against the saved IDs, reject unresolved links and same-date
conflicts, and keep exclusions in effect across both automatic matching
rules. Append a newer decision to change a link without losing its history.
Add `ovs_id` for trim-specific decisions if step 8 proceeds.

### 5. Resolve EV variants by manufacturer

- [x] Resolve [Rivian variants](data-raw/matching.md#rivian-variants) and recount missing prices.
- [x] Resolve [Tesla variants](data-raw/matching.md#tesla-variants) and check changed matches against EPA listings.
- [x] Resolve [Ford variants](data-raw/matching.md#ford-variants) and check battery and performance packages.
- [x] Resolve [BMW variants](data-raw/matching.md#bmw-variants) and review US availability.
- [x] Resolve [Ferrari variants](data-raw/matching.md#ferrari-variants) and separate the SF90 XX prices by body.
- [x] Resolve [Volvo variants](data-raw/matching.md#volvo-variants) and check US launch years and standard wheels.
- [x] Resolve [Mercedes-Benz variants](data-raw/matching.md#mercedes-benz-variants) and separate EQ bodies and badges.
- [x] Resolve [Porsche variants](data-raw/matching.md#porsche-variants) and separate Taycan battery options and body styles.
- [x] Review [Rolls-Royce Spectre variants](data-raw/matching.md#rolls-royce-variants) by badge and wheel size.
- [x] Review [BYD e6 fleet pricing and battery changes](data-raw/matching.md#byd-variants) by model year.
- [x] Resolve [Lucid variants](data-raw/matching.md#lucid-variants) by trim and wheel size.

| Make | Missing at baseline | After steps 1–4 | After BYD review |
| --- | ---: | ---: | ---: |
| Tesla | 39 | 30 | 9 |
| Ford | 27 | 20 | 11 |
| Rivian | 67 | 66 | 16 |
| BMW | 42 | 15 | 9 |
| Ferrari | 12 | 12 | 0 |
| Volvo | 19 | 11 | 4 |
| Mercedes-Benz | 26 | 9 | 0 |
| Porsche | 28 | 9 | 0 |
| Rolls-Royce | 8 | 8 | 2 |
| BYD | 7 | 7 | 6 |
| MINI | 9 | 5 | 5 |
| Audi | 16 | 3 | 3 |

The Rivian review filled 50 gaps across 111 EPA IDs. Fourteen 2024
configurations gained exact CarSheet prices, including one with a listed
price already. InsideEVs filled 26 gaps and common CarSheet starting prices
filled 11. No previously populated prices or ranges changed. All 16
remaining Rivian gaps are from 2025. Reserve them for a later source review.
Plug-in coverage rose to 1,272 of 1,511 (84.2%), leaving 204 BEVs and 35 PHEVs.

The Tesla review filled 21 of 30 gaps with listed prices. Cars.com supplied
12, InsideEVs five and CarSheet four. Seven intervals narrowed to single
prices. Two incorrect CarSheet matches gave way to EPA listing prices on
IDs 41515 and 42279. The review added seven prices to the EPA extract.
No selected ranges changed and no ID lost price coverage. Plug-in coverage
rose to 1,293 of 1,511 (85.6%), leaving 183 BEVs and 35 PHEVs.

The Ford review filled nine gaps across 85 plug-ins. Five Lightnings and
four Mach-Es gained prices. Four more IDs with listed prices gained bounds.
Two new listed prices replaced an unsupported CarSheet price on ID 46513.
Four intervals narrowed, and Ford's standard-range AWD
prices replaced the GT price on 47824. All selected ranges stayed
unchanged. Plug-in coverage rose to 1,302 of 1,511 (86.2%), leaving
174 BEVs and 35 PHEVs.

The BMW review filled ten gaps across 164 plug-ins and withdrew four
disputed DriveClean prices. Six i3 and i3s intervals and two i8 Roadster
intervals narrowed to single prices. Six IDs gained bounds, while three
2024 iX IDs moved to wheel-specific listed prices only. The nine remaining
gaps cover the lease-only ActiveE, six iX xDrive40s and two 2025 i4
eDrive35s. All selected ranges stayed unchanged. Plug-in price coverage
rose to 1,308 of 1,511 (86.6%), leaving 168 BEVs and 35 PHEVs.

The Ferrari review filled all 12 gaps with listed prices. DriveClean
filled five, Cars.com four and CarGurus three. The two 2024 SF90s gained
distinct DriveClean prices while retaining the shared AFDC price in the
source field. No MSRP bounds or ranges changed. Plug-in coverage rose to
1,320 of 1,511 (87.4%), leaving 168 BEVs and 23 PHEVs.

The Volvo review filled eight gaps and withdrew the 2025 EX30 Single
Motor price on 48450. CarSheet priced the 2021 XC40, Volvo priced six
EX40 and EX90 configurations, and DriveClean supplied a listed price
for the EX30 on 20-inch wheels. Manufacturer prices expanded the
19-inch EX30 and XC60 T8 intervals. Both EC40s and both single-motor
EX30s remain unpriced for 2025. All ranges stayed unchanged. Plug-in
price coverage rose to 1,327 of 1,511 (87.8%), leaving 161 BEVs and 23
PHEVs.

The Mercedes-Benz review filled all nine gaps and added MSRP bounds
for six configurations that previously had only a listed price. Three
EQS sedan intervals narrowed to single prices. Three 2023 EQS SUVs now
have intervals covering Premium, Exclusive and Pinnacle. All 77 Mercedes-Benz
plug-ins have bounds. No selected ranges changed. Plug-in price coverage
rose to 1,336 of 1,511 (88.4%), leaving 155 BEVs and 20 PHEVs.
The Porsche review filled nine gaps across 133 plug-ins. Porsche supplied
three MSRPs. InsideEVs supplied three listed prices, CarSheet two and
Cars.com one. Ten IDs gained bounds, and four Taycan Plus configurations
moved to listed prices only. Of 46 narrower intervals, 42 became single
prices. No ranges changed. Plug-in coverage rose to 1,345 of 1,511 (89.0%),
leaving 146 BEVs and 20 PHEVs.

The Rolls-Royce review added six Cars.com starting prices. Both 2024
Black Badge wheel sizes remain unpriced. All ranges and MSRP bounds
stayed unchanged. Plug-in price coverage rose to 1,351 of 1,511 (89.4%),
leaving 140 BEVs and 20 PHEVs.

The BYD review added a 2012 e6 fleet listing and a 2018 battery label.
Six BYD prices remain open. Plug-in coverage rose to 1,352 of 1,511 (89.5%),
leaving 139 BEVs and 20 PHEVs without prices.

The Lucid review filled seven gaps with listed prices, five from DriveClean
and two from InsideEVs. Three CarSheet matches and one EPA listing gave
the wrong trim or wheel price, so 44495, 46305, 46308 and 46311 moved to
listed prices only. All ranges stayed unchanged. Plug-in coverage rose to
1,359 of 1,511 (89.9%), leaving 132 BEVs and 20 PHEVs without prices.

For each make, keep the original labels, check drive terminology and
verify wheel costs. **Check** that different packs and performance versions
stay separate even when ranges agree. If only a common starting price is
supported, keep it as a listed price and leave the wheel-specific MSRP unknown.

### 6. Expose match quality and conflicting evidence

- [x] Define and document the [match quality and conflict fields](vignettes/quality.qmd#match-quality-and-conflicts).

The file gained `match_method`, `match_quality`, `msrp_type`, `msrp_n_sources`,
`msrp_conflict`, `range_conflict` and `manually_reviewed`. All existing
columns stayed unchanged.

We compared every pair of prices for the same configuration, beyond the 57
listed prices outside the selected bounds. Prices disagree on 99 plug-ins.
The [price review](data-raw/price-review.csv) explains 41 by destination
fees, price dates, options or trim coverage. The other 58 carry
`msrp_conflict`. Sixteen PHEV listings with more electric-only miles than
charge-depleting miles carry `range_conflict`.

Take the 58 unexplained differences to step 9. Start with the largest,
such as 43403, 47915, 48660, 43322 and 46025. The five 2025 Cayennes
(49023–49026 and 49028) differ by $1,700–$1,800, less than Porsche's
$1,995 delivery fee. Add an entry to the review only with evidence.

### 7. Produce a data quality report on each build

- [x] Generate a [Markdown summary](data-raw/quality-report.md) from the saved inputs and previous release.

Every build now writes the [report](data-raw/README.md#rebuild-and-test). The baseline
is the published commit in [previous-release.txt](data-raw/previous-release.txt),
currently `d3c6021`. Tests reconcile the totals to the Parquet file, rebuild
the report from identical inputs, and cover a first release, an EPA revision
and a new unmatched ID. The report lists 152 unpriced plug-ins, 58 price
conflicts and 11,778 records with several CarSheet trims. The widest
CarSheet intervals mix distinct models. For example, four 2021 Mercedes-AMG
GT configurations share $118,600–$325,000. These are candidates for step 8.

Report coverage by model year, make and powertrain for price, each range
measure, horsepower and battery capacity. List new EPA IDs awaiting matches,
ambiguous links, conflicting sources and changed or lost values. Separate
changes to the EPA population from changes to matching rules.

**Check** that totals reconcile to the Parquet file, repeated builds on
identical inputs produce no changes and the first run can establish a
baseline without a previous release.

### 8. Publish trims with stable Open Vehicle Specs IDs

- [x] Pilot separate trim rows and choose the format.
- [x] Publish [trims.parquet](vignettes/get-started.qmd#trims) with permanent IDs.

The pilot repeated every vehicle column on each trim. We chose a second file
instead. [vehicles.parquet](data-raw/output/vehicles.parquet) stays one row per EPA ID
and follows EPA updates. [trims.parquet](data-raw/output/trims.parquet) holds only what
differs by trim and joins on `id`. MSRP differs between trims on 98% of the
6,086 vehicles with several identified trims, and curb weight on 47%.
Electric range differed on one, so range stays in the vehicle file.

The file lists 24,762 trims for 12,949 vehicles, including 1,196 trims for 762
plug-ins. CarSheet defines 24,600 trims. The trim prices reproduce the bounds
in the vehicle file for every listed vehicle. Tests cover the Kia split, a
shared trim, a trim with two sources, and ID stability across reordering,
renaming, splits and removals.

Vehicles that still lack trims because several EPA IDs share a CarSheet trim,
a label repeats or a rating is missing are candidates for step 9.

### 9. Fill remaining gaps with individual web sources

- [ ] Use the quality report to choose missing fields that remain after the repeatable collection and matching steps.

The first batch filled seven prices from [individual sources](data-raw/matching.md#individual-price-sources),
and two of those vehicles also gained trims, for a total of 24,765 trims on
12,951 vehicles. The second batch filled nine more, for the MINI, Kia Soul EV
and Dodge Charger Daytona. That leaves 120 BEVs and 16 PHEVs without a price.
Coverage is 1,375 of 1,511 plug-ins (91.0%).

DriveClean refuses scripts, so the owner saves its Specs & Trims pages and a
[reader](data-raw/README.md#add-driveclean-prices) checks each price against EPA. The first two
pages, for the 2025 Rivian R1S and R1T, matched on all 40 vehicles and agreed
with all 15 prices already saved. They filled 16 gaps. The next 29 pages filled
27 more, and CarSheet filled two for the 2023 Range Rover plug-ins. That leaves
79 BEVs and 12 PHEVs. Coverage is 1,420 of 1,511 plug-ins (94.0%).

The [largest conflicts](data-raw/matching.md#largest-price-conflicts) exposed Range Rover
Sports linked to Range Rover trims. Fixing that rule matched 399 more vehicles to
trims and removed 28 wrong matches. That gave 25,348 trims on 13,322 vehicles,
and 1,422 plug-ins (94.1%) have a price.

- [x] Search for the 11 price conflicts above 5%. Four are resolved.
- [x] Search for the other conflicts and gaps. This explained 21 conflicts and
  filled 18 gaps. Letting AWD match 4WD when every rating agrees added trims to
  639 more vehicles. There are now 26,569 trims on 13,894 vehicles, and 1,440
  plug-ins (95.3%) have a price.
- [x] Compare the 41 remaining conflicts with [dated prices](data-raw/matching.md#price-dates-on-december-25-2026).
  Eleven came from different dates or model years.
- [ ] Review the remaining 30 flagged conflicts and 71 gaps as evidence appears.
  Of the gaps, 49 predate 2022 and many were leased or sold only to fleets.

The BYD review started [manual-values.csv](data-raw/manual-values.csv)
with two observations. The build currently accepts a single configuration-wide
observation per EPA ID and field for listed USD prices and Ah battery labels.
Extend this to multiple sources and to trim-specific values, keyed by `ovs_id`,
in this step.

Maintain this file as evidence accumulates. Where the crosswalk
records a match decision, this file records **one observed value per
vehicle, field and source**. A source covering just one vehicle is useful.
Prefer a manufacturer price sheet, specification page or official label.

| Proposed columns | What to record |
| --- | --- |
| `epa_id`, `ovs_id` | Always identify the EPA configuration. Include the project ID when the fact applies to a specific trim. |
| `year`, `make`, `model`, `trim` | Vehicle identity as a check against the source. Leave trim blank for configuration-wide facts. |
| `field`, `value`, `unit` | One named measurement, such as MSRP in USD, electric-only range in miles or battery capacity in kWh. |
| `source`, `source_name`, `source_url`, `source_date`, `accessed_date` | Source code, publisher, direct link, publication date if available and date consulted. |
| `notes` | Page or table, trim applicability, price exclusions, range definition and any conversion or correction. |

Append new evidence and retain prior observations. Validate IDs, field names,
units and scope. Fill only missing values automatically. Send disagreements
to review and record the decision. Keep each selected value traceable to
its CSV entry. Leave unverified values missing.

**Check** that a price for one trim cannot spread to its siblings, a range
entry cannot change another field and a later automated source cannot
silently overwrite a conflicting observation. Rebuild and update the
quality report after each batch.

### 10. Convert the project to an R package and website

- [x] Record the baseline. Both files read the same in `nanoparquet` and `arrow`,
  and `id` and `ovs_id` are unique.
- [x] Add the package. `ovs_data()` returns the vehicles or the trims.
- [x] Draw the speedometer logo in the redline palette with [logo.R](data-raw/logo.R).
- [x] Move the pipeline as mapped below. The rebuilt files are identical to the
  baseline, byte for byte.
- [x] Write the [dictionary](data-raw/dictionary.csv) for both tables and the [release script](data-raw/release.R).
- [x] Split the README into a short home page, [website pages](vignettes/),
  [build instructions](data-raw/README.md) and [matching decisions](data-raw/matching.md).
- [x] Publish the first data release, `data-2026.12.24`.
- [x] Add the check and website [workflows](.github/workflows/).
- [x] Publish the [website](https://jhelvy.github.io/ovs/) from the `gh-pages` branch.
- [x] Make the website dictionary searchable and sortable.
- [x] Add a worked example with a chart to the Get started page.
- [x] Split Sources and methods into sources, coverage and match quality, and license.
- [x] Add a site description, a sitemap and dataset markup for search engines.
- [x] Include both tables in the package with help pages, and license the data under
  CC BY 4.0. The handoff kept data out of the package, but they add only 2 MB.

| Before | After |
| --- | --- |
| `code/*.R` build scripts | `data-raw/code/` |
| `code/test*.R` | `data-raw/tests/` |
| `code/LICENSE` | `LICENSE.md` |
| `data/*.parquet` | `data-raw/output/` |
| `data/quality-report.md` | `data-raw/quality-report.md` |
| `data-raw/` source files, reviews and ID registry | No change |
| `alternative-data-sources.md` | `data-raw/alternative-data-sources.md` |
| `README.md` | Short home page, with the detail in `vignettes/`, `data-raw/README.md` and `data-raw/matching.md` |

| Baseline file | Rows | Columns | MD5 |
| --- | ---: | ---: | --- |
| `vehicles.parquet` | 48,671 | 150 | `c18b38d2e6400b07e4d23b550fcb9895` |
| `trims.parquet` | 26,569 | 8 | `7d2d806b51e953c8e8523f758cf160a3` |

The owner's handoff describes a CRAN package without data, GitHub data
releases, and a Quarto website built with altdoc. It predates the two-file
format, so adapt it as follows.

- It assumes one `data.parquet`. Release `vehicles.parquet` and `trims.parquet`
  with the dictionary and manifest, and let `ovs_data()` choose between them.
  Cover both files in the dictionary and the release checks.
- The row keys are `id` for vehicles and `ovs_id` for trims.
- Keep the ID registry with the build inputs. Losing it would change every ID.
- Check that `nanoparquet` reads both files. `trims.parquet` uses only integer,
  number and text columns.
- Data files are already in git history. Decide separately whether to stop
  committing them.
- Use the gauge (speedometer) logo in a new color palette.
- The [source terms](vignettes/license.qmd#terms-of-each-source) are now recorded. The owner
  prefers to keep data where terms are unclear. The owner decided to keep all
  collected data, and to keep the [23 second sources](data-raw/price-alternatives.csv)
  found for restricted prices on file. Remove nothing without asking.
