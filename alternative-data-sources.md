# Alternative US Vehicle Data Sources

`carsheet.io` appears to be unmaintained: as of **2026-12-22**, it still contains **65,310 rows** ending at a partial 2025 model year (**565 rows / 30 makes** in 2025 vs. **2,670 rows / 41 makes** in 2024), identical to the Jan 7, 2026 scrape.

Below are actively maintained alternatives for building an up-to-date US-market vehicle dataset — with a focus on **make, model, year, trim, MSRP, and driving range for EVs**.

## Quick Comparison

| Source | Powertrains | Years | Trim | MSRP | EPA Range | Format / Access | License / Cost |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `carsheet.io` (this repo) | All | 1990–2024 (partial 2025) | Yes | Yes | Yes | Internal JSON (`code/fetch-data.R`) | Unofficial / unmaintained |
| **evcompare.org** | BEV only | Current market (2024–2027) | Yes | Yes | Yes | Static JSON (`evs.json`) | Free (CC0 1.0) |
| **fueleconomy.gov** (EPA/DOE) | All (BEV, PHEV, ICE, etc.) | 1984–current | Variant | No | Yes | Bulk CSV ZIP + REST API | Public domain (US gov) |
| **NLR Vehicles API** (ex-NREL) | Alt-fuel | Multi-year | Limited | No | Limited | REST API (JSON) | Free API key (`api.data.gov`) |
| **WA State / Data.gov EV Pop.** | BEV, PHEV | Historical–current | No | Phased out | Yes | Bulk CSV + SODA API | Public open data |
| **Edmunds EV Leaderboard** | BEV | Current / recent | Yes | Context | Yes (+ real-world) | Web page | Reference / cross-check |
| **Commercial APIs** | All | Historical–current | Yes | Yes | Varies | REST API / CSV | Paid |

## Source Details

### 1. evcompare.org (Open BEV Spec Dataset)

- **URLs:**
  - Full dataset: `https://evcompare.org/data/evs.json` (~432 KB)
  - Update check: `https://evcompare.org/data/current.json` (SHA-256 hash, count, timestamp)
  - Site: `https://evcompare.org/`
- **License:** CC0 1.0 (public domain)
- **Verified snapshot (2026-12-22):** Generated `2026-09-02`, **154 US-market BEV trims** (`2024`: 2, `2025`: 67, `2026`: 69, `2027`: 16).
- **Relevant fields:**
  - Core: `id`, `make`, `model`, `modelYear`, `trim`, `msrp`, `bodyStyle`, `epaSizeClass`, `drivetrain`, `lastVerifiedDate`
  - Range & EPA join key: `range.epaMiles`, `range.source` (contains `fueleconomy.gov` `id=...` URLs), `links.epaWindowSticker`
  - Extra EV specs: `battery.usableKwh`, `battery.warrantyYears`, `battery.warrantyMiles`, `charging.maxDcKw`, `charging.level2Kw`, `charging.portType`, `charging.superchargerAccess`, `charging.heatPump`, `charging.vehicleToLoad`, `performance.horsepowerHp`, `performance.topSpeedMph`, `cargo.*`, `towCapacityLbs`, `groundClearanceIn`, `notes`
- **Limitations:** BEVs only (excludes PHEVs and range-extenders); focused on currently sold trims rather than discontinued historical model years.

### 2. FuelEconomy.gov (EPA / DOE)

- **URLs:**
  - Bulk CSV: `https://www.fueleconomy.gov/feg/epadata/vehicles.csv.zip`
  - Download page: `https://www.fueleconomy.gov/feg/download.shtml`
  - REST API: `https://www.fueleconomy.gov/ws/rest/` (docs: `https://www.fueleconomy.gov/feg/ws/index.shtml`)
- **Useful endpoints:**
  - `/vehicle/menu/year`
  - `/vehicle/menu/make?year=2026`
  - `/vehicle/menu/options?year=2026&make=Tesla`
  - `/vehicle/{id}`
- **Relevant columns in `vehicles.csv`:** `id`, `year`, `make`, `model`, `fuelType1`, `fuelType`, `range`, `rangeCity`, `rangeHwy`, `cityE`, `highwayE`, `combE`, `phevCity`, `phevHwy`, `phevComb`, MPGe fields.
- **Limitations:** No MSRP. *(Note: returned a temporary "Site Down for Maintenance" page when checked on 2026-12-22.)*

### 3. NLR (formerly NREL) Alternative Fuel Vehicles API

- **Endpoint:** `https://developer.nlr.gov/api/vehicles/v1/light-duty-automobiles.json` *(replaces retired `developer.nrel.gov`)*
- **Key params:** `api_key` (free via `api.data.gov` / `developer.nlr.gov`), `fuel_type=ELEC`, `year`, `manufacturer`, `limit`.
- **Notes:** Good catalog of alternative-fuel models, though pricing (MSRP) and full EPA range details are better pulled from `fueleconomy.gov` and `evcompare.org`.

### 4. Washington State / Data.gov EV Population Data

- **URLs:** `https://data.wa.gov/` / `https://catalog.data.gov/dataset/electric-vehicle-population-data`
- **Format:** Bulk CSV and SODA JSON API.
- **Notes:** Useful for fleet/registration counts alongside make, model, year, BEV/PHEV type, and EPA range; base MSRP was phased out of newer entries starting late 2025/2026.

### 5. Reference / Cross-Check & Commercial Options

- **Edmunds Tested EV Range Leaderboard:** `https://www.edmunds.com/car-news/electric-car-range-and-consumption-gps.html` — pairs official EPA range with real-world highway range tests.
- **InsideEVs / BEV Database / EV Safe Charge Buyers Guide:** Helpful for spot-checking trims, MSRPs, and newly announced models.
- **Commercial APIs / dumps** (e.g., CarsDataset, Datatorq, MarketCheck): Consider if you need a single maintained feed with historical + current trim-level MSRP across *all* powertrains (including ICE and PHEVs).

## Notes for Harmonizing Sources

1. **Suggested role for each free source:**
   - `carsheet.io` (`data-raw/data.parquet`): Historical baseline (**1990–2024**, all powertrains including MSRP and specs).
   - `fueleconomy.gov` (`vehicles.csv.zip`): Authoritative **EPA range and efficiency** backbone across **1984–current** for both BEVs and PHEVs.
   - `evcompare.org` (`evs.json`): **2025–2027 US BEV trims and MSRPs** (plus battery/charging details).
2. **Join keys:**
   - `evcompare.org` embeds EPA vehicle IDs in `range.source` and `links.epaWindowSticker` (`?action=sbs&id=<epa_id>`), which map directly to `id` in `fueleconomy.gov`'s `vehicles.csv`.
   - Matching `carsheet.io` rows requires normalizing `make`, `model`, `year`, and `trim` (watch for drivetrain/wheel-size variants and differing trim naming conventions).
3. **Remaining gap:** Trim-level **MSRP for 2025–2027 PHEVs** (and discontinued 2025 ICE/EV trims) is not covered by `evcompare.org` or `fueleconomy.gov` and would need a supplemental source.
