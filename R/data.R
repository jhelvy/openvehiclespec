# Written by data-raw/package-data.R from data-raw/dictionary.csv. Do not edit.

#' Vehicles in the Open Vehicle Specs data
#'
#' One row per EPA vehicle ID, with every 'fueleconomy.gov' field plus prices,
#' driving range and match evidence. A model can have several IDs for different
#' engines, transmissions, wheel sizes or other configurations.
#'
#' EPA's own fields keep the codes EPA uses for missing values, usually 0 or -1.
#' Added fields are `NA` instead. `attr(vehicles, "ovs_version")` gives the data
#' version. Use [ovs_data()] to load a different one.
#'
#' @format
#' A data frame with 48,671 rows and 150 columns.
#'
#' Variable | Unit | Description | Source
#' -------- | ---- | ----------- | ------
#' `id` |  | EPA vehicle ID. Unique in this table. | EPA
#' `year` |  | Model year. | EPA
#' `make` |  | Manufacturer or division. | EPA
#' `model` |  | Model name, as EPA lists it. | EPA
#' `powertrain` |  | gasoline, diesel, flex (flex fuel), cng (compressed natural gas), hev (hybrid), phev (plug-in hybrid), bev (battery electric), fcev (fuel cell) or other. | EPA, derived
#' `msrp_usd` | USD | MSRP if the lowest and highest matched prices are equal. Nominal, as reported, with no adjustment for inflation, fees, taxes, options or incentives. | Selected
#' `msrp_min_usd` | USD | Lowest matched MSRP. | Selected
#' `msrp_max_usd` | USD | Highest matched MSRP. | Selected
#' `msrp_source` |  | Source of the price bounds: manufacturer, evcompare, carsheet or epa_listing, in that order of preference. Missing if there are no bounds. | Open Vehicle Specs
#' `electric_range_mi` | miles | Selected electric range. Can be charge-depleting miles for a plug-in hybrid. To compare vehicles use all_electric_range_mi. | EPA or CarSheet
#' `electric_range_source` |  | Origin of electric_range_mi: epa.range, epa.rangeA or carsheet. | Open Vehicle Specs
#' `carsheet_n` |  | Number of matching CarSheet trims. 0 if none. | Open Vehicle Specs
#' `evcompare_n` |  | Number of matching EV Compare trims. 0 if none. | Open Vehicle Specs
#' `barrels08` | barrels/year | Annual petroleum consumption for the primary fuel. A barrel is 42 gallons. Includes production and distribution. | EPA
#' `barrelsA08` | barrels/year | Annual petroleum consumption for the second fuel. 0 if not available or not applicable. | EPA
#' `charge120` | hours | Time to charge at 120 V. 0 if not available or not applicable. | EPA
#' `charge240` | hours | Time to charge at 240 V. 0 if not available or not applicable. | EPA
#' `city08` | MPG or MPGe | City fuel economy for the primary fuel. MPGe for electric and natural gas vehicles. | EPA
#' `city08U` | MPG or MPGe | Unrounded city08. Not available for some vehicles. 0 if not available or not applicable. | EPA
#' `cityA08` | MPG or MPGe | City fuel economy for the second fuel. 0 if not available or not applicable. | EPA
#' `cityA08U` | MPG or MPGe | Unrounded cityA08. 0 if not available or not applicable. | EPA
#' `cityCD` | gallons/100 miles | City gasoline consumption in charge-depleting mode. Used only for blended plug-in hybrids. 0 if not available or not applicable. | EPA
#' `cityE` | kWh/100 miles | City electricity consumption. 0 if not available or not applicable. | EPA
#' `cityUF` | share | EPA city utility factor, the share of electric driving for plug-in hybrids. 0 if not available or not applicable. | EPA
#' `co2` | g/mile | Tailpipe CO2 for the primary fuel. -1 if not available. | EPA
#' `co2A` | g/mile | Tailpipe CO2 for the second fuel. -1 if not available. | EPA
#' `co2TailpipeAGpm` | g/mile | Tailpipe CO2 for the second fuel. Estimated with an EPA emission factor before model year 2013. 0 if not available or not applicable. | EPA
#' `co2TailpipeGpm` | g/mile | Tailpipe CO2 for the primary fuel. Estimated with an EPA emission factor before model year 2013. | EPA
#' `comb08` | MPG or MPGe | Combined fuel economy for the primary fuel. MPGe for electric and natural gas vehicles. | EPA
#' `comb08U` | MPG or MPGe | Unrounded comb08. Not available for some vehicles. 0 if not available or not applicable. | EPA
#' `combA08` | MPG or MPGe | Combined fuel economy for the second fuel. 0 if not available or not applicable. | EPA
#' `combA08U` | MPG or MPGe | Unrounded combA08. 0 if not available or not applicable. | EPA
#' `combE` | kWh/100 miles | Combined electricity consumption. 0 if not available or not applicable. | EPA
#' `combinedCD` | gallons/100 miles | Combined gasoline consumption in charge-depleting mode. Used only for blended plug-in hybrids. 0 if not available or not applicable. | EPA
#' `combinedUF` | share | EPA combined utility factor, the share of electric driving for plug-in hybrids. 0 if not available or not applicable. | EPA
#' `cylinders` |  | Engine cylinders. | EPA
#' `displ` | liters | Engine displacement. | EPA
#' `drive` |  | Drive axle type, as EPA lists it. EPA did not separate all-wheel from four-wheel drive before model year 2010. | EPA
#' `engId` |  | EPA model type index. | EPA
#' `eng_dscr` |  | Engine descriptor. | EPA
#' `feScore` | 1-10 | EPA Fuel Economy Score. -1 if not available. | EPA
#' `fuelCost08` | USD/year | Annual cost of the primary fuel for 15,000 miles, 55% of them in the city. | EPA
#' `fuelCostA08` | USD/year | Annual cost of the second fuel for 15,000 miles, 55% of them in the city. 0 if not available or not applicable. | EPA
#' `fuelType` |  | Fuel type, combining fuelType1 and fuelType2. | EPA
#' `fuelType1` |  | Primary fuel. The conventional fuel in a dual-fuel vehicle. | EPA
#' `ghgScore` | 1-10 | EPA greenhouse gas score. -1 if not available. | EPA
#' `ghgScoreA` | 1-10 | EPA greenhouse gas score on the second fuel. -1 if not available. | EPA
#' `highway08` | MPG or MPGe | Highway fuel economy for the primary fuel. MPGe for electric and natural gas vehicles. | EPA
#' `highway08U` | MPG or MPGe | Unrounded highway08. Not available for some vehicles. 0 if not available or not applicable. | EPA
#' `highwayA08` | MPG or MPGe | Highway fuel economy for the second fuel. 0 if not available or not applicable. | EPA
#' `highwayA08U` | MPG or MPGe | Unrounded highwayA08. 0 if not available or not applicable. | EPA
#' `highwayCD` | gallons/100 miles | Highway gasoline consumption in charge-depleting mode. Used only for blended plug-in hybrids. 0 if not available or not applicable. | EPA
#' `highwayE` | kWh/100 miles | Highway electricity consumption. 0 if not available or not applicable. | EPA
#' `highwayUF` | share | EPA highway utility factor, the share of electric driving for plug-in hybrids. 0 if not available or not applicable. | EPA
#' `hlv` | cubic feet | Hatchback luggage volume. 0 if not available or not applicable. | EPA
#' `hpv` | cubic feet | Hatchback passenger volume. 0 if not available or not applicable. | EPA
#' `lv2` | cubic feet | Two-door luggage volume. 0 if not available or not applicable. | EPA
#' `lv4` | cubic feet | Four-door luggage volume. 0 if not available or not applicable. | EPA
#' `mpgData` |  | Y if drivers have shared My MPG data for the vehicle, otherwise N. | EPA
#' `phevBlended` |  | TRUE if a plug-in hybrid uses both gasoline and electricity in charge-depleting mode. | EPA
#' `pv2` | cubic feet | Two-door passenger volume. 0 if not available or not applicable. | EPA
#' `pv4` | cubic feet | Four-door passenger volume. 0 if not available or not applicable. | EPA
#' `range` | miles | EPA range on the primary fuel. Filled for electric and fuel cell vehicles and plug-in hybrids. 0 if not available or not applicable. | EPA
#' `rangeCity` | miles | EPA city range on the primary fuel. 0 if not available or not applicable. | EPA
#' `rangeCityA` | miles | EPA city range on the second fuel. 0 if not available or not applicable. | EPA
#' `rangeHwy` | miles | EPA highway range on the primary fuel. 0 if not available or not applicable. | EPA
#' `rangeHwyA` | miles | EPA highway range on the second fuel. 0 if not available or not applicable. | EPA
#' `trany` |  | Transmission. | EPA
#' `UCity` | MPG or MPGe | Unadjusted city fuel economy for the primary fuel, from the EPA test. | EPA
#' `UCityA` | MPG or MPGe | Unadjusted city fuel economy for the second fuel. 0 if not available or not applicable. | EPA
#' `UHighway` | MPG or MPGe | Unadjusted highway fuel economy for the primary fuel, from the EPA test. | EPA
#' `UHighwayA` | MPG or MPGe | Unadjusted highway fuel economy for the second fuel. 0 if not available or not applicable. | EPA
#' `VClass` |  | EPA vehicle size class. | EPA
#' `youSaveSpend` | USD | Fuel cost saved over five years compared to an average car. Negative means more spent. | EPA
#' `baseModel` |  | Base model name. | EPA
#' `guzzler` |  | G or T if the vehicle is subject to the gas guzzler tax. EPA does not define the value S. | EPA
#' `trans_dscr` |  | Transmission descriptor. | EPA
#' `tCharger` |  | T if the vehicle is turbocharged. | EPA
#' `sCharger` |  | S if the vehicle is supercharged. | EPA
#' `atvType` |  | Type of alternative fuel or advanced technology vehicle, such as EV, Plug-in Hybrid, Hybrid, FFV or Diesel. | EPA
#' `fuelType2` |  | Second fuel in a dual-fuel vehicle, such as E85 or electricity. | EPA
#' `rangeA` | miles | EPA range on the second fuel, kept as text. For plug-in hybrids this is the charge-depleting range. | EPA
#' `evMotor` |  | Electric motor, kept as text. EPA describes it in kW, but older hybrids list the battery. | EPA
#' `mfrCode` |  | Three-character manufacturer code. | EPA
#' `c240Dscr` |  | Charger description for charge240. | EPA
#' `charge240b` | hours | Time to charge at 240 V with the alternate charger. 0 if not available or not applicable. | EPA
#' `c240bDscr` |  | Alternate charger description. | EPA
#' `createdOn` |  | Date EPA created the record. | EPA
#' `modifiedOn` |  | Date EPA last modified the record. | EPA
#' `startStop` |  | Y or N for stop-start technology. Missing for older vehicles. | EPA
#' `phevCity` | MPGe | EPA composite gasoline and electricity city rating for plug-in hybrids. 0 if not available or not applicable. | EPA
#' `phevHwy` | MPGe | EPA composite gasoline and electricity highway rating for plug-in hybrids. 0 if not available or not applicable. | EPA
#' `phevComb` | MPGe | EPA composite gasoline and electricity combined rating for plug-in hybrids. 0 if not available or not applicable. | EPA
#' `drivetrain` |  | FWD, RWD, AWD, 4WD (including part-time) or 4WD/AWD, from drive. | EPA, derived
#' `epa_electric_mi` | miles | EPA electric range, from range for electric vehicles and rangeA for plug-in hybrids. | EPA, derived
#' `battery_pack` |  | Battery pack name. A Tesla number is a badge, not a capacity. | Model name or individual sources
#' `motor_count` |  | Number of electric motors. Filled for a few makes. | Model name
#' `wheel_size_in` | inches | Wheel diameter. Missing if EPA groups several sizes. | Model name
#' `performance_variant` |  | TRUE if the vehicle is a performance version. Filled for a few makes. | Model name
#' `carsheet_match` |  | Rule that linked the CarSheet trims: model, base_rating, drive_label, reviewed or reviewed_phev. Missing if none matched. | Open Vehicle Specs
#' `carsheet_ids` |  | CarSheet IDs, separated by a vertical bar. Look them up in carsheet_id in the source file. | CarSheet
#' `carsheet_trim` |  | CarSheet trim, if the matches agree. | CarSheet
#' `carsheet_msrp_min_usd` | USD | Lowest CarSheet MSRP. | CarSheet
#' `carsheet_msrp_max_usd` | USD | Highest CarSheet MSRP. | CarSheet
#' `carsheet_horsepower` | hp | Horsepower, if the matches agree. | CarSheet
#' `carsheet_curb_weight_lbs` | pounds | Curb weight, if the matches agree. | CarSheet
#' `carsheet_electric_mi` | miles | CarSheet's electric range. Electric-only or charge-depleting miles for a plug-in hybrid. | CarSheet
#' `carsheet_range_mi` | miles | CarSheet's total range for vehicles without a plug. | CarSheet
#' `carsheet_variant_id` |  | CarSheet ID of a trim that matches except for wheels or options. Not counted in carsheet_n or used for price bounds, range or specifications. | CarSheet
#' `carsheet_variant_trim` |  | Name of the carsheet_variant_id trim. | CarSheet
#' `carsheet_variant_msrp_usd` | USD | Starting MSRP of the carsheet_variant_id trim. | CarSheet
#' `evcompare_ids` |  | EV Compare IDs, separated by a vertical bar. | EV Compare
#' `evcompare_trim` |  | EV Compare trim, if the matches agree. | EV Compare
#' `evcompare_msrp_min_usd` | USD | Lowest EV Compare MSRP. | EV Compare
#' `evcompare_msrp_max_usd` | USD | Highest EV Compare MSRP. | EV Compare
#' `evcompare_battery_kwh` | kWh | Usable battery energy, if the matches agree. | EV Compare
#' `evcompare_max_dc_kw` | kW | Peak DC charging power, if the matches agree. | EV Compare
#' `driveclean_msrp_usd` | USD | Listed MSRP. | DriveClean
#' `driveclean_url` |  | Page with the DriveClean price. | DriveClean
#' `afdc_page` |  | Page of the PDF guide. | AFDC
#' `afdc_electric_mi` | miles | Electric range in the guide. Can include blended use. | AFDC
#' `afdc_total_mi` | miles | Total range in the guide. | AFDC
#' `afdc_battery_kwh` | kWh | Battery capacity in the guide. Can differ from usable energy. | AFDC
#' `afdc_base_msrp_usd` | USD | Base MSRP in the guide. | AFDC
#' `insideevs_label` |  | Model label in the article. | InsideEVs
#' `insideevs_base_msrp_usd` | USD | Base MSRP for the wheel configuration. | InsideEVs
#' `insideevs_url` |  | Article with the InsideEVs price. | InsideEVs
#' `cars_com_label` |  | Cars.com style. | Cars.com
#' `cars_com_base_msrp_usd` | USD | Starting MSRP. | Cars.com
#' `cars_com_url` |  | Page with the Cars.com price. | Cars.com
#' `cargurus_label` |  | CarGurus trim and drive. | CarGurus
#' `cargurus_base_msrp_usd` | USD | Base MSRP. | CarGurus
#' `cargurus_url` |  | Page with the CarGurus price. | CarGurus
#' `manufacturer_min_usd` | USD | Lowest MSRP published by the carmaker. | Carmakers
#' `manufacturer_max_usd` | USD | Highest MSRP published by the carmaker. | Carmakers
#' `epa_listing_min_usd` | USD | Lowest MSRP in the FuelEconomy.gov listing. | FuelEconomy.gov, credited to Edmunds
#' `epa_listing_max_usd` | USD | Highest MSRP in the FuelEconomy.gov listing. | FuelEconomy.gov, credited to Edmunds
#' `epa_listing_electric_mi` | miles | Upper end of the electric-only range in the FuelEconomy.gov listing. | FuelEconomy.gov
#' `listed_msrp_usd` | USD | One listed or starting price. Can leave out wheels and other options. Use it when msrp_min_usd is missing. | Selected
#' `listed_msrp_source` |  | Source of listed_msrp_usd: driveclean, afdc, insideevs, cars_com, cargurus or carsheet_variant, in that order of preference, then individual sources. | Open Vehicle Specs
#' `total_range_mi` | miles | Total EPA range for electric vehicles and plug-in hybrids. Already includes miles on a charged battery. | EPA, derived
#' `charge_depleting_range_mi` | miles | EPA miles before a plug-in hybrid's battery is depleted. Can include some gasoline use. | EPA, derived
#' `all_electric_range_mi` | miles | Electric-only range. The best field for comparing electric vehicles and plug-in hybrids. Plug-in hybrids use the FuelEconomy.gov listing, then rangeA if phevBlended is FALSE. | EPA or FuelEconomy.gov
#' `match_method` |  | How the source of the selected price was linked: epa_id, curated, crosswalk, model, base_rating, drive_label or trim. | Open Vehicle Specs
#' `match_quality` |  | exact, reviewed, partial or unconfirmed, by how well the source agrees with EPA's ratings. | Open Vehicle Specs
#' `msrp_type` |  | trim (one trim), common (shared by several trims or without a trim name), interval (low and high differ) or starting (listed price only). | Open Vehicle Specs
#' `msrp_n_sources` |  | Number of sources that give the selected price. They are not always independent. | Open Vehicle Specs
#' `msrp_conflict` |  | TRUE if prices disagree without an explanation. Missing if there was nothing to compare. | Open Vehicle Specs
#' `range_conflict` |  | TRUE if a listing reports more electric-only than charge-depleting miles. Missing if there was nothing to compare. | Open Vehicle Specs
#' `manually_reviewed` |  | TRUE if a saved record covers this vehicle. Missing if it has no price. | Open Vehicle Specs
#'
#' @section License:
#' The data are licensed under
#' [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). EPA records are in
#' the public domain. See the
#' [source terms](https://jhelvy.github.io/ovs/vignettes/sources.html#license-and-data-reuse).
#'
#' @source [FuelEconomy.gov](https://www.fueleconomy.gov/feg/download.shtml) and the
#' [sources](https://jhelvy.github.io/ovs/vignettes/sources.html)
#' named in the last column.
#' @seealso [trims]
#' @examples
#' library(dplyr)
#'
#' vehicles |>
#'   filter(year == 2025, make == "Kia", powertrain == "bev") |>
#'   select(id, model, all_electric_range_mi, msrp_min_usd, msrp_max_usd)
"vehicles"

