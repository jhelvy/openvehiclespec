Explains 11 price conflicts and corrects one price.

- The 2025 Lucid Air Pure with 19-inch wheels (48374) is now $69,900 instead of
  $70,900, which is the 2026 price. `trims.parquet` has the same correction.
- `msrp_conflict` is now `FALSE` for 11 plug-ins whose sources list prices from
  different dates or model years. The
  [price review](https://github.com/jhelvy/ovs/blob/main/data-raw/price-review.csv)
  gives the evidence for each. The other 30 conflicts stay flagged.
- No other price or range changed. Both tables have the same rows and columns.

The EPA records are still from August 13, 2025. The data are under
[CC BY 4.0](https://jhelvy.github.io/ovs/vignettes/license.html).
