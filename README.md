<img src="man/figures/logo.png" align="right" height="139" alt="ovs hex logo" />

# Open Vehicle Specs

Open Vehicle Specs adds prices, driving range and other specifications to the US
[FuelEconomy.gov vehicle table](https://www.fueleconomy.gov/feg/download.shtml).
It covers 48,671 vehicles from model years 1984 to 2026 in two tables that join
on the EPA `id`.

| Table | One row per | Holds |
| --- | --- | --- |
| [vehicles.parquet](https://github.com/jhelvy/openvehiclespec/releases/latest/download/vehicles.parquet) | EPA vehicle ID | Every EPA field, plus prices, range and match evidence |
| [trims.parquet](https://github.com/jhelvy/openvehiclespec/releases/latest/download/trims.parquet) | Retail trim | Only what differs by trim, such as name, MSRP and horsepower |

Use them from R with the `ovs` package, or download the files and open them in
Python, DuckDB or anything else that reads Parquet.

## Use it in R

```r
# install.packages("pak")
pak::pak("jhelvy/openvehiclespec")

library(ovs)
head(vehicles)
head(trims)
```

Both tables load with the package. See `?vehicles` and `?trims` for every
variable. Use `ovs_data()` to download a different version.

## Use it in Python

```python
import pandas as pd

vehicles = pd.read_parquet(
    "https://github.com/jhelvy/openvehiclespec/releases/latest/download/vehicles.parquet"
)
```

## What to know first

- **Prices are incomplete.** 23,678 vehicles have one, including 95% of electric
  vehicles and plug-in hybrids. Prices are MSRPs in nominal dollars.
- **Trims are incomplete.** 26,569 trims cover 13,894 vehicles.
- **Recent years are thin.** The EPA records are from August 13, 2025.

[Get started](https://jhelvy.github.io/openvehiclespec/vignettes/get-started.html) shows how to use both tables, and
[Sources and methods](https://jhelvy.github.io/openvehiclespec/vignettes/sources.html) explains where each value comes from.
To rebuild the data, see the [build instructions](https://github.com/jhelvy/openvehiclespec/blob/main/data-raw/README.md).

## License

The code is under the [MIT License](https://github.com/jhelvy/openvehiclespec/blob/main/LICENSE.md). The data are under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), so credit Open Vehicle Specs
when you use them. The [license note](https://jhelvy.github.io/openvehiclespec/vignettes/sources.html#license-and-data-reuse) says what
that covers and lists the terms of each source.

Found a wrong value or have a source to suggest?
[Open an issue](https://github.com/jhelvy/openvehiclespec/issues).
