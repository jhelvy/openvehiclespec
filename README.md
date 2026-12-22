# Open Vehicle Spec

[Download vehicles.parquet](https://raw.githubusercontent.com/jhelvy/openvehiclespec/main/data/vehicles.parquet) · [Source files](data-raw/) · [Build scripts](code/)

Open Vehicle Spec adds prices, driving range and other specifications to the US
[FuelEconomy.gov vehicle table](https://www.fueleconomy.gov/feg/download.shtml).
Each row represents **one EPA vehicle ID**. A model can have several IDs for
different engines, transmissions, wheel sizes or other configurations. Multiple
retail trims can share an ID.

**First snapshot** — 48,671 EPA records, 109 columns, model years 1984–2026.
The EPA file is an archived copy dated August 13, 2025. It contains just 10
records for 2026. Use the [refresh instructions](#refresh-the-data) before
drawing conclusions about recent models.

## Using the file

Read the downloaded file with R and Arrow. From the repository root, run

```r
vehicles <- arrow::read_parquet("data/vehicles.parquet")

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

### Coverage in the first snapshot

| Field or match | EPA records |
| --- | ---: |
| CarSheet candidates under the model rule | 14,695 |
| CarSheet candidates under the base model and rating rule | 7,163 |
| EV Compare candidates linked by EPA ID | 64 |
| At least one price or price interval | 21,920 |
| One price | 7,950 |
| Different low and high prices | 13,970 |
| EPA battery electric range | 1,107 |
| EPA plug-in hybrid charge-depleting range | 404 |

The two CarSheet rules are mutually exclusive. EV Compare can overlap either.
Coverage measures how often a rule found candidates. It does not measure
match accuracy. Counts give each configuration equal weight, regardless of sales.

## Sources and scope

| Input | Snapshot | Contribution |
| --- | --- | --- |
| [EPA and DOE Find a Car](https://www.fueleconomy.gov/feg/ws/) · [CSV](data-raw/vehicles.csv) | Archived August 2025 | All 84 source fields, including vehicle ID, model year, fuel, drive, efficiency, range and emissions. Determines the set and order of rows. |
| [CarSheet](https://carsheet.io/) · [Parquet](data-raw/carsheet.parquet) · [column dictionary](data-raw/carsheet-columns.csv) | December 22, 2026 scrape, 65,310 rows from 1990 through a partial 2025 | Historical trims, MSRP, horsepower, curb weight and range. The input is the parsed output of the separate CarSheet scraper. |
| [EV Compare](https://evcompare.org/data/evs.json) · [selected fields](data-raw/evcompare.json) | September 2, 2026, 154 BEV trims for 2024–2027 | Recent BEV prices, usable battery capacity and DC charging power. The extract retains the identifiers, URLs and values used by the build. |

An EV Compare trim for a year missing from EPA stays in the input file until its
EPA record arrives. CarSheet has only 565 rows for 2025. Recent gasoline,
hybrid and plug-in hybrid prices are particularly sparse.

[Source research](alternative-data-sources.md) lists other possibilities.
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
| `msrp_source` | Selected price source, `evcompare` or `carsheet`. Missing when neither supplies a price. |
| `epa_electric_mi`, `electric_range_mi`, `electric_range_source` | EPA-derived miles, selected miles and origin (`epa.range`, `epa.rangeA` or `carsheet`). See the PHEV qualification below. |
| `carsheet_match` | `model`, `base_rating` or missing. Filter to `model` to omit the broader matches. |
| `carsheet_n`, `evcompare_n` | Number of candidate source rows. Zero means no accepted match. |
| `carsheet_ids`, `evcompare_ids` | Sorted source IDs separated by a vertical bar. Look them up in `carsheet_id` or EV Compare's `id`. |
| `carsheet_trim`, `evcompare_trim` | Source trim label when candidates agree. |
| `carsheet_msrp_min_usd`, `carsheet_msrp_max_usd`, `evcompare_msrp_min_usd`, `evcompare_msrp_max_usd` | Each source's own bounds before price selection. |
| `carsheet_horsepower`, `carsheet_curb_weight_lbs` | Reported brake horsepower and curb weight in pounds. |
| `carsheet_range_mi`, `carsheet_electric_mi` | CarSheet's general range for gasoline, diesel, flex-fuel and non-plug-in hybrid vehicles, and its separate electric range for BEVs and PHEVs, in miles. |
| `evcompare_battery_kwh`, `evcompare_max_dc_kw` | Usable battery energy in kWh and peak DC charging power in kW. |

## Matching decisions

The rules live in [harmonize.R](code/harmonize.R). Each source is reduced
to one candidate summary per EPA ID before joining. A source row can be
a candidate for more than one EPA ID. Do not sum candidate counts to
estimate the number of distinct retail trims.

1. **Classify powertrains.** EPA's `atvType` identifies electric vehicles,
   hybrids, fuel cells and flex-fuel vehicles. Primary fuel distinguishes diesel,
   natural gas and conventional gasoline. Unclassified records stay in the file.
   On the CarSheet side, separate flex fuel from gasoline. When the powertrain
   is missing, a cylinder description and positive electric range together
   suggest a PHEV. Leave other unknowns unmatched.
2. **Match the CarSheet configuration.** Require equal year, make, model,
   powertrain, drive, manual or automatic transmission, and cylinder count
   (ignored for BEVs and fuel cells). Lowercase names and keep only ASCII
   letters, digits and plus signs. Strip a final EPA drive abbreviation from
   the model. Part-time 4WD counts as 4WD. EPA's combined 4WD/AWD category
   accepts either. A generic 2WD category cannot establish front or rear drive.
   Missing keys never match. Check explicit sedan, coupe, convertible, wagon
   and hatchback labels. For EPA door labels such as `5Dr`, count the hatch
   as one additional door on CarSheet hatchbacks.
3. **Resolve model differences.** Reject conflicting electric ranges when
   both sources give one. Prefer the normalized model match. Only when none
   survives, try EPA's `baseModel` with the same checks and require equal
   electric miles for plug-ins or equal positive combined fuel economy for
   other vehicles. Never borrow a different model year. Engine displacement,
   wheel packages and options can still differ.
4. **Link EV Compare directly.** Read the EPA ID from the FuelEconomy.gov
   sticker or range reference. Reject conflicting IDs. Require a BEV with
   matching year, make and drive, allowing EV Compare AWD for EPA 4WD.
   When EPA reports range, require the same mileage. No name guessing.
5. **Handle ambiguity.** Only report a trim or physical specification if all
   candidates for that source agree, including missingness. Keep minimum and
   maximum prices separately. A missing price makes that source's bounds
   unavailable. Prefer complete EV Compare bounds because of the direct ID
   link, then CarSheet. Never average across trims.
6. **Keep range definitions separate.** Use positive EPA `range` for BEVs
   and positive integer `rangeA` for PHEVs whose second fuel is electricity.
   For PHEVs this is charge-depleting distance. Gasoline may also be used
   when `phevBlended` is true. Fall back only to agreed CarSheet electric
   miles. CarSheet's general range can exceed 1,000 miles for plug-ins, so
   it never supplies electric miles.

## Rebuild and test

Use R 4.3 or later and dplyr 1.1 or later. Install the packages once.

```r
install.packages(c("arrow", "dplyr", "jsonlite", "readr", "stringr", "httr2"))
```

Run these commands from the repository root. The saved inputs are sufficient
for both commands offline.

```sh
Rscript code/build.R
Rscript code/test.R
```

The build writes a temporary Parquet file, reads it back and checks every EPA
column before replacing [data/vehicles.parquet](data/vehicles.parquet).
The tests cover duplicate IDs, trim conflicts, body styles, cross-year matches,
source precedence, fuel-specific range and preservation of the EPA records.

### Refresh the data

FuelEconomy.gov [reports weekly updates](https://www.fueleconomy.gov/feg/printGuides.shtml)
for Find a Car and its web services. This repository uses manual refreshes.
Run the EPA step weekly and the independent EV Compare step when its feed changes.

```sh
Rscript code/refresh.R epa
Rscript code/refresh.R evcompare
Rscript code/build.R
Rscript code/test.R
```

The EPA step downloads the [uncompressed CSV](https://www.fueleconomy.gov/feg/epadata/vehicles.csv).
It stops if the download lacks required fields, duplicates IDs, has fewer rows
or ends earlier than the saved copy. Review legitimate deletions manually.
If the service returns a maintenance page, keep the previous snapshot.
The EV Compare step selects fields from the feed's `models` array.
To replace CarSheet, copy the scraper's `data-raw/data.parquet` and
`data-raw/columns.csv` to the two CarSheet paths listed above.

For each update, review the printed coverage by powertrain, record source
dates and counts here, and keep the inputs and output together. When changing
a match rule, add a test for the affected case and document the reason here.

## License and data reuse

The [MIT License](code/LICENSE) applies only to the source code in [code/](code/).
It excludes the source datasets in [data-raw/](data-raw/) and the combined
[vehicles.parquet](data/vehicles.parquet) file.

[EV Compare](https://evcompare.org/data/evs.json) labels its dataset CC0 1.0.
The EPA and DOE data come from FuelEconomy.gov. CarSheet's redistribution
terms have not been verified. Confirm those terms before distributing its
snapshot or the combined file. No blanket data license is asserted here.
