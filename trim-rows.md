# Trim rows, a proposed format

This is a prototype for [step 8 of the roadmap](ROADMAP.md). The public
[vehicles.parquet](data/vehicles.parquet) still has one row per EPA ID.
Build the proposed file locally with

```sh
Rscript code/prototype-trims.R
```

## What changes

An EPA configuration can cover several retail trims. The proposal gives each
identified trim its own row and leaves every other configuration as one row.
The Kia Niro Plug-in Hybrid would change from

| `id` | Model | `msrp_min_usd` | `msrp_max_usd` |
| ---: | --- | ---: | ---: |
| 48666 | Niro Plug-in Hybrid | 34,490 | 40,790 |

to

| `ovs_id` | `id` | Model | `row_scope` | `trim` | `trim_msrp_usd` | `msrp_min_usd` | `msrp_max_usd` |
| --- | ---: | --- | --- | --- | ---: | ---: | ---: |
| OVS-060005 | 48666 | Niro Plug-in Hybrid | trim | EX | 34,490 | 34,490 | 40,790 |
| OVS-060006 | 48666 | Niro Plug-in Hybrid | trim | SX Touring | 40,790 | 34,490 | 40,790 |

These IDs are provisional. Final numbers are assigned when the format is adopted.

- Every existing column keeps its name, meaning and value, and repeats on each
  trim of the same EPA ID. `msrp_min_usd` and `msrp_max_usd` still describe
  the configuration. `trim_msrp_usd` describes the row.
- New columns are `ovs_id`, `row_scope` (`trim` or `configuration`), `trim`,
  `trim_msrp_usd`, `trim_sources`, `trim_horsepower`, `trim_curb_weight_lbs`
  and `trim_battery_kwh`.

## When a configuration splits

One source must name at least two trims for the EPA ID with no missing or
repeated label. Manufacturer prices come first, then EV Compare, then
CarSheet. CarSheet must also match all ratings, and no other EPA ID can
claim any of its trims. Another source adds to a row only if its label
matches. It never creates one. A single known trim does not split because
others may exist.

| Effect on the December 24, 2026 build | Count |
| --- | ---: |
| EPA configurations | 48,671 |
| Configurations that split | 6,086 |
| Trim rows | 17,899 |
| Rows in the proposed file | 60,484 |
| Trims supported by two sources | 3 |

| Powertrain | Trim rows |
| --- | ---: |
| Gasoline | 15,647 |
| Flex fuel | 729 |
| Hybrid | 662 |
| Plug-in hybrid | 360 |
| Battery electric | 321 |
| Diesel | 166 |
| Natural gas | 14 |

CarSheet defines 6,059 of the 6,086 splits. Manufacturers define 26 and
EV Compare one. The lowest and highest trim price equal the configuration's
bounds in every case. The Parquet file grows from 2.5 MB to 3.3 MB, and the
ID registry adds a 2.0 MB CSV.

Many ambiguous configurations stay as one row. The 2021 Mercedes-AMG GT Coupe
(43518) and Roadster (43521) both match the Base coupe, so neither can claim it.

## Stable IDs

A registry assigns each `ovs_id` from the EPA ID and trim name. Row order,
prices, new sources, capitalization and punctuation leave it unchanged.
A split or merge retires the old ID and lists its successors. IDs are never
reused. If one trim disappears while its siblings remain, the build stops,
because the trim may have been renamed. Correct the label in the registry to
keep its ID, or record its retirement.

## Working with the proposed file

```r
rows <- arrow::read_parquet("prototype/vehicles-trims.parquet")

# Count vehicles or summarize EPA values. Use one row per EPA ID.
configurations <- dplyr::distinct(rows, id, .keep_all = TRUE)

# Compare trim prices.
trims <- dplyr::filter(rows, row_scope == "trim")
```

Counting rows of the proposed file, or averaging MPG over them, gives extra
weight to configurations with several identified trims. Joins on `id` would
return several rows. The current file has neither problem.

## Before adopting it

- Choose whether the public file changes or the trims are published some other way.
- Shorten manufacturer labels that repeat the model, such as "XC60 T8 eAWD
  plug-in hybrid, Core". CarSheet's "T8 Polestar Engineered" does not match
  Volvo's label for the same trim.
- Commit the registry and assign the first permanent IDs.