#' Trims in the Open Vehicle Specs data
#'
#' One row per retail trim, with only what differs by trim. Join it to [vehicles]
#' by `id`. The trims listed for a vehicle may be incomplete, and a vehicle with no
#' trims here is unresolved, not trimless.
#'
#' @format
#' A data frame with 26,569 rows and 8 columns.
#'
#' Variable | Unit | Description | Source
#' -------- | ---- | ----------- | ------
#' `ovs_id` |  | Permanent ID of the trim. Unique in this table. | Open Vehicle Specs
#' `id` |  | EPA vehicle ID. Joins to the vehicles table. | EPA
#' `trim` |  | Trim name from the first source listed. Manufacturer and EV Compare names drop a repeated model name or final drive label. | First source listed
#' `msrp_usd` | USD | MSRP of the trim. Nominal, as reported. Never missing. | First source listed
#' `horsepower` | hp | Horsepower. | CarSheet
#' `curb_weight_lbs` | pounds | Curb weight. | CarSheet
#' `battery_kwh` | kWh | Usable battery energy. | EV Compare
#' `sources` |  | Sources for the row, separated by a vertical bar. The first supplies the name and price. | Open Vehicle Specs
#'
#' @section License:
#' The data are licensed under
#' [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). EPA records are in
#' the public domain. See the
#' [source terms](https://jhelvy.github.io/ovs/vignettes/sources.html#license-and-data-reuse).
#'
#' @source [FuelEconomy.gov](https://www.fueleconomy.gov/feg/download.shtml) and the
#' [sources](https://jhelvy.github.io/ovs/vignettes/sources.html)
#' named in the last column.
#' @seealso [vehicles]
#' @examples
#' library(dplyr)
#'
#' # Add the vehicle to each trim
#' trims |>
#'   filter(id == 48666) |>
#'   left_join(vehicles |> select(id, year, make, model), by = "id")
"trims"
