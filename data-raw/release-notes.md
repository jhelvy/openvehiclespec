First data release.

- `vehicles.parquet` has one row per EPA vehicle ID, with 48,671 vehicles from
  model years 1984 to 2026. It adds prices, driving range and match evidence to
  every EPA field.
- `trims.parquet` has one row per retail trim, with 26,569 trims for 13,894 vehicles.
- `dictionary.csv` describes every column in both tables.

The EPA records are from August 13, 2025. The other sources were saved in
September and December 2026. No blanket data license is asserted. See the
[source terms](https://github.com/jhelvy/openvehiclespec#license-and-data-reuse).
