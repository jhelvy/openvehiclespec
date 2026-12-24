# Open Vehicle Spec

[Download vehicles.parquet](https://raw.githubusercontent.com/jhelvy/openvehiclespec/main/data-raw/output/vehicles.parquet) · [Download trims.parquet](https://raw.githubusercontent.com/jhelvy/openvehiclespec/main/data-raw/output/trims.parquet) · [Source files](data-raw/) · [Build scripts](data-raw/code/) · [Quality report](data-raw/quality-report.md) · [Harmonization roadmap](ROADMAP.md)

Open Vehicle Spec adds prices, driving range and other specifications to the US
[FuelEconomy.gov vehicle table](https://www.fueleconomy.gov/feg/download.shtml).
It has two files that join on the EPA `id`.

| File | One row per | Holds |
| --- | --- | --- |
| [vehicles.parquet](data-raw/output/vehicles.parquet) | EPA vehicle ID | Every EPA field, plus prices, range and match evidence for the vehicle |
| [trims.parquet](data-raw/output/trims.parquet) | Retail trim | Only what differs by trim, such as name, MSRP, horsepower and curb weight |

In the vehicle file each row represents **one EPA vehicle ID**. A model can have several IDs for
different engines, transmissions, wheel sizes or other configurations. Multiple
retail trims can share an ID. See [Trims](#trims) for those.

**Current snapshot** — 48,671 EPA records with 150 columns, model years 1984–2026,
and 26,569 trims for 13,894 of those vehicles.
The EPA file is an archived copy dated August 13, 2025. It contains just 10
records for 2026. Use the [refresh instructions](#refresh-the-data) before
drawing conclusions about recent models.

## Using the file

Read the downloaded file with R and Arrow. From the repository root, run

```r
vehicles <- arrow::read_parquet("data-raw/output/vehicles.parquet")

vehicles |>
  dplyr::filter(id %in% c(47809, 48370)) |>
  dplyr::select(id, year, make, model, electric_range_mi,
                msrp_usd, msrp_min_usd, msrp_max_usd, msrp_source)
```

| EPA ID | Model | Electric miles | MSRP in US dollars |
| --- | --- | ---: | ---: |
| 47809 | 2024 Acura ZDX RWD | 313 | 64,500 |
| 48370 | 2025 Kia Niro Electric | 253 | 39,600–44,600 |

Two EV Compare trims reference the Kia's EPA ID. The file keeps both prices
as bounds and leaves `msrp_usd` empty. The bounds describe the observed
candidates. They may miss other trims. Even a single price can come from just
one observed candidate, so check the source IDs before using it as a trim price.

### Trims

Join the trims to the vehicle file by `id`.

```r
trims <- arrow::read_parquet("data-raw/output/trims.parquet")

trims |>
  dplyr::filter(id == 48666) |>
  dplyr::left_join(dplyr::select(vehicles, id, year, make, model), by = "id")
```

| `ovs_id` | `id` | `trim` | `msrp_usd` | Vehicle |
| --- | ---: | --- | ---: | --- |
| OVS-024672 | 48666 | EX | 34,490 | 2025 Kia Niro Plug-in Hybrid |
| OVS-024673 | 48666 | SX Touring | 40,790 | 2025 Kia Niro Plug-in Hybrid |

| Field | Meaning |
| --- | --- |
| `ovs_id` | Permanent Open Vehicle Spec ID for the trim. |
| `id` | EPA vehicle ID. A vehicle has one row per identified trim. |
| `trim` | Name from the first source listed. Manufacturer and EV Compare names drop a repeated model name or final drive label. |
| `msrp_usd` | MSRP for the trim in nominal dollars as reported. Never missing. |
| `horsepower`, `curb_weight_lbs` | From CarSheet. |
| `battery_kwh` | Usable battery energy from EV Compare. |
| `sources` | Sources for the row, separated by a vertical bar. The first supplies the name and price. |

A vehicle is listed when one source names every trim it links to that EPA ID
without repeating a label. Manufacturer prices come first, then EV Compare,
then CarSheet. CarSheet must also match EPA's ratings exactly, and no other
EPA ID can claim any of its trims. A second source adds values only when its
trim name matches.

- **The list may be incomplete.** A vehicle with one listed trim can have others.
- **A vehicle with no trims is unresolved**, not trimless. The 2021 AMG GT
  Coupe (43518) and Roadster (43521) both match the Base coupe, so neither
  can claim it. Use the price bounds in the vehicle file.
- **Range is in the vehicle file.** EPA rates range by ID, so a trim with a
  different rating normally has its own ID.
- **Prices keep the vehicle file's source order.** The lowest and highest trim
  prices equal `msrp_min_usd` and `msrp_max_usd`. Known [price differences](#match-quality-and-conflicts),
  such as delivery fees in some EV Compare prices, apply here too.

The [registry](data-raw/ovs-registry.csv) assigns each `ovs_id` from the EPA ID
and trim name. Row order, prices, new sources, capitalization and punctuation
never change it. IDs are never reused. A trim that drops out keeps its ID in
case the evidence returns. If a new name appears while another goes missing on
the same vehicle, the build stops. Correct `trim` in the registry to keep the
ID after a rename. For a split or merge, fill in `retired` with the date and,
after the next build, `successors` with the new IDs separated by a vertical bar.

### Plug-in vehicle coverage

| EPA configurations | Total | MSRP or interval | Listed price only | Any price | Price missing |
| --- | ---: | ---: | ---: | ---: | ---: |
| Battery electric | 1,107 | 709 | 334 | 1,043 | 64 |
| Plug-in hybrid | 404 | 370 | 27 | 397 | 7 |
| Combined | 1,511 | 1,079 | 361 | 1,440 | 71 |

The initial build priced 666 plug-in configurations. The first source review
added 406. EPA listing reviews added 65 PHEVs and 84 BEVs. Matching on
electric-only miles added the 2021 BMW 745e xDrive (ID 42647).
The manufacturer reviews filled 50 gaps for [Rivian](#rivian-variants),
21 for [Tesla](#tesla-variants), nine for [Ford](#ford-variants), ten for
[BMW](#bmw-variants), 12 for [Ferrari](#ferrari-variants), eight for
[Volvo](#volvo-variants), nine for [Mercedes-Benz](#mercedes-benz-variants),
nine for [Porsche](#porsche-variants), six for [Rolls-Royce](#rolls-royce-variants),
one for [BYD](#byd-variants) and seven for [Lucid](#lucid-variants).
[Individual sources](#individual-price-sources) filled 33 more, and
[saved DriveClean pages](#add-driveclean-prices) another 43.
Preferring CarSheet's [longer model names](#matching-decisions) filled two, and
allowing for different AWD and 4WD labels filled three.
We also withdrew four disputed BMW prices and
one Volvo price announced before the US launch.
Use `msrp_min_usd` and `msrp_max_usd` for observed
price bounds. If those are missing, `listed_msrp_usd` may provide a starting
price. Counting any price gives 95.3% coverage across plug-ins.

All 1,511 plug-ins have a positive EPA range figure. For 387 of 404 PHEVs
we can also identify the upper end of electric-only driving distance.
Use `all_electric_range_mi` for that comparison. The other 17 are unknown.
Every PHEV has at least a price or an electric-only range.

### Coverage across all powertrains

| Field or match | EPA records |
| --- | ---: |
| CarSheet candidates under the model rule | 14,700 |
| CarSheet candidates under the base model and rating rule | 7,583 |
| CarSheet candidates under the drive label rule | 639 |
| EV Compare candidates linked by EPA ID | 64 |
| CarSheet candidates under the reviewed PHEV rule | 35 |
| CarSheet candidates under the reviewed BEV rule | 9 |
| At least one price or price interval excluding listed prices | 23,317 |
| Any price including listed prices | 23,678 |
| One price | 10,390 |
| Different low and high prices | 12,927 |
| EPA battery electric range | 1,107 |
| EPA plug-in hybrid charge-depleting range | 404 |

The five CarSheet categories are mutually exclusive. EV Compare can overlap any of them.
Coverage measures how often a rule found candidates. It does not measure
match accuracy. Counts give each configuration equal weight, regardless of sales.

## Sources and scope

| Input | Snapshot | Contribution |
| --- | --- | --- |
| [EPA and DOE Find a Car](https://www.fueleconomy.gov/feg/ws/) · [CSV](data-raw/vehicles.csv) | Archived August 2025 | All 84 source fields, including vehicle ID, model year, fuel, drive, efficiency, range and emissions. Determines the set and order of rows. |
| [CarSheet](https://carsheet.io/) · [Parquet](data-raw/carsheet.parquet) · [column dictionary](data-raw/carsheet-columns.csv) | December 22, 2026 scrape, 65,310 rows from 1990 through a partial 2025 | Historical trims, MSRP, horsepower, curb weight and range. The input is the parsed output of the separate CarSheet scraper. |
| [EV Compare](https://evcompare.org/data/evs.json) · [selected fields](data-raw/evcompare.json) | September 2, 2026, 154 BEV trims for 2024–2027 | Recent BEV prices, usable battery capacity and DC charging power. The extract retains the identifiers, URLs and values used by the build. |

### Additional plug-in sources

The following extracts are targeted selections reviewed on December 22–24,
2026 using publicly indexed pages and guides. They can be older than the
current pages. The offline build uses saved extracts. Each row records
the EPA configuration that was checked. Coverage depends on which models were
reviewed and which pages were available.

| Input | Coverage and use |
| --- | --- |
| [California DriveClean](https://driveclean.ca.gov/search-vehicles) · [extract](data-raw/driveclean.csv) | 396 listed prices for 2022–2025. Match the site's EPA ID, year, make and model. For [saved Specs & Trims pages](#add-driveclean-prices), which omit the ID, match the exact name, range and MPGe ratings. The URL points to the source page, which can contain multiple years. |
| InsideEVs [2023 R1S](https://insideevs.com/news/681908/rivian-r1s-dualmotor-large-epa-range/), [2023 R1T](https://insideevs.com/news/681777/rivian-r1t-dual-motor-large-epa-range/) and [2024 custom orders](https://insideevs.com/news/720975/rivian-cut-r1s-r1t-prices-existing-inventory/) · [extract](data-raw/insideevs.csv) | 40 Rivian, five [Tesla](#tesla-variants), nine [Ford](#ford-variants), 37 [BMW](#bmw-variants), eight [Mercedes-Benz](#mercedes-benz-variants), eight [Porsche](#porsche-variants) and 33 [Lucid](#lucid-variants) base prices. Check model year, body, powertrain, variant and wheels. Exclude destination, tax credits and inventory discounts. Retain the published label and URL. |
| [Cars.com trim tables](https://www.cars.com/research/tesla-model_s-2015/trims/) and [specifications](https://www.cars.com/research/ferrari-296_gts-2023/specs/) · [extract](data-raw/cars-com.csv) | Starting prices for 12 Tesla, 11 Ferrari, three Mercedes-Benz, three MINI, one Kia, one Porsche and six [Rolls-Royce](#rolls-royce-variants) IDs. Match model, year, drive, body and trim. Keep the published style label and URL. |
| CarGurus US SF90 trims for [2021](https://www.cargurus.com/research/2021-Ferrari-SF90-c31168) and [2025](https://www.cargurus.com/research/2025-Ferrari-SF90-c33302) · [extract](data-raw/cargurus.csv) | Four base MSRPs. Match year, model, variant and drive in the trim specifications. Exclude used listings and market averages. |
| DOE Alternative Fuels Data Center guides for [2023](https://afdc.energy.gov/files/u/publication/model-year-2023-vehicles), [2024](https://afdc.energy.gov/files/u/publication/model-year-2024-vehicles) and [2025](https://afdc.energy.gov/files/u/publication/model-year-2025-vehicles) · [extract](data-raw/afdc.csv) | 68 configurations. Match the model and variant within the year, then require both published distances to agree with EPA. Skip ambiguous groups. Retain the PDF page, base MSRP, battery capacity and reported distances. |
| [Individual observations](data-raw/manual-values.csv) | [BYD e6](#byd-variants) fleet MSRP for 2012 and battery label for 2018, and 12 [starting prices](#individual-price-sources). Match `epa_id`, year, make, model and field. Each observation records its publisher, URL, dates and rationale. |
| [Manufacturer pricing](data-raw/manufacturer.csv) | 117 trim prices for 77 IDs from Ford, Honda, Hyundai, Kia, Mazda, Mercedes-Benz, Porsche, Toyota and [Volvo](#volvo-variants). Each row identifies a trim, US price and source URL. Match drive and trim within model year. For Kia's [EV6](https://www.kiamedia.com/us/en/models/ev6/2025/specifications) and [EV9](https://www.kiamedia.com/us/en/models/ev9/2025/specifications), check range by drive and trim. |
| [FuelEconomy.gov individual listings](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=32484) · [extract](data-raw/epa-listings.csv) | 616 EPA IDs with 558 prices or intervals and 387 electric-only range values. Replace `32484` in the link with the row's EPA ID. See the [review log](data-raw/epa-listings-review.csv) for the PHEV, BEV, Tesla, Ford, BMW, Volvo, Mercedes-Benz and Porsche reviews and [collection instructions](#collect-individual-epa-listings). |

An EV Compare trim for a year missing from EPA stays in the input file until its
EPA record arrives. CarSheet has only 565 rows for 2025. Recent gasoline
and hybrid prices are particularly sparse.

[Source research](data-raw/alternative-data-sources.md) lists other possibilities.
Washington's registration data describe vehicles on the road, which would
change the unit of observation. The alternative-fuel catalog has limited
trim pricing. Road-test ranges use other test procedures. These sources and
paid feeds contribute no values to this file.

## Data dictionary

The original EPA names and units follow the [Find a Car field definitions](https://www.fueleconomy.gov/feg/ws/).
For example, `comb08` is combined fuel economy for the primary fuel,
`combE` is electricity consumption in kWh per 100 miles, and `rangeA` refers
to the second fuel. The CSV reader treats blanks and `NA` as missing. It keeps
`rangeA` and `tCharger` as text and preserves EPA's numeric sentinel values
in the original fields. The following fields are added.

| Fields | Meaning |
| --- | --- |
| `powertrain` | EPA-derived class. Values are `gasoline`, `diesel`, `flex` (flex fuel), `cng` (compressed natural gas), `hev` (hybrid), `phev` (plug-in hybrid), `bev` (battery electric), `fcev` (fuel cell) or `other`. |
| `msrp_min_usd`, `msrp_max_usd`, `msrp_usd` | Lowest and highest matched MSRP, plus a single value where the bounds coincide. Nominal dollars as reported. No adjustments for inflation, fees, taxes, options or incentives. |
| `msrp_source` | Selected source in order of preference, `manufacturer`, `evcompare`, `carsheet`, `epa_listing`. Missing when no bounds are available. |
| `epa_electric_mi`, `electric_range_mi`, `electric_range_source` | EPA-derived miles, selected miles and origin (`epa.range`, `epa.rangeA` or `carsheet`). See the PHEV qualification below. |
| `drivetrain` | Normalized EPA `drive` across makes. Values are `FWD`, `RWD`, `AWD`, `4WD` (including part-time), `4WD/AWD` or missing. |
| `battery_pack`, `motor_count`, `wheel_size_in`, `performance_variant` | Pack label, motor count, wheel diameter in inches and performance flag from Rivian R1, Tesla, Ford, BMW, Ferrari, Volvo, Mercedes-Benz, Porsche, Rolls-Royce, BYD and Lucid. Tesla pack numbers are badges. Rivian, Volvo and Rolls-Royce supply motor counts. Grouped wheel sizes have no single diameter. Unidentified attributes stay missing. |
| `listed_msrp_usd`, `listed_msrp_source` | Single listed price and source. Prefer `driveclean` for its direct ID, then `afdc`, `insideevs`, `cars_com`, `cargurus` and `carsheet_variant`. [Individual observations](data-raw/manual-values.csv) such as `nyc_tlc` and `kbb` fill in when these are missing. May exclude wheel packages and other options. |
| `insideevs_label`, `insideevs_base_msrp_usd`, `insideevs_url` | Published model label, base price for the wheel configuration and article URL. |
| `cars_com_label`, `cars_com_base_msrp_usd`, `cars_com_url` | Cars.com style, starting price and trim or specification URL. |
| `cargurus_label`, `cargurus_base_msrp_usd`, `cargurus_url` | CarGurus trim and drive label, base MSRP and model-year URL. |
| `carsheet_variant_id`, `carsheet_variant_trim`, `carsheet_variant_msrp_usd` | CarSheet ID, original trim and common starting price when only the underlying Rivian, Tesla, BMW, Porsche or Lucid variant matches. These links do not count toward `carsheet_n` or supply configuration bounds, range or specifications. |
| `driveclean_msrp_usd`, `driveclean_url` | DriveClean price and page. |
| `afdc_page`, `afdc_base_msrp_usd`, `afdc_battery_kwh`, `afdc_electric_mi`, `afdc_total_mi` | Guide page, starting price, reported capacity and guide distances. Battery capacity may differ from usable energy. The guide's electric distance is for cross-checking and can include blended use. |
| `manufacturer_min_usd`, `manufacturer_max_usd`, `epa_listing_min_usd`, `epa_listing_max_usd` | Prices by source before selection. A single price gives equal bounds. |
| `total_range_mi`, `charge_depleting_range_mi` | Positive EPA `range` for BEVs and PHEVs, and EPA `rangeA` in electric operation for PHEVs, respectively. Total already includes travel with a charged battery. |
| `epa_listing_electric_mi`, `all_electric_range_mi` | Upper end of the individual listing's electric-only range and the selected electric-only distance. BEVs use EPA `range`. PHEVs use the listing, then `rangeA` only if `phevBlended` is false. |
| `carsheet_match` | `model`, `base_rating`, `drive_label` or missing for automatic matches. A row with an explicitly included trim gets `reviewed_phev` for plug-in hybrids or `reviewed` otherwise. See the [crosswalk](#reviewed-carsheet-links) for individual decisions. |
| `carsheet_n`, `evcompare_n` | Number of candidate source rows. Zero means no accepted match. |
| `carsheet_ids`, `evcompare_ids` | Sorted source IDs separated by a vertical bar. Look them up in `carsheet_id` or EV Compare's `id`. |
| `carsheet_trim`, `evcompare_trim` | Source trim label when candidates agree. |
| `carsheet_msrp_min_usd`, `carsheet_msrp_max_usd`, `evcompare_msrp_min_usd`, `evcompare_msrp_max_usd` | Each source's own bounds before price selection. |
| `carsheet_horsepower`, `carsheet_curb_weight_lbs` | Reported brake horsepower and curb weight in pounds. |
| `carsheet_range_mi`, `carsheet_electric_mi` | CarSheet's general range for gasoline, diesel, flex-fuel and non-plug-in hybrid vehicles, and its separate electric range for BEVs and PHEVs, in miles. For PHEVs the latter can reflect either electric-only or charge-depleting miles. |
| `evcompare_battery_kwh`, `evcompare_max_dc_kw` | Usable battery energy in kWh and peak DC charging power in kW. |

### Match quality and conflicts

Seven fields describe the selected price and the evidence around it. They
are missing when a row has no price, except for the two conflict fields.
Those are missing whenever there was nothing to compare. Missing evidence
never counts as agreement. The rules live in [quality.R](data-raw/code/quality.R).

| Field | Values |
| --- | --- |
| `match_method` | How the source of the selected price was linked. `epa_id` when the source names the EPA ID (DriveClean, EPA listings and EV Compare) or, on saved DriveClean pages, repeats its exact name, range and ratings. `curated` for rows assigned by hand in a saved extract. `crosswalk`, `model`, `base_rating` and `drive_label` for CarSheet links. `trim` for a CarSheet starting price that ignores wheels or options. |
| `match_quality` | `exact` if the source names the EPA ID, or every candidate agrees on EPA's electric distance (plug-ins) or on city, highway and combined ratings. AFDC links also need both EPA distances. `reviewed` for other curated rows. `partial` if only some candidates or only the combined rating agree, or for a `trim` link. `unconfirmed` if no rating agrees, usually because CarSheet omits it. |
| `msrp_type` | `trim` for one identified trim. `common` for one price shared by several trims or published without naming a trim. `interval` for different low and high prices. `starting` if only `listed_msrp_usd` is available. |
| `msrp_n_sources` | Number of sources with the same bounds or a starting price equal to the lower bound, including the selected source. Several publishers draw on the same data, so this does not count independent confirmations. |
| `msrp_conflict` | `TRUE` for an unexplained disagreement among the prices for one configuration. Bounds disagree if they do not overlap and starting prices disagree if they differ at all. `FALSE` if prices agree or a [review](data-raw/price-review.csv) explains the difference. |
| `range_conflict` | `TRUE` if an EPA listing reports more electric-only miles than charge-depleting miles. `FALSE` if another source's distance is consistent with EPA's. |
| `manually_reviewed` | `TRUE` if a saved record covers this EPA ID, from a curated extract, DriveClean, the crosswalk, the price review or the EPA listing log. Reviews of a matching rule alone do not count. |

| Among 1,511 plug-ins | `TRUE` | `FALSE` | Missing |
| --- | ---: | ---: | ---: |
| `msrp_conflict` | 41 | 529 | 941 |
| `range_conflict` | 16 | 879 | 616 |
| `manually_reviewed` | 655 | 785 | 71 |

Across all powertrains, 19,955 of 23,678 prices have an `exact` match, 172
are `reviewed`, 2,336 are `partial` and 1,215 are `unconfirmed`.
No other powertrain has a second price source, so `msrp_conflict` is
missing there.

**Price differences.** Prices disagree on 106 plug-ins. The [price review](data-raw/price-review.csv)
explains 65 of them, 19 as `destination` fees, 18 as `price_date`, 16 as
`options` and 12 as `trim` coverage. Each entry records the lowest and
highest observed price. The build stops if those prices change, so an old
explanation cannot hide a new difference. The other 41 stay flagged. They
range from $50 on the 2023 V60 T8 (46262) to $16,000 on the 2024 Model X
(47915). A flag does not identify which source is wrong.
The CarSheet common starting price is excluded because it ignores wheels
and options by design.

## Matching decisions

The rules live in [harmonize.R](data-raw/code/harmonize.R) and [enrich.R](data-raw/code/enrich.R). Each source is reduced
to one candidate summary per EPA ID before joining. A source row can be
a candidate for more than one EPA ID. Do not sum candidate counts to
estimate the number of distinct retail trims.

1. **Classify powertrains.** EPA's `atvType` identifies electric vehicles,
   hybrids, fuel cells and flex-fuel vehicles. Primary fuel distinguishes diesel,
   natural gas and conventional gasoline. Unclassified records stay in the file.
   On the CarSheet side, separate flex fuel from gasoline. When the powertrain
   is missing, a cylinder description and positive electric range together
   suggest a PHEV. Leave other unknowns unmatched unless a [reviewed link](#reviewed-carsheet-links) identifies a PHEV.
2. **Match the CarSheet configuration.** Require equal year, make, model,
   powertrain, drive, manual or automatic transmission, and cylinder count
   (ignored for BEVs and fuel cells). Lowercase names and keep only ASCII
   letters, digits and plus signs. Strip a final EPA drive abbreviation from
   the model. Part-time 4WD counts as 4WD. EPA's combined 4WD/AWD category
   accepts either. A generic 2WD category cannot establish front or rear drive.
   Missing keys never match. Check explicit sedan, coupe, convertible, wagon
   and hatchback labels. For EPA door labels such as `5Dr`, count the hatch
   as one additional door on CarSheet hatchbacks. The [Rivian rule](#rivian-variants)
   checks additional trim details and accepts a specific drive label difference.
   The [Tesla rule](#tesla-variants) checks trim designations and wheel sizes.
   The [Ford rule](#ford-variants) separates Mach-E and Lightning variants.
   The [BMW rule](#bmw-variants) checks body labels, drive, trim and wheel size.
   The [Ferrari rule](#ferrari-variants) checks body style and excludes generic SF90 matches.
   The [Volvo rule](#volvo-variants) checks Recharge trims and ratings and excludes generic EX30 and EX90 matches.
   The [Mercedes-Benz rule](#mercedes-benz-variants) checks EQ bodies and badges and specific 4MATIC drive labels.
   The [Porsche rule](#porsche-variants) checks badges, bodies, battery options and combined ratings.
   The [Rolls-Royce rule](#rolls-royce-variants) excludes generic Spectre matches.
   The [Lucid rule](#lucid-variants) checks the full trim, ratings and wheel size.
3. **Resolve model differences.** Prefer the normalized model match. When both
   sources report range, require an exact match to EPA `range` for BEVs or
   [one of two EPA distances](#phev-range-matching) for PHEVs. Only when no
   model match survives, try EPA's `baseModel` with the same checks. If a
   longer CarSheet model of the same make and year starts EPA's model name,
   use that instead, so a Range Rover Sport never takes a Range Rover's trims.
   Reject a Chevrolet or GMC trim that names another series, such as an
   SLE 2500 for a 1500. This rule
   requires a known, matching distance for plug-ins or equal positive combined
   fuel economy for other vehicles. Never borrow a different model year.
   Engine displacement, wheel packages and options can still differ.
   As a last resort, let 4WD match AWD, since EPA and CarSheet often label the
   same car differently. This `drive_label` match needs all three fuel economy
   ratings to agree, the electric distance too for plug-ins, and any number in
   the name, such as E 350. It never reuses a trim that has a match under its
   own label. Porsche and Rivian are left out because their variants can share
   every rating.
4. **Separate shared CarSheet trims.** For gasoline, diesel and non-plug-in
   hybrids, compare positive city, highway and combined MPG with EPA's
   `city08`, `highway08` and `comb08`. Remove a mismatch only if the trim
   matches all three ratings on another EPA ID and the current ID has a
   trim matching all three. Both exact matches must pass the engine checks
   [described below](#carsheet-engine-review). Keep ties and trims with
   missing ratings or no exact match.
5. **Link EV Compare directly.** Read the EPA ID from the FuelEconomy.gov
   sticker or range reference. Reject conflicting IDs. Require a BEV with
   matching year, make and drive, allowing EV Compare AWD for EPA 4WD.
   When EPA reports range, require the same mileage. Keep the [2025 EX30 Single Motor](#volvo-variants)
   observation in the source fields only.
6. **Handle ambiguity.** Only report a trim or physical specification if all
   candidates for that source agree, including missingness. Keep minimum and
   maximum prices separately. A missing price makes that source's bounds
   unavailable. Prefer manufacturer bounds, then
   complete EV Compare bounds because of the direct ID link, then CarSheet
   and finally EPA individual listings. Exclude the two [2021 Taycan Plus](#porsche-variants)
   listing prices and the [2022 Air Grand Touring](#lucid-variants) listing price from bounds. Never average across trims.
7. **Keep range definitions separate.** Use positive EPA `range` for BEVs
   and positive integer `rangeA` for PHEVs whose second fuel is electricity.
   For PHEVs this is charge-depleting distance. Gasoline may also be used
   when `phevBlended` is true. Fall back only to agreed CarSheet electric
   miles. CarSheet's general range can exceed 1,000 miles for plug-ins, so
   it never supplies electric miles.

### CarSheet engine review

CarSheet has no separate displacement field. When a trim explicitly gives
liters such as `2.5L`, check that value against EPA's `displ` when available.
An EPA turbocharger (`tCharger`) or supercharger (`sCharger`) flag requires
corresponding CarSheet aspiration evidence. Twincharged engines support
both flags. A blank EPA flag leaves that check open. These checks determine
whether an MPG match can justify removing a weaker link. An exact MPG tie
can still leave multiple engines in the candidate set.

For example, the 2024 Dodge Durango AWD (ID 47425) previously included
six SRT trims, bringing its upper price to $107,200. The three remaining
R/T trims agree on 360 horsepower. Each SRT trim also retains its own match.

| EPA ID | Engine | City / highway / combined MPG | CarSheet trims | MSRP bounds |
| ---: | --- | --- | --- | ---: |
| 47425 | 5.7 L | 14 / 22 / 17 | R/T | $53,270–$59,770 |
| 47426 | 6.2 L | 12 / 17 / 13 | SRT Hellcat | $95,995–$107,200 |
| 47427 | 6.4 L | 13 / 19 / 15 | SRT 392 | $74,995–$86,200 |

The rule also separates the 2005 Jaguar X-Type manual 2.5 L and 3.0 L
(20725 and 20727), the 2018 Chevrolet Cruze automatic diesel sedan and
hatchback (39328 and 39337) and the 2019 Honda Insight Touring (40352)
from the EX and LX (40351). Some cases stay unresolved. The 2022 Hyundai
Sonata SEL shares all three ratings with turbocharged trims (43975).
The 2025 Kona N Line lacks MPG ratings in CarSheet, so it remains a
candidate for both front-wheel-drive configurations (47952 and 47953).

### PHEV range matching

CarSheet has one electric range field. For 130 PHEVs the EPA listing's
electric-only upper bound is shorter than the charge-depleting distance.
Join the listing by ID, year, make and model before selecting trims.
Accept a positive CarSheet distance that exactly matches either the
electric-only upper bound or EPA `rangeA`. Never use total range, round
to a nearby value or infer electric-only miles from a blended match.
The original `electric_range_mi` definition stays unchanged.

For the [2012 Prius Plug-in](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=32484),
CarSheet's 6 miles match the upper end of EPA's 0–6 electric-only interval.
EPA gives 11 blended miles and 540 total. The [2018–2021 Honda Clarity](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=39782)
similarly has 47 electric-only and 48 blended miles.

The [2023 Volvo XC60 T8](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=46629)
illustrates both conventions within one model. Five Core, Plus and Ultimate
trims report 35 miles. The [Polestar Engineered trim](https://www.groovecardirect.com/research/2023/volvo/xc60-recharge/eawd-t8-polestar-engineered-4dr-suv/)
reports 36 miles and a $74,150 MSRP before destination. [Volvo's 2022 launch ratings for the extended-range powertrain](https://www.volvocars.com/us/media/press-releases/11C10482DFEF2BC9/)
give both versions 35 electric-only miles, 63 MPGe and 28 MPG.
Keep all six candidates. Their prices span $57,200–$74,150, while the
EPA listing retains its own $57,200–$66,950 interval. Leave
`carsheet_electric_mi` blank because the trims disagree.

The [2022 XC60 Polestar Engineered](https://www.cars.com/research/volvo/xc60_recharge_plug_in_hybrid-2022/specs/422653/)
also extends the upper bound for ID 44268 from $61,750 to $69,500.
Its 18-mile rating keeps it separate from the 35-mile Extended Range
version (ID 45200, up to $70,000).

### Reviewed CarSheet links

The [crosswalk](data-raw/crosswalk.csv) records decisions about individual
EPA and CarSheet pairs. The first review includes 61 trims across 35 PHEV
configurations. It covers the Volt, ELR, Fusion Energi, C-Max Energi, Prius
Plug-in, Prius Prime, Accord Plug-In Hybrid, Clarity and Sonata Plug-in
Hybrid. All 61 lack a CarSheet powertrain label. Their combined ratings
agree with EPA gasoline MPG in 55 cases and electric MPGe in six.
The [Volvo review](#volvo-variants) adds 17 BEV links across seven IDs to
resolve differences in model names. The [Mercedes-Benz review](#mercedes-benz-variants)
adds two B250e links with matching MPGe ratings.

Four exclusions keep the 2016 ELR Base off the Sport record and separate
the 2024 Prius Prime SE from the XSE and XSE Premium. For example, the SE
matches the 52 MPG rating on EPA ID 47501. Its exclusion from the 48 MPG
record 47500 still applies if a later CarSheet refresh fills in its missing
powertrain and makes it eligible for an automatic match.

To review a link, append one row with the EPA `epa_id`, `source` (currently
only `carsheet`), `source_id` from `carsheet_id`, `decision`, `reason`,
`reference_url` and `reviewed_date` in YYYY-MM-DD format. Keep earlier rows.
The latest date for each `(epa_id, source, source_id)` determines the decision.
Duplicate dates for the same pair, unresolved IDs and incomplete reviews
stop the build.

- `include` treats the pair as a model match and can supply a missing PHEV
  label. The build stops if year, make, drive, transmission, cylinders,
  body, doors or plug-in range fail the usual checks. The engine comparison
  cannot discard an included trim.
- `exclude` removes the pair before choosing between model and base model
  matches. Other trims and other EPA IDs remain eligible.

### Rivian variants

For the 2024 and 2025 R1T and R1S, require the same body, model year and
automatic electric drivetrain. [Rivian calls the systems AWD](https://rivian.com/stories/difference-between-r1-drive-systems).
Accept CarSheet AWD for EPA 4WD within this rule. Preserve EPA's original
`drive` and the normalized `drivetrain`. Read Dual, Tri or Quad, the
Performance designation and the full pack name from EPA's `model`.
Require the corresponding full CarSheet trim label. For example,
[Standard and Standard+](https://rivian.com/stories/standard-pack-options)
are distinct, as are Large, Large Plus and Max.

For 2024, the [R1T](https://insideevs.com/news/721219/2024-rivian-r1t-epa-range-consumption-price/)
and [R1S](https://insideevs.com/news/721071/2024-rivian-r1s-epa-range-consumption-price/)
used 21-inch wheels by default. Only these rows can receive CarSheet MSRP
bounds, and only with exact EPA miles. Performance can change price without
changing range. Other wheels can change both.

| 2024 R1T EPA ID | Configuration | EPA miles | CarSheet MSRP | Selected listed price |
| ---: | --- | ---: | ---: | ---: |
| 47868 | Dual Large, 21 inch | 352 | $79,000 | — |
| 47869 | Dual Large, 22 inch | 341 | — | $81,500 from DriveClean and InsideEVs |
| 47876 | Performance Dual Large, 21 inch | 352 | $84,000 | — |
| 47870 | Dual Max, 21 inch | 410 | $89,000 | — |

For the other 2024 wheels and all 2025 variants, one unambiguous CarSheet
trim can supply a common starting price even if wheel ranges differ.
CarSheet lacks 2025 R1 ranges. Rivian's [R1T](https://assets.ctfassets.net/2md5qhoeajym/3UpbsXT5cIL6fLVALlqCaa/68bcc3b3d3031d8dba61bf4fbd9a0986/R1T-Compare-09-30-24.pdf)
and [R1S](https://assets.ctfassets.net/2md5qhoeajym/23Zy1iyi4SEoVbcLSUHAlH/b031b69fb056d6483d4b0aae79bc5b62/R1S-Compare-09-11-24.pdf)
guides show several wheel prices at the same diameter. Keep the starting
price separate and never calculate an option charge. DriveClean's
[R1S](https://driveclean.ca.gov/vehicle-specs-trims?make=Rivian&model=R1S&year=2025&fuel=34978)
and [R1T](https://driveclean.ca.gov/vehicle-specs-trims?make=Rivian&model=R1T&year=2025&fuel=34978)
pages price all 40 dual-motor versions of 2025 by wheel size. They filled 16
gaps and replaced nine CarSheet starting prices, six of which differed.
Its 2024 pages agree with every CarSheet price for 21-inch wheels and every
InsideEVs price they overlap, except on 47861.

InsideEVs supplies ten selected listed prices and 30 additional observations
alongside DriveClean. Keep All-Terrain prices separate from road wheels.
For 2023 ID 46993, the four motor ratings in `evMotor`, the All-Terrain
label and 274 EPA miles identify the Quad in the R1S table. The model name
alone leaves the pack and motor fields blank. For 2024 ID 47903, EPA says
Performance Dual Standard. Do not substitute the Standard+ price.
DriveClean takes priority where the sources disagree on IDs 47000, 47001
and 47861. For 47861, retain both $82,850 from DriveClean and $82,500 from
InsideEVs. The file assigns no wheel-specific MSRP from either listing.

### Tesla variants

For Models 3, S, X and Y from 2013 onward, match the full CarSheet trim
within the same model, year and drivetrain. Keep Standard Range Plus and
Long Range Plus distinct from the corresponding trims without Plus.
Both word orders of Long Range AWD Performance mean Performance. A bare
model or drive label maps to Base. The 2012 Model S has no trim designation
and retains its original interval. The 2014 Model S with EPA drive 4WD
gets no AWD exception. Leave unfamiliar suffixes such as AWD-I unresolved.

[Tesla's Model S specifications](https://www.tesla.com/sites/default/files/tesla-model-s.pdf#page=13)
distinguish 85, 85D and P85D. Preserve the numeric pack label separately
from the full trim. A P prefix, Performance or Plaid sets the performance
flag. Non-P D trims and other recognized Range labels set it to false.
When CarSheet lacks range for a D trim, require all three positive MPGe
ratings to agree before using its starting price. This supplies no trim
bounds. For ID 39831, retain CarSheet's $98,500 alongside the selected
[$96,000 Cars.com starting price](https://www.cars.com/research/tesla-model_x-2017/trims/).
The published trim table takes precedence over a match with missing range.
For ID 37238, use the [2016 70D](https://www.cars.com/research/tesla-model_s-2016/trims/)
at $75,000. The same table lists a separate 2016.5 version at $76,500.

When EPA names wheels, require exact range and a reviewed wheel size
for a full CarSheet match. These are 19 inches for Model S and 20 for
Models X and 3. A unique Performance or Plaid trim can still supply a
common starting price for other wheels or a different range. Keep the
CarSheet specifications off those rows. The [EPA listing review](data-raw/epa-listings-review.csv)
checked all nine IDs whose CarSheet matches changed and found seven prices.

| EPA ID | Reason for change | Previous bounds | Selected MSRP |
| ---: | --- | ---: | ---: |
| 40385, 40386 | 2018 Model 3 AWD, both rated at 310 miles | $55,000–$64,000 | $55,000 Long Range and $64,000 Performance |
| 41190, 41191 | 2019 Model 3 AWD, both rated at 310 miles | $47,990–$56,990 | $47,990 Long Range and $56,990 Performance |
| 41193 | 2019 Model S 100D, exclude Base | $85,000–$94,000 | $94,000 |
| 41515 | 2019 Model X Performance, exclude Base | $88,000 | [$104,990 from EPA](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=41515) |
| 42279 | 2020 Model 3 Performance, exclude Long Range | $46,990 | [$54,990 from EPA](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=42279) |
| 43403 | 2021 Model X Long Range Plus, exclude Long Range | $79,990–$104,990 | $79,990 from CarSheet. [EPA lists $99,990](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=43403). |
| 44051 | 2021 Model S Long Range, exclude Base | $89,990–$94,990 | $89,990 |

Use InsideEVs' US base prices before destination and incentives for
[2022 Model S and X Plaid](https://insideevs.com/news/592585/us-tesla-increased-prices-across-lineup/)
and [2023](https://insideevs.com/news/692446/tesla-increased-modelx-plaid-price-5000/)
and [2024 Model X Plaid](https://insideevs.com/news/719349/2024-tesla-modelx-epa-range-consumption/).
The 2024 table lists $92,990 for 20 inches and $98,490 for 22 inches.
For 2025, [Cars.com](https://www.cars.com/research/tesla-model_x-2025/trims/)
provides one $99,990 starting price. Both rows share it and neither
receives wheel-specific bounds. Never carry an option charge across years.

Nine IDs still lack prices. Tesla [canceled the 40 kWh pack](https://ir.tesla.com/press-release/tesla-model-s-sales-exceed-target)
(33612) and [discontinued the rear-drive 90 kWh option](https://electrek.co/2016/01/05/tesla-discontinued-the-90-kwh-battery-pack-option-for-rwd-model-s-now-only-available-with-awd/)
(37235). The 2020 tables lack matching versions for 42274, 42276, 42285
and 42289. For Model Y, leave 45017, 45196 and 48474 open. A
[regional inventory offer](https://insideevs.com/news/586630/tesla-modely-standard-range-awd-4680-delivery/)
for the 279-mile AWD does not establish a national starting price.
[DriveClean](https://driveclean.ca.gov/vehicle-specs-trims?make=Tesla&model=Model%20Y&year=2022&fuel=34978)
gives 45196 the Long Range price of $65,990 and lists the rear-drive 45017 at an
unconfirmed $64,990. Exclude both.

### Ford variants

For the 2021–2025 Mustang Mach-E and 2022–2025 F-150 Lightning, require
an exact CarSheet range and a compatible trim. Keep the original EPA
`model` and extract explicit pack labels such as `LFP`, `Extended`,
`ER1` and `ER2`. A blank pack means the name gave no label.

**Mustang Mach-E.** Match Select and Premium to standard versions, and
California Route 1 to either spelling of that trim. In 2021–2023 the
performance flag distinguishes GT Performance from GT. A GT with an
unspecified optional upgrade in 2024 or 2025 keeps a missing flag.

| EPA ID | Evidence and decision |
| --- | --- |
| 43603 and 44797 | Both 2021 AWD cars go 270 miles. Match the 90 MPGe First Edition at $58,900 and the 84 MPGe GT at $59,900 separately. The [EPA listing for 43603](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=43603) retains its wider interval. |
| 44798 | EPA lists $59,900. [InsideEVs](https://insideevs.com/news/515893/ford-mache-gt-performance-range/) lists the 260-mile GT Performance at $64,900. Keep both observations. |
| 46513 | CarSheet's 290-mile Premium AWD carries the $49,995 base price. [Ford priced the extended battery separately](https://s201.q4cdn.com/693218008/files/doc_news/2023/05/press-release-mustang-mach-e-23my.pdf#page=2). Drop the link and leave bounds empty. DriveClean lists $45,895 and InsideEVs lists $56,995. |
| 47824 | The 230-mile AWD previously matched a GT with no CarSheet range. Ford gives $43,495–$46,995 for standard-range AWD. The $53,995 GT belongs to 47826. |

For [2021](https://insideevs.com/news/515893/ford-mache-gt-performance-range/),
[2022](https://insideevs.com/news/567953/2022-ford-mache-range-efficiency/)
and [2023](https://insideevs.com/news/666124/2023-ford-mache-tesla-modely-comparison/),
retain InsideEVs' Premium extended-range and GT Performance prices
separately from [DriveClean](https://driveclean.ca.gov/taxonomy/term/44204?page=2).
DriveClean takes precedence for the listed field and can repeat the
base price across packages. For 2024 use [Ford's trim prices](https://www.fromtheroad.ford.com/us/en/articles/2024/electric-love--engineering-prowess-helps-enhance-mustang-mach-e)
before the $1,895 delivery fee. Check [wheels, drive and miles](https://insideevs.com/news/722612/2024-ford-mustang-mache-epa-range/)
and exclude optional performance and appearance upgrades.

**F-150 Lightning.** [Ford describes a 4x4 system](https://media.ford.com/content/dam/fordmedia/North%20America/US/product/2022/Ford-2022MY-Whats-New-Product-Guide.pdf#page=10).
Accept CarSheet 4WD for EPA AWD only on 2022–2024 Lightnings. Keep EPA's
drive fields unchanged and require equal positive city, highway and
combined MPGe. Match standard Pro and XLT, plus Lariat in 2022–2023.
Keep Platinum separate. The 2025 Flash matches ER2 in EV Compare.
Both it and Platinum go 300 miles.

- In 2022 the EPA interval spans $39,974–$90,874 on all three IDs.
  CarSheet narrows standard range to $39,974–$67,474 and Platinum to
  $90,874. Extended range retains the EPA interval and a
  [listed $72,474](https://driveclean.ca.gov/taxonomy/term/42292).
- Use [Ford's July 2023 revised prices](https://cdn.kscope.io/11f536b3cdf9de01eca4c04c9f28f748.pdf#page=3)
  before delivery and incentives. The extended-range XLT and Lariat
  span $69,995–$77,495. DriveClean's $80,974 matches an
  [earlier XLT price](https://insideevs.com/news/653849/2023-ford-f150-lightning-price-range/).
- In [2024](https://insideevs.com/news/715715/2024-ford-f150-lightning-prices-cut-5500usd/)
  Flash and Lariat share the 320-mile rating on 47818. The separate
  [Pro extended-range ID 47820](https://driveclean.ca.gov/taxonomy/term/42704)
  has identical ratings. Keep only its own $76,995 listing.

Eleven Ford IDs remain unpriced. Five Ranger EVs, two USPS Explorers and
the Th!nk predate 2010. [Ranger lease payments](https://www.theautochannel.com/news/press/date/19981203/press001158.html)
cannot establish MSRP. Leave the two special-service Fusion plug-ins
separate from retail Energi trims and the [delayed 2020 Escape PHEV](https://insideevs.com/news/452296/ford-escape-phev-delayed-2021-battery-quality/)
separate from the 2021 model.

### BMW variants

**i3 and i8.** Keep the amp-hour labels on the 2017–2018 i3 and flag
the i3s as the performance version. For 2018–2021 BEVs, match CarSheet
`Base` to i3 and `s` to i3s with exact range. In 2019–2021 both went
153 miles. Six shared intervals resolve to [$44,450 and $47,650](https://www.cars.com/research/bmw-i3-2019/specs/).
The [2020 i3s EPA interval](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=42513)
extends to $51,500, the price of the range extender. Keep that observation
separate. Match the [2019](https://www.press.bmwgroup.com/usa/article/attachment/T0276421EN_US/402586#page=1)
and [2020](https://www.cars.com/research/bmw-i8-2020/specs/) i8 Roadsters
to CarSheet Convertible. IDs 40080 and 42370 now carry $163,300. The
$147,500 coupe has its own EPA IDs.

**i4, i5, i7 and iX.** Match the full EPA designation to the CarSheet
trim, including the M50, M60 and M70 performance badges. CarSheet files
the four-door i4 Gran Coupe under Sedan. For the 2024 i4 M50 and
[xDrive40](https://www.press.bmwgroup.com/usa/article/detail/T0418502EN_US/bmw-model-updates-for-summer-2023),
[i5 M60](https://www.press.bmwgroup.com/usa/article/attachment/T0418778EN_US/624324#page=9)
and i7 xDrive60, accept EPA 4WD as CarSheet AWD for matching. Retain
EPA's drive label in the output.

For 2022–2024 require exact miles and the wheel diameter below before
using any CarSheet specifications or bounds. For other wheels, unmatched
distances and the partial 2025 scrape, a unique trim can supply only
a common starting price. Keep separate EPA listing prices where available.

| Model and wheel references | CarSheet trim and matching diameter in inches |
| --- | --- |
| i4 [2022](https://insideevs.com/news/557180/bmw-i4-tesla-model3-comparison/), [2023](https://insideevs.com/news/653198/2023-bmw-i4-brings-price-epa-range/), [2024](https://insideevs.com/news/700124/2024-bmw-i4-epa-range-pricing-overview/) | eDrive35, eDrive40 and xDrive40 on 18, M50 on 19 |
| [2024 i5](https://insideevs.com/news/700682/2024-bmw-i5-epa-range-pricing-overview/) | eDrive40 and M60 on 19 |
| i7 [2023](https://insideevs.com/news/653300/2023-bmw-i7-318miles-epa-range-price/), [2024](https://insideevs.com/news/700721/2024-bmw-i7-epa-range-pricing-overview/) | eDrive50 on 19, xDrive60 on 20, M70 on 21 |
| iX [2022](https://insideevs.com/news/556758/bmw-ix-324miles-epa-range/), [2023](https://insideevs.com/news/653476/2023-bmw-ix-xdrive50-m60-epa-range/), [2024](https://insideevs.com/news/700756/2024-bmw-ix-epa-range-pricing-overview/) | xDrive50 on 20, M60 on 21 |

InsideEVs supplies 37 US prices before destination for these four 2024
models and the 2023 and [2025 iX](https://insideevs.com/news/728229/2025-bmw-ix-range-pricing/).
All three 2024 iX xDrive50 versions report 307 miles and 83 combined MPGe.
Keep $87,100 as the CarSheet price for 20 inches (46942). Use only listed
prices of $88,050 and $89,000 for 21 and 22 inches (46943–46944).
Likewise the 22-inch M60 (46938) lists at $112,450 even though both
sizes get 296 miles. DriveClean supplies the 2025 i7 eDrive50 prices
for [19 inches](https://driveclean.ca.gov/taxonomy/term/42525) and
[20 inches](https://driveclean.ca.gov/taxonomy/term/42526).

**Nine unresolved US prices.** The December 23 review withdrew four
DriveClean observations from the accepted extract. Retain the EPA rows.

- BMW offered the [ActiveE](https://www.press.bmwgroup.com/usa/article/detail/T0124511EN_US)
  (32276) only for lease.
- The [2024 iX xDrive40](https://insideevs.com/news/700756/2024-bmw-ix-epa-range-pricing-overview/)
  was rated for Canada. The [2025 US lineup](https://www.edmunds.com/bmw/ix/2025/)
  also lists only xDrive50 and M60. Leave 46939–46941 and 48335–48337
  empty. Exclude [46941 at $89,000 and 48337 at $90,700](https://driveclean.ca.gov/taxonomy/term/42532)
  and [48335 at $87,250](https://driveclean.ca.gov/taxonomy/term/42530).
- For the 2025 i4 eDrive35 (48308–48309), an [early BMW pricing guide](https://bmwi.bimmerpost.com/forums/attachment.php?attachmentid=3469592#page=3)
  shows $52,800, but [Cars.com reports discontinuation](https://www.cars.com/articles/how-much-is-the-2025-bmw-i4-505165/).
  Exclude [48308 at $57,900](https://driveclean.ca.gov/taxonomy/term/42495),
  which matches the [eDrive40 starting price](https://insideevs.com/news/728082/2025-bmw-i4-more-epa-range/).
  [48309](https://driveclean.ca.gov/taxonomy/term/42496) lists 318 miles
  against EPA's 244.

### Ferrari variants

All 14 Ferrari plug-ins now have a listed price. The CarSheet snapshot
has no contemporary Ferrari trims. Leave MSRP bounds empty and keep EPA
distances. For CarSheet matching, require a coupe for Stradale and GTB,
and a convertible for Spider and GTS. The Spider suffix takes precedence.

EPA calls [ID 47217](https://www.fueleconomy.gov/feg/Find.do?action=sbs&id=47217)
the 2023 296 GTB Spider. [Ferrari calls the spider the 296 GTS](https://cdn.ferrari.com/cms/network/media/pdf/CS_296_GTS_final_gbr.pdf#page=1).
Its [seven electric miles](https://www.caranddriver.com/reviews/a45559580/2023-ferrari-296-gts-drive/)
agree with EPA. Use the [GTS convertible at $367,189](https://www.cars.com/research/ferrari-296_gts-2023/specs/).
Exclude [DriveClean's $338,255](https://driveclean.ca.gov/taxonomy/term/42544),
which matches the [GTB coupe](https://www.cars.com/research/ferrari-296_gtb-2023/specs/).

The 2025 SF90s share EPA base model, AWD, eight electric miles and 330
total miles. Disable the generic `SF90` fallback. Set `performance_variant`
to true for the [XX versions](https://www.ferrari.com/content/dam/ferrari-fcom/old/pdf/CS_SF90XXStradale_SF90XXSpider_gbr_update.pdf#page=2)
and false for the regular SF90 Spider and Stradale. Leave it unknown for the 296.

| EPA ID | 2025 SF90 | [Cars.com](https://www.cars.com/research/ferrari-sf90_spider-2025/specs/) | [CarGurus](https://www.cargurus.com/research/2025-Ferrari-SF90-c33302) | Selected listed price |
| ---: | --- | ---: | ---: | ---: |
| 48660 | Spider | $590,000 | $572,439 | $590,000 |
| 48661 | XX Spider | | $991,706 | $991,706 |
| 48662 | XX Stradale | | $890,000 | $890,000 |

Keep Cars.com ahead of CarGurus where both report prices. For the
[2021 Stradale coupe](https://www.cargurus.com/research/2021-Ferrari-SF90-c31168),
use $507,300 because [Cars.com lists zero](https://www.cars.com/research/ferrari-sf90_stradale-2021/specs/420866/).

For 2024, [AFDC](https://afdc.energy.gov/files/u/publication/model-year-2024-vehicles#page=10)
reports $575,445 for both bodies. Keep those observations and select
DriveClean's [Spider at $580,000](https://driveclean.ca.gov/taxonomy/term/42270)
and [Stradale at $524,815](https://driveclean.ca.gov/taxonomy/term/42239).
Cars.com agrees on the Spider and lists the Stradale one dollar lower.
DriveClean repeats the Stradale's distances on the Spider, so rely on
the matching ID, model, drive, MPG and Cars.com price for that link.
For the 2022 Spider and 296 GTB, retain both sources' prices and select
DriveClean by ID. The differences are $5,000 and $886 respectively.

### Volvo variants

The December 24, 2026 review found US prices for 59 of 63 Volvo plug-ins.
The [crosswalk](data-raw/crosswalk.csv) links EPA's 2021 XC40 AWD BEV to
CarSheet's [XC40 Recharge P8](https://insideevs.com/news/447615/electric-volvo-xc40-epa-range-208-miles/)
and six 2022–2024 Recharge twin records to C40 and XC40 Recharge trims.
Require exact electric miles and city, highway and combined MPGe.
[Volvo's $53,990 launch price](https://www.volvocars.com/us/media/press-releases/B98A6F9E9E8D591E/)
confirms the 2021 P8 price. The other six matches reproduce EPA's bounds.
For [2024](https://www.volvocars.com/us/media/press-releases/7D1C2C22A8F835AB/),
require Single Motor on the RWD models and Twin Motor on the AWD models.

The [2025 Volvo US price list](https://www.volvocars.com/us/media/press-releases/9DB757CF7B2C698C/)
supplies 21 observations in the [manufacturer extract](data-raw/manufacturer.csv).
Use base trim prices before destination. For the EX40, the renamed XC40
Recharge, separate RWD (296 miles) from Twin AWD (260 miles). For the
XC60 T8 (48679), CarSheet covers only Polestar Engineered at $75,250.
Volvo adds four trims starting at $58,050, which agrees with AFDC.

**EX90.** The [US equipment guide](https://personalizeyourvolvo.com/PDF_Brochures/MY25%20VCUSA%20Price%20List%20V4%20-%20MSRP.pdf#page=2)
and [road test](https://www.caranddriver.com/reviews/a62019773/2025-volvo-ex90-drive/)
identify standard wheels. Each interval covers seven and six seats.
The regular and Performance versions have identical EPA ratings for a
given wheel group. Keep their prices separate.

| EPA ID | 2025 EX90 trim | Standard wheels | EPA miles | Observed MSRP |
| ---: | --- | ---: | ---: | ---: |
| 48777 | Twin Motor Plus | 20 in | 300 | $79,995–$80,495 |
| 48778 | Twin Motor Ultra | 21 in | 310 | $84,345–$84,845 |
| 48780 | Twin Motor Performance Plus | 20 in | 300 | $84,995–$85,495 |
| 48779 | Twin Motor Performance Ultra | 21 in | 310 | $89,345–$89,845 |

EPA groups 20 and 22 inches on 48777 and 48780. Leave `wheel_size_in`
empty on those IDs. Their prices cover only the standard 20-inch Plus.
The guide lists 22-inch wheels at $1,100 on Plus and $800 on Ultra,
and 21-inch wheels at $800 on Plus. Exclude optional combinations from
the bounds.

**EX30.** For Twin Performance, [standard 19-inch wheels give 253 miles
and optional 20-inch wheels give 250](https://www.cars.com/articles/one-small-ev-for-the-us-one-giant-leap-in-price-2025-volvo-ex30-now-starts-at-46195-503984/).
Use Volvo's Plus and Ultra prices of $44,900 and $46,600 on 48775.
[DriveClean lists $46,195 on 48776](https://driveclean.ca.gov/taxonomy/term/42957),
matching the Plus price with delivery. [AutoWeek reports an additional
$800 for 20-inch wheels](https://www.autoweek.com/news/a45747184/2025-volvo-ex30-drive-review/).
Keep $46,195 as a listed price only. Do not calculate an optioned MSRP.

**Four unpriced 2025 IDs.** Volvo's US price list places the EC40
(48446 and 48448) in model year 2026. The manufacturer also confirms
the [US arrival of the EX30 Single Motor for 2026](https://www.volvocars.com/us/media/press-releases/A2ED18400A01D55B/).
The [early announcement](https://www.volvocars.com/us/media/press-releases/17602AB02DBA73AA/)
priced the Single Motor Core at $34,950 plus $1,295 destination.
Retain EV Compare's $34,950 on 48450 in the source fields only.
Exclude [DriveClean's $36,245 on both 48449 and 48450](https://driveclean.ca.gov/taxonomy/term/44313)
and its [2025 EC40 prices](https://driveclean.ca.gov/vehicle-specs-trims?make=Volvo&model=EC40&year=2025&fuel=34978)
of $54,895 and $64,690.
Keep the grouped 19/20-inch label on 48450 in `model`.

### Mercedes-Benz variants

The December 24, 2026 review filled six BEV and three PHEV gaps. All
77 Mercedes-Benz plug-ins now have an MSRP or interval.

**Early plug-ins.** Two [crosswalk entries](data-raw/crosswalk.csv) link
the 2016 and 2017 B250e to CarSheet's B-Class Electric Drive, trim B 250e.
CarSheet omits range, so require the same FWD configuration and all three
MPGe ratings (85/82/84). The [2017 US guide](https://media.mbusa.com/news/2017-b-class-electric-drive-quick-reference-guide)
confirms $39,900. For the [2018–2020 GLC 350e](https://media.mbusa.com/news/2019-mercedes-benz-glc-350e-4matic-plug-in-hybrid-suv)
and [2018 GLE 550e](https://media.mbusa.com/news/2018-mercedes-benz-gle550e-4matic-suv-specifications),
accept CarSheet AWD for EPA 4WD when matching the corresponding
4MATIC SUV trim, electric distance and combined gasoline MPG. Preserve
EPA's drive fields. For the 2019 S 560e (42209), use the
[US guide's $109,750](https://media.mbusa.com/news/2019-s-class-sedan-quick-reference-guide)
and retain [Cars.com's $106,400](https://www.cars.com/research/mercedes_benz-s_class-2019/specs/408530/)
as a listed price. The reason for the difference is unknown.

**EQ sedans and SUVs.** Match EQB as an SUV. For EQE and EQS use EPA's
`(SUV)` suffix to choose the SUV model and check CarSheet body style.
Keep Maybach separate. Require exact range and the named variant, allowing
Exclusive and Pinnacle equipment levels. Read Plus as `+` on numbered
models. CarSheet omits 4MATIC on EQB and 4MATIC Plus on AMG. Check drive
separately. Set `performance_variant` for recognized EQ badges according
to whether EPA names AMG.

| EQS 4MATIC sedan | Evidence and decision |
| --- | --- |
| 2023 · 46009 | Both 450 and 580 have [340 miles](https://insideevs.com/news/701124/2024-mercedes-eqs-epa-range/). Select the 450 at $107,400 and retain EPA's $104,400–$147,550 interval separately. |
| 2024 · [47462](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=47462) and [47464](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=47464) | Both have 345 miles. EPA reports 95 and 96 MPGe for the 450 and 580 respectively. CarSheet reverses those ratings. Match by badge, body, drive and range. EPA confirms the respective prices of $107,400 and $127,350. |

Use all three equipment levels in the [2023 EQS SUV price table](https://media.mbusa.com/news/mercedes-benz-usa-announces-pricing-and-packaging-structures-for-all-new-eqs-suv).
For 2024 retain InsideEVs' wheel labels and base prices for the
[EQE SUV](https://insideevs.com/news/723459/2024-mercedes-eqe-suv-epa-range/)
and [EQS SUV](https://insideevs.com/news/723446/2024-mercedes-eqs-suv-epa-range/).
The 321-mile Maybach (47852) gets the InsideEVs listing. Only the
280-mile Maybach (47465) matches CarSheet. Neither EPA label identifies
a wheel diameter. On 47851, CarSheet, EPA and InsideEVs agree on
$127,350 while DriveClean lists $125,950.

**2025 prices.** Use the 19 EQB, EQE and EQS entries on pages 11–12 of
the [US pricing guide](https://media.mbusa.com/storage/media/api/1/releases/9ce9755cd9dcbb00611364b99f0a737a-2025-mercedes-benz-model-line-quick-reference-guide-rev-41525.pdf#page=11).
On 48384, 48385, 48390 and 48392, EV Compare exceeds MSRP by exactly
the $1,150 delivery fee. Keep the original observations. The guide also
prices the AMG EQE SUV (48393) $300 below EPA and the EQB 300 and 350
(49117 and 49118) $200 below EPA and EV Compare respectively.

### Porsche variants

The December 24, 2026 review found prices for all 133 Porsche plug-ins.
Of these, 119 have an MSRP or interval and 14 have only a listed price.
The [EPA review log](data-raw/epa-listings-review.csv) records 15 Taycan
rechecks by ID, model year, badge, combined MPGe and miles. Eleven supplied
prices. No range values changed.

**CarSheet matching.** Require the badge, body, drivetrain, electric miles
and combined MPG or MPGe to agree. For Taycan and Macan, mark GTS and
Turbo versions as performance variants. Read wheel diameter only where
EPA gives one. Expand `Perf Battery` to `Performance Battery` and retain
`Plus` separately in the label. A CarSheet sedan with the same badge can
supply a starting price for a Plus configuration, but its standard battery
price and specifications cannot identify the optional pack.

- The 2021 Taycan 4 and 4S Cross Turismo share 215 miles. They cost
  $90,900 and $110,300 respectively. In 2023 and 2024 the 235-mile
  4 Cross Turismo also shared a rating with the 4S Plus sedan. Remove
  the wagon matches on 46020 and 47466.
- For Panamera, expand ST to Sport Turismo. Separate the wagon, Executive
  and ordinary sedan except where EPA groups them under `/Exec/ST`.
  Keep 4 and 4S separate even in those groups. Retain the 10 Years
  and Platinum editions with the matching sedan. On 43913 CarSheet
  reports $103,800 and EPA reports $105,000. On 46256 the Platinum
  Edition extends EPA's $109,000 starting price to $118,800.
- CarSheet classifies both Cayenne bodies as SUVs. Match Coupe by model
  name. The two 2022 `/Coupe` ratings include both bodies. Porsche's
  [Platinum Edition table](https://newsroom.porsche.com/en_US/2022/products/porsche-cayenne-platinum-edition-special-edition-27058.html)
  confirms $92,700 and $93,800 belong to the E-Hybrid (44442).
  The Turbo S (44443) spans $165,300–$167,800. For 2023, the Turbo S
  Coupe (46260) matches $173,800 alone. Keep EPA's wider interval separately.

**Taycan batteries and wheels.** Use observed US prices before delivery.
Never add an option charge to estimate MSRP.

| Model year | Evidence and decision |
| --- | --- |
| 2020 | [Porsche](https://newsroom.porsche.com/en_US/products/porsche-adds-the-taycan-4s-to-the-electric-family-19155.html) prices the 4S Plus at $110,380. CarSheet and EPA give the $103,800 standard price on 42590. |
| 2021 | [InsideEVs](https://insideevs.com/news/490438/electric-car-price-comparison-us-20210224/) lists the larger battery at $109,370 for the 4S and $85,680 for rear drive. Keep EPA's $103,800 on 43685 and $82,700 on 43803 in the source fields only. Neither establishes a Plus price. |
| 2022–2023 | Use the 93 kWh rows in the [2022](https://insideevs.com/news/545878/2022-porsche-taycans-epa-ratings/) and [2023](https://insideevs.com/news/667154/2023-porsche-taycan-price-epa-range/) InsideEVs tables as listed prices. The 2023 table shows higher prices than CarSheet for the standard versions. Keep the article's model year. |
| 2024 | On 47466 and 47470 keep only the CarSheet 4S and base sedan starting prices. The Plus option is unpriced. |
| 2025 | Use the [Cars.com 4 AWD sedan](https://www.cars.com/research/porsche-taycan-2025/trims/) on 49120 and CarSheet 4S on 48732 as starting prices only. [Porsche](https://newsroom.porsche.com/en_US/2024/products/porsche-expands-second-Taycan-generation-37836.html) confirms the larger pack is optional on the 4. |

For the 19-inch 4S Plus (48413), [InsideEVs](https://insideevs.com/news/713724/2025-porsche-taycan-pricing-specs-overview/)
lists $124,070. DriveClean lists $120,495, the standard 4S price with
delivery. Retain both observations under the usual listed-price priority.
The two 21-inch Aero-Design configurations (48735 and 48740) also keep
only DriveClean prices. Neither wheel package inherits a trim MSRP.

**2025 manufacturer prices.** Use Porsche's [Taycan sedan and Cross Turismo](https://newsroom.porsche.com/en_US/2024/products/02062024_The_new_2025-_Porsche_Taycan_models.html),
[GTS](https://newsroom.porsche.com/en_US/2024/products/porsche-expands-second-Taycan-generation-37836.html),
[Turbo GT](https://newsroom.porsche.com/en_US/2024/products/Taycan-Turbo-GT-Attack-Mode-fastest-electric-series-production-car-Weathertech-Raceway-Laguna-Seca-35474.html)
and [Macan](https://newsroom.porsche.com/dam/jcr%3A1b43b0cb-da61-47bb-9578-728c6ebb058e/MY_2025_Macan_Electric_Specs.pdf#page=1)
tables. The Turbo GT costs $230,000 with or without Weissach. The Macan
4S and Turbo both have 288 miles but cost $84,900 and $105,300.
For the 2025 Cayenne hybrids (49023–49026 and 49028),
[Motor Authority](https://www.motorauthority.com/news/1143195_2025-porsche-cayenne-price)
confirms EPA's prices. DriveClean is $1,700 or $1,800 higher for an unknown reason.
EV Compare exceeds Porsche by $1,995 on 48415, 48729 and 48739 and by
$5,200 on 48727. Keep those original prices for comparison.

### Rolls-Royce variants

The December 24, 2026 review covered eight Spectres. Keep the EPA wheel
diameter and flag Black Badge as the performance version. Both versions
have [two motors and AWD](https://www.caranddriver.com/news/a63830456/2025-rolls-royce-spectre-black-badge-revealed/).
A generic CarSheet Spectre would lose the badge and wheel size even if
range matched. The current scrape has no Spectres.

| Model year and badge | EPA ID, 22 in | EPA ID, 23 in | Cars.com starting price |
| --- | ---: | ---: | ---: |
| 2024 Coupe | 47480 | 47481 | [$420,000](https://www.cars.com/research/rolls_royce-spectre-2024/specs/) |
| 2024 Black Badge Coupe | 47478 | 47479 | Unknown |
| 2025 Coupe | 48442 | 48443 | [$395,000](https://www.cars.com/research/rolls_royce-spectre-2025/specs/) |
| 2025 Black Badge Coupe | 48440 | 48441 | [$465,000](https://www.cars.com/research/rolls_royce-spectre-2025/specs/471763/) |

Use the model-year trim prices for both wheel sizes as listed prices only.
[2024](https://www.rolls-roycemotorcarsoc.com/wp-content/uploads/2025/11/R1641-MSRP.pdf#page=1)
and [2025](https://www.rolls-roycemotorcarsoc.com/wp-content/uploads/2025/04/SCATK2C08SU230225-MSRP.pdf#page=1)
US window stickers show $420,000 before options and $10,675 for specific
23-inch wheel designs. The 2025 sticker and the [Black Badge launch price
of $490,000](https://insideevs.com/news/751063/rolls-royce-spectre-black-badge/)
each exceed the corresponding Cars.com price by $25,000. Use Cars.com for
its consistent model-year comparison. The reason for the difference is unknown.

DriveClean gives both the [22-inch](https://driveclean.ca.gov/taxonomy/term/42597)
and [23-inch](https://driveclean.ca.gov/taxonomy/term/44290) coupe prices
to the [22-inch](https://driveclean.ca.gov/taxonomy/term/42595) and
[23-inch](https://driveclean.ca.gov/taxonomy/term/42596) Black Badge.
Exclude those common figures of $422,750 for 2024 and $423,000 for 2025.
The 2024 figure matches the [standard car with destination](https://insideevs.com/news/701477/2024-rolls-royce-spectre-epa-range/).
[Rolls-Royce confirms private deliveries before the 2025 reveal](https://www.press.rolls-roycemotorcars.com/rolls-royce-motor-cars-pressclub/article/detail/T0455916EN/rolls-royce-celebrates-tenth-anniversary-of-black-badge%3A-the-transformative-alter-ego).
No separate US price was verified for the 2024 Black Badge.

### BYD variants

The December 24, 2026 review found seven front-wheel-drive e6s, one per
model year. [DriveClean](https://driveclean.ca.gov/taxonomy/term/43985)
confirms all seven IDs and ranges. Neither DriveClean nor the
[EPA listings](data-raw/epa-listings-review.csv) supplied prices.
CarSheet has no BYD trims. The EPA labels identify no wheel options.

| Model year | EPA ID | EPA miles | Decision |
| --- | --- | ---: | --- |
| 2012 | 33383 | 122 | Use the [NYC Taxi and Limousine Commission report, figure 3.1](https://www.nyc.gov/assets/tlc/downloads/pdf/electric_taxi_task_force_report_20131231.pdf#page=27). Its 2012 BYD E6 matches the 75 kW motor and range. Keep $52,500 as a listed fleet MSRP before incentives, excluding destination and handling. |
| 2013, 2014 | 34860, 34859 | 127 | The [2013 announcement](https://www.greencarreports.com/news/1084033_byd-e6-chinese-electric-car-wont-be-sold-to-consumers-in-u-s) describes US fleet sales. The [2014 comparison chart](https://wiki.unece.org/download/attachments/60358932/EVS16-E7OI-0600%20%5BUS%5DNTSB%20electric%20vehicle%20fire%20investigations.pdf?api=v2#page=18) gives a rounded $52,000 price without identifying an MSRP. Leave both prices open. |
| 2016, 2017, 2018, 2020 | 37800, 38591, 39880, 42088 | 187 | [BYD confirmed a larger pack for 2016](https://www.greencarreports.com/news/1107841_2016-byd-e6-electric-taxi-gets-range-increase-to-187-miles-from-127). [Forbes](https://www.forbes.com/sites/michaeldunne/2016/12/21/with-dicaprio-aboard-byd-sets-sights-on-americas-car-market/) gives only an approximate price above $48,000. The [2018 fleet guide](https://www.tuolumnecountytransportationcouncil.org/_files/ugd/fe950e_ce970eed745b468e85fec9c4617af149.pdf#page=56) lists MSRP as unavailable. Leave all four prices open. |

[DOE's 2018 guide](https://afdc.energy.gov/files/u/publication/model_year_2018_afv.pdf#page=3)
calls the e6 a wagon. EPA classifies it as a small SUV. The motor, range
and all three efficiency ratings agree, so keep the 270 Ah battery label
for 39880. Equal range alone cannot establish the pack for other years.
The [NYC report, section 3.4d](https://www.nyc.gov/assets/tlc/downloads/pdf/electric_taxi_task_force_report_20131231.pdf#page=34)
describes fleet sales and charging during shifts. Keep EPA single-charge
range for every year.

### Lucid variants

The December 24, 2026 review found prices for all 39 Lucids. It filled
seven gaps with listed prices and withdrew MSRP bounds from four IDs that
had another trim's or wheel's price. Those four now have a listed price only.
No ranges changed.

For the Air, translate EPA's `Dream P`, `Dream R`, `GT P` and `G Touring`
to the full trim name. Require the same trim, exact range and all three
MPGe ratings before using a CarSheet MSRP. Otherwise keep the trim's
starting price in `carsheet_variant_msrp_usd` only. Set `performance_variant`
to true for the Dream Edition Performance, Grand Touring Performance and
Sapphire. The Gravity's staggered wheels have no single diameter.

| EPA ID | Evidence and decision |
| --- | --- |
| 44491, 44494 | [InsideEVs](https://insideevs.com/news/533606/lucid-air-epa-range-efficiency/) lists $169,000 for either 2022 Dream Edition on 19 or 21 inches. Keep it as a listed price for all four IDs. |
| 44495 | EPA lists $95,000 for the 2022 Grand Touring on 19 inches. That is CarSheet's price for the 2022 Touring. InsideEVs lists the Grand Touring at $139,000. Keep EPA's price in the source fields only. |
| 46308 | The 2023 Pure on 20 inches shares its ratings with the Touring and previously received the Touring's $95,000. Use the [InsideEVs price of $94,900](https://insideevs.com/news/667325/2023-lucid-air-epa-range-efficiency-price/) as a listed price. |
| 46305, 46311 | On the 2023 Grand Touring and Touring, 20 and 21 inches share ratings but InsideEVs lists 21 inches for $2,000 more. Keep CarSheet's bounds on 20 inches and list $140,000 and $109,400 for 21. |
| 47837, 47841, 48372, 49110, 49112 | DriveClean supplies the exact EPA ID and wheels. InsideEVs agrees on the three Airs for [2024](https://insideevs.com/news/720922/2024-lucid-air-epa-range-energy-consumption/) and [2025](https://insideevs.com/news/729195/2025-lucid-air-range-pricing-overview/). |

The 2023 prices changed during the year. The May 2023 InsideEVs table and
DriveClean list $107,400 for the Touring and $138,000 for the Grand Touring.
CarSheet's $95,000 and $125,000 are lower. [InsideEVs reported the August
cut](https://insideevs.com/news/680476/lucid-air-lineup-sees-big-price-cuts-pure-awd-now-starts-83900-usd/)
of the Pure from $92,900 to CarSheet's $82,400. Keep both observations.

Exclude DriveClean's 2023 figures for [46306](https://driveclean.ca.gov/taxonomy/term/42436),
[46307](https://driveclean.ca.gov/taxonomy/term/42437) and
[46308](https://driveclean.ca.gov/taxonomy/term/42438). They repeat the
Grand Touring price on the Performance and the rear-drive Pure price on
the AWD Pure. Also exclude its [46305](https://driveclean.ca.gov/taxonomy/term/42435)
and [46311](https://driveclean.ca.gov/taxonomy/term/42441) prices, which
omit the 21-inch wheels.

For 2025, EV Compare's $112,400 on 48371 is $1,500 above both DriveClean
and InsideEVs, matching Lucid's destination fee. Its $70,900 on 48374 is
$1,000 above both for an unknown reason. EV Compare still supplies the
selected MSRP under the usual source order.

### Conflicting prices

The [2025 Niro PHEV](https://www.kiamedia.com/us/en/models/niro-phev/2025/pricing)
starts at $34,490 at Kia and DriveClean. AFDC lists $34,390. Keep all
source values and select Kia's $34,490–$40,790 bounds. Exclude conflicting
DriveClean observations for Audi ID 48682, the apparent gasoline price for
Mazda ID 49030 and the unconfirmed Range Rover price for ID 48668.
A single listing cannot establish a trim interval.

### PHEV listing review on December 22, 2026

The [review log](data-raw/epa-listings-review.csv) records the original 84
pilot IDs, then 225 other PHEVs without a saved listing and a recheck of
ID 48668. We used indexed EPA pages because direct downloads were unavailable.
We required the ID in the URL and a unique matching year, make and model
section. We checked gasoline MPG, total miles and blended miles when published.
The [parser](data-raw/code/listings.R) reproduced the saved prices and distances for
nine comparison records. Live HTML still needs a direct check.

The pilot supplied 53 prices and 80 electric-only bounds. Across both batches,
89 PHEVs gained MSRP bounds, including 24 with an existing listed price.
Electric-only coverage rose from 140 to 387. No previously populated output
value changed. The 156 original listing rows remain in the extract.

- Retain explicit zero miles for the [2014](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=35600)
  and [2015](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=35652)
  McLaren P1. A missing field stays blank.
- Withhold electric-only miles for 16 IDs where the reported upper bound
  exceeds charge-depleting distance. Keep independently supported prices.
  The [2021 Bentley Bentayga](https://www.fueleconomy.gov/feg/noframes/43724.shtml)
  had no verifiable mobile listing in the index.
- For Bentley IDs 48998–49003, the listings show 46 MPGe and the archive
  shows 52. The vehicle identities, gasoline MPG, total and blended distances
  agree. Keep the listing prices and electric-only miles alongside the
  original EPA efficiency ratings.

### BEV listing review on December 22, 2026

We checked 553 BEVs from model year 2010 onward without MSRP bounds.
Of these, 315 lacked any price and 238 had a listed starting price.
Another 23 BEVs predate the [EPA site's MSRP coverage](https://www.fueleconomy.gov/feg/powerSearch.jsp).

We matched 518 indexed mobile listings and manually checked 34 indexed
desktop listings using the EPA ID, year, make, model, combined MPGe and
all-electric miles. The [review log](data-raw/epa-listings-review.csv)
records each URL. The mobile pages supplied 122 prices and the desktop
pages supplied five. Another 425 listings showed no MSRP. We could not
verify a price listing for Rivian ID 47477. All BEV distances still come
from the archived EPA file.

The 127 additions include 87 single prices and 40 intervals. They filled
84 price gaps and supplemented 43 listed prices. Treat the bounds as
published for the model. For example, the 2016 Nissan Leaf with a
[24 kWh pack](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=37066)
and the [30 kWh version](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=37067)
both show $29,010–$36,790 despite different ranges of 84 and 107 miles.
The listings alone cannot assign either price to a battery pack.

### Individual price sources

The December 24, 2026 search checked gaps one vehicle at a time. We save a
price only after reading it on the source page.

| Model year | EPA ID | Decision |
| --- | --- | --- |
| 2024 Hyundai Kona Electric | 47831, 47449 | [Hyundai's release](https://www.theautochannel.com/news/2023/12/12/1320996-hyundai-2024-kona-electric-pricing.html) gives the SE a 99 kW motor and the SEL and Limited 150 kW. EPA lists the same motors for Standard Range and Long Range. Use $32,675 for the SE and $36,675–$41,045 for the others. |
| 2022 Audi e-tron S | 44778, 44779 | [Audi's prices](https://electrek.co/2021/08/17/audi-e-tron-s-three-motor-electric-suv-us-starting-84800/) start at $84,800, or $87,400 for the Sportback. They do not tie trims to wheels, so keep both as starting prices. CarSheet lists the 20-inch Sportback's trims at $87,400–$92,400. |
| 2019 Range Rover PHEV | 42373, 42374 | [Kelley Blue Book](https://www.kbb.com/car-news/2019-range-rover-and-range-rover-sport-introduced/) and [Electric Cars Report](https://electriccarsreport.com/2018/08/range-rover-phev-now-on-sale-in-us-pricing-starts-at-78300/) agree on $95,150, and $78,300 for the Sport. |
| 2020 Karma Revero GT | 42291 | [Motor Authority](https://www.motorauthority.com/news/1124728_2020-karma-revero-gt-priced-from-135-000) reports $135,000 without mentioning destination. |
| 2023 Range Rover and Sport plug-ins | 47224, 47225 | CarSheet's only P440 trims that year are the SE at $104,900 and the Sport Autobiography at $104,200. All three gasoline ratings match EPA, but its 21 electric miles repeat the combined MPG, so the usual link rules reject them. Exclude DriveClean's $107,400 and $90,700, which are CarSheet's prices for the 2024 P400 SE and Sport P400 Dynamic SE. |
| 2024 Dodge Charger Daytona | 48782–48786 | [Carscoops](https://www.carscoops.com/2024/08/2024-dodge-charger-daytona-pricing-starts-at-59595/) and [Cars.com](https://www.cars.com/articles/all-electric-2024-dodge-charger-daytona-coupe-priced-from-61590-487501) agree on launch prices of $59,595 for the R/T and $73,190 for the Scat Pack before destination. The Track Pack is standard on the Scat Pack. The R/T's 20-inch wheels and the Scat Pack's three-season tires cost extra, so keep all five as starting prices. Cars.com's [trim page](https://www.cars.com/research/dodge-charger_daytona-2024/specs) now shows $57,995 and $64,995. |
| 2021, 2022 MINI Cooper SE | 42634, 43953 | Cars.com lists one trim at $29,900 in [2021](https://www.cars.com/research/mini-se_hardtop-2021/specs) and [2022](https://www.cars.com/research/mini-se_hardtop-2022/specs). It does not mention destination. |
| 2022 MINI Countryman SE ALL4 | 43965 | [Cars.com](https://www.cars.com/research/mini-se_countryman-2022/specs) lists one trim at $41,500 without mentioning destination. |
| 2018 Kia Soul EV | 39322 | [Cars.com](https://www.cars.com/research/kia-soul_ev-2018/specs) lists the EV-e at $32,250, EV at $33,950 and EV+ at $35,950. Use the EV-e as the starting price. |
| 2018, 2019 Karma Revero | 39409, 41978 | The same article implies about $130,000 but states no price or model year. Leave both open. |
| 2020 Lincoln Aviator PHEV | 42377 | CarSheet lists the two plug-in trims at $68,800 and $87,800. [Kelley Blue Book](https://www.kbb.com/car-news/2020-lincoln-aviator/2100006162) gives $69,895 without mentioning destination. |
| 2012 CODA | 32277 | [Green Car Reports](https://www.greencarreports.com/news/1079102_2012-coda-sedan-first-drive) lists $37,250 before an $895 delivery fee. |
| 2013 Tesla Model S 40 kWh | 33612 | [Green Car Reports](https://www.greencarreports.com/news/1080684_new-tesla-model-s-pricing-announced-for-jan-1-battery-pack-costs-too) lists $59,900 from January 2013. |
| 2002 Toyota RAV4 EV | 18290 | [Motor1](https://www.motor1.com/features/738827/trendsetting-yet-forgotten-japanese-evs/) gives a $42,000 MSRP. Public sales ended in 2002, so leave the 2003 (19296) open. |
| 2014, 2015 McLaren P1 | 35600, 35652 | [Motor Authority](https://www.motorauthority.com/news/1088425_mclaren-p1-is-sold-out-report) gives one US price of $1.15 million for the whole run. |
| 2016 smart fortwo electric coupe | 36861 | CarSheet lists $25,000 with matching MPGe. It has no 2016 convertible, so leave 36860 open. |
| 2021, 2024 Jaguar I-Pace | 43889, 46964 | [InsideEVs](https://insideevs.com/news/512499/2022-jaguar-ipace-better-equipped/) lists the 2021 at $69,850. The $72,000 R-Dynamic HSE is CarSheet's only 2024 trim, so use it as a starting price for the 22-inch wheels. |
| 2023 Lordstown Endurance | 46519 | [Motor Authority](https://www.motorauthority.com/news/1138025_lordstown-ships-first-batch-of-endurance-electric-trucks) lists $65,000. |
| 2023 Polestar 2 BST | 45752 | [InsideEVs](https://insideevs.com/news/667136/2023-polestar2-epa-range-price/) lists the BST 270 at $75,500. The later BST 230 cost $80,900. |
| 2024 Cadillac Lyriq AWD | 47812 | [InsideEVs](https://insideevs.com/news/653575/2024-cadillac-lyriq-range-pricing/) lists the Tech at $60,695. CarSheet has only rear-drive trims. |
| 2024 Maserati GranTurismo Folgore | 47843 | [InsideEVs](https://insideevs.com/news/724923/maserati-granturismo-folgore-epa-range/) lists $192,000. For 2025 (48716), [Motor1](https://www.motor1.com/reviews/751619/maserati-granturismo-folgore-first-drive-review/) reports $194,000 without mentioning delivery. Leave it open. |
| 2025 Cadillac Celestiq | 49067 | [Motor1](https://www.motor1.com/news/777643/2026-cadillac-celestiq-price-increase/) gives about $340,000. Every car is custom ordered. |
| 2025 Fiat 500e, all-season tires | 48704 | [Green Car Reports](https://www.greencarreports.com/news/1145927_2025-fiat-500e-price) lists $30,500. [Kelley Blue Book](https://www.kbb.com/fiat/500e/2025/) says these tires are standard. |
| 2025 Hyundai Kona Electric, 19-inch wheels | 48358 | Only the [N Line](https://insideevs.com/news/728705/2025-hyundai-kona-electric-n-line-trim/) has them. Use CarSheet's $38,275. InsideEVs lists $38,875. |

**Still without a price.** Green Car Reports says there was no
[2015 ELR](https://www.greencarreports.com/news/1097823_2016-cadillac-elr-more-performance-more-range-lower-price)
(35317). InsideEVs reports that no
[2013 i-MiEV](https://insideevs.com/news/317592/the-2013-mitsubishi-i-miev-that-you-cant-buy-in-the-us/) (33358)
reached the US. Honda [never sold the EV Plus](https://www.motor1.com/features/738827/trendsetting-yet-forgotten-japanese-evs/)
(30970, 30975). Sources conflict on the Kandi K27 (43640), at
[$20,499, or $17,499 for the first 1,000](https://www.carscoops.com/2020/08/kandi-makes-its-u-s-bound-k23-and-k27-even-cheaper-start-at-9999/).
For the Rimac Nevera (48469) only an
[approximate $2.4 million](https://www.motorauthority.com/news/1136444_rimac-nevera-passes-final-us-sales-hurdle-epa-rated-at-287-miles-of-range)
from 2022 is available. The [$57,400 Transit Connect Electric](https://www.greencarreports.com/news/1084879_build-your-own-ford-transit-connect-electric-gliders-on-ebay)
is not tied to the 2012 model (31893).

### Largest price conflicts

A second search that day covered the 11 conflicts above 5%. Six are resolved.
For the last two rows the selected MSRP has outside support, but DriveClean's
price has no explanation, so the flag stays.

| Vehicle | EPA ID | Finding |
| --- | --- | --- |
| 2021 Range Rover Sport PHEV | 43322 | Resolved. CarSheet's Range Rover trims were linked by mistake. [Land Rover's prices](https://www.motor1.com/news/434055/range-rover-sport-updated/) of $83,000 and $90,000 match the EPA listing and CarSheet's Sport trims. |
| 2023 Porsche Taycan | 46025 | Resolved. DriveClean's $97,700 is the price of the Taycan 4 Cross Turismo, so exclude it. InsideEVs reports [$90,900 in May 2023](https://insideevs.com/news/667154/2023-porsche-taycan-price-epa-range/), which still differs from EPA's $86,700. |
| 2025 Chevrolet Blazer EV AWD | 48342 | Resolved. DriveClean's $44,600 belongs to the FWD LT. The AWD LT is [$48,995 with the $1,395 delivery fee](https://insideevs.com/news/722868/2025-chevrolet-blazer-ev-price/), or $47,600, as EPA says. EPA's upper price of $60,600 is the SS, which has its own ID (49068). |
| 2025 Chevrolet Blazer EV FWD | 49069 | Resolved. The LT is [$45,995 with delivery](https://www.greencarreports.com/news/1143466_2025-chevy-blazer-ev-gets-lower-base-price-omits-some-features), or $44,600, as DriveClean says. EPA lists only $49,900, so the starting price is in `listed_msrp_usd`. |
| 2021 Tesla Model X Long Range Plus | 43403 | Resolved. [Kelley Blue Book](https://www.kbb.com/tesla/model-x/2021/long-range-plus/) lists $81,190, which is CarSheet's $79,990 plus a $1,200 delivery fee. EPA's $99,990 is the Performance price. |
| 2024 Kia Sorento PHEV | 47496 | Resolved. [Green Car Reports](https://www.greencarreports.com/news/1143832_kia-sorento-phev-price) says the SX Prestige was the only trim, at $51,655, probably with delivery. That fits CarSheet and EPA's $49,990. AFDC's $45,190 is the 2022 price. |
| 2023 Rivian R1T Dual Large | 47000, 47001 | Open. A [second InsideEVs table](https://insideevs.com/news/668956/2023-rivian-r1t-prices-range/) repeats $79,000 and $84,000. Nothing found supports DriveClean's $83,500 and $92,000. |
| 2025 Porsche Macan 4 | 48727 | Open. Porsche's $78,800 stands. Nothing found supports EV Compare's $84,000. |
| 2024 Tesla Model X | 47915 | InsideEVs reports $79,990 in [September 2023](https://insideevs.com/news/684663/tesla-model-s-model-x-price-cuts-standard-range-removal/) and [July 2024](https://insideevs.com/news/727287/tesla-models-modelx-2000usd-price-hike/). DriveClean lists $63,990. |
| 2022 BMW i4 eDrive40 | 45133 | [BMWBlog](https://www.bmwblog.com/2021/12/23/bmw-i4-epa-miles/) reports $55,400 before destination. DriveClean lists $64,820. |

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
column before replacing [data-raw/output/vehicles.parquet](data-raw/output/vehicles.parquet).
It adds IDs for new trims to the [registry](data-raw/ovs-registry.csv) and writes
[data-raw/output/trims.parquet](data-raw/output/trims.parquet). It then writes the [quality report](data-raw/quality-report.md), which lists
coverage by powertrain, model year and make, ambiguous links, unexplained
conflicts, plug-ins without a price and changes since the previous release.

The report compares with the published file at the commit in
[previous-release.txt](data-raw/previous-release.txt), read from the local
git history. Rebuilding never moves that baseline, so identical inputs give
an identical report. After publishing a release, replace the hash with the
commit that was published. Delete the file to report a first release or to
build outside a git clone. EPA additions, removals and revisions are listed
apart from changes on EPA records that stayed the same.

The tests cover duplicate IDs, trim conflicts, body styles, cross-year matches,
source precedence, fuel-specific range and preservation of the EPA records.

### Refresh the data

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
`data-raw/columns.csv` to the two CarSheet paths listed above.

Update DriveClean, AFDC, InsideEVs, Cars.com, CarGurus and manufacturer prices manually using the references above.
Use the [saved-page reader](#add-driveclean-prices) for DriveClean.
Keep one row per EPA ID in each file except for manufacturer prices, which
use one per ID and trim. The build rejects duplicate or stale keys. Review
any revised EPA values and resolve mismatches in the extracts before rebuilding.
The two refresh commands leave these extracts and the individual listings untouched.

In [manual-values.csv](data-raw/manual-values.csv), keep one observation per
EPA ID and field. Leave `ovs_id` and `trim` blank. Prices that identify a trim go in
[manufacturer.csv](data-raw/manufacturer.csv) when a manufacturer publishes them.
The build accepts only `listed_msrp_usd` in USD and `battery_pack` in Ah.
It fills gaps, retains matching automated values and stops on disagreements.

In [price-review.csv](data-raw/price-review.csv), keep one explanation per
EPA ID. Use `destination`, `price_date`, `options` or `trim` and link the
evidence. If a source price changes, recheck the entry and update the
observed prices. Delete it if the prices now agree. Leave unexplained
differences out so they stay flagged.

For each update, review the [quality report](data-raw/quality-report.md), record source
dates and counts here, and keep the inputs and output together. When changing
a match rule, add a test for the affected case and document the reason here.

### Collect individual EPA listings

The [web service field list](https://fueleconomy.gov/feg/ws/) describes
charge-depleting distance. We found MSRP and separate electric-only miles
on the [mobile vehicle pages](https://www.fueleconomy.gov/m/m.do?action=vehicles&id=32484).
The [collector](data-raw/code/collect-listings.R) reads the current EPA CSV directly.
Run one scope at a time. The optional number limits new requests to 100 by
default, at most one per second.

```sh
Rscript data-raw/code/collect-listings.R pilot 5
Rscript data-raw/code/collect-listings.R bev-review 100
Rscript data-raw/code/collect-listings.R plugins 100
Rscript data-raw/code/collect-listings.R all 100
```

`pilot` selects the original 84 IDs from the [review log](data-raw/epa-listings-review.csv).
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

- `saved` adds evidence to [epa-listings.csv](data-raw/epa-listings.csv).
  `no_fields` means a matching page had no usable price or electric-only
  range. A note identifies any range withheld because it exceeds blended miles.
- `review` keeps the earlier row when evidence changes or disappears.
  Compare the linked page with the extract and document any correction.
- `failed` leaves earlier evidence intact. Three consecutive failures stop
  the batch. Unresolved requests are retried on the next run.

Check the extract before running the offline build and tests. The collector
does not modify the public Parquet file.

### Add DriveClean prices

DriveClean's Specs & Trims pages list every version of a model for one year.
The site refuses scripts, and its [robots.txt](https://driveclean.ca.gov/robots.txt)
turns away AI crawlers, so save the pages from a browser. Choose "Webpage, HTML
Only" and put the files in `data-raw/driveclean/`. File names do not matter.
Git ignores the folder.

```sh
Rscript data-raw/code/read-driveclean.R
```

The [reader](data-raw/code/read-driveclean.R) accepts a price only if the year, make, name,
range and all three MPGe ratings match one EPA ID. It adds `new` prices to
[driveclean.csv](data-raw/driveclean.csv), leaves existing rows alone and prints
the others for review.

- `changed` has a different price in the extract.
- `ratings_differ`, `ambiguous` and `not_in_epa` do not match one EPA ID.
- `check` matches by name but shows ratings in another format.
- `no_price` has no MSRP. `excluded` was rejected in a review above. The IDs are
  in [driveclean.R](data-raw/code/driveclean.R).

Plug-in hybrids show gasoline MPG and charge-depleting miles, so compare those
instead. The December 24, 2026 review covered 31 pages and accepted 101 new prices.

- **Ranges that differ.** Accept the 2024 Hummer EV Pickup (46951) and SUV with MT
  tires (46954), 2025 bZ4X Limited AWD (49129), 2024 S60 (47503), 2025 Urus
  (49004) and single-motor 2025 Polestar 3s (48724–48726). Name and ratings match, and no sibling with those ratings has another
  price. DriveClean swaps the Hummer ranges between the standard and 2M20 versions
  and repeats the dual-motor ranges on the single-motor Polestars.
- **Delivery.** The 2025 Ariya FWD 63 kWh (48721) is $1,390 above EV Compare while
  its siblings are not. The 2024 Fiat 500e All Season (47817) is $1,595 above
  the 500e. Both may include delivery. Leave the Ariya flagged as a conflict.
- **Polestar 3.** EV Compare gives the dual-motor 48409 $67,500, which is the
  [single motor's starting price](https://www.carscoops.com/2024/12/entry-level-polestar-3-combines-rwd-with-67500-price-tag/).
  The build drops that price and uses DriveClean's $76,000. The Performance Pack
  (48411) differs by [Polestar's $1,400 delivery fee](https://insideevs.com/news/712141/polestar3-new-pricing-more-range/).
- **Robotaxi.** Exclude the $42,600 on the Ioniq 5 Robo taxi (49092). It was never a
  retail trim.
- **No price.** The page is blank for the 2025 Celestiq (49067), VF 7 Plus (49085)
  and three SF90s (48660–48662).

## License and data reuse

The [MIT License](LICENSE.md) applies only to the source code.
It excludes the source datasets in [data-raw/](data-raw/) and the combined
[vehicles.parquet](data-raw/output/vehicles.parquet) and [trims.parquet](data-raw/output/trims.parquet) files.
No blanket data license is asserted here.

This table records the terms as checked on December 24, 2026. It is not legal advice.
The last column counts priced plug-ins that have no other price source.

| Source | What its terms say | Reading | Only price |
| --- | --- | --- | ---: |
| EPA vehicle table | The [EPA license](https://edg.epa.gov/EPA_Data_License.htm) puts EPA data in the public domain. | Allowed | – |
| AFDC | The [DOE policy](https://www.energy.gov/about-us/web-policies) lets public domain information be copied and asks for credit. AFDC's own page is silent. | Allowed | 1 |
| EV Compare | [CC0 1.0](https://evcompare.org/terms/), for any purpose. | Allowed | 34 |
| CarSheet | No terms, license or data source on its [home page](https://carsheet.io/). It supplies 26,412 of the 26,569 trims. | Unclear | 376 |
| EPA listing prices | Shown on a government site but [credited to Edmunds](https://www.fueleconomy.gov/feg/Find.do?action=sbs&id=35994), whose [copyright page](https://www.edmunds.com/about/copyright.html) grants permission case by case. | Unclear | 138 |
| Carmakers | [Porsche](https://newsroom.porsche.com/en/images-videos/porsche-newsroom-terms-and-conditions.html) offers its newsroom to journalists and bars commercial use. The others are unread. | Unclear | 21 |
| Carscoops, Green Car Reports, Motor Authority, Electrek | Terms not read. They sit on other sites or were not found. | Unclear | 13 |
| New York City taxi rules | Terms not read. | Unclear | 1 |
| DriveClean | The [CARB page](https://ww2.arb.ca.gov/privacy-conditions-use) says "we ask you not to lift information from this site for placement on another website." | Asks not to | 153 |
| InsideEVs, Motor1 | [Both](https://insideevs.com/info/terms-of-use/) [say](https://www.motor1.com/info/terms-of-use) no one may "copy or republish, in any form, any information found on this Site." | Restricted | 16 |
| Cars.com | An undated copy of its [terms](https://live.cars.com/legal/terms/) allows one personal copy and bars republishing. | Restricted | 24 |
| CarGurus | Its [terms](https://www.cargurus.com/about/terms-of-use) bar systematic extraction by automated tools. | Restricted | 3 |
| Kelley Blue Book | Its [terms](https://www.kbb.com/company/terms-of-service) allow personal use only and bar automated extraction. | Restricted | 2 |

The four restricted rows, plus one Ferrari listed on two of these sites, are the
only price for 46 plug-ins. A search on December 24, 2026 confirmed 23 of those
prices elsewhere, all at the same amount. They are in
[price-alternatives.csv](data-raw/price-alternatives.csv), which the build does
not use. All current data is kept, including the 23 prices without a second source.

US copyright [does not cover facts](https://supreme.justia.com/cases/federal/us/499/340/)
such as a single price, though it can cover how a collection selects and
arranges them. Website terms are a separate, contractual question.
