# Where the train time goes

Across 52 service directions, scheduled trips per hour change from **542 to 565**. Train-minutes change from **34,539.24 to 34,538.64**. A short shuttle trip costs fewer train-minutes than a full-length run.

A [trip counts toward the peak hour](../build_service_patterns.py) if its midpoint falls between 8 and 9 AM. Each trip costs its [scheduled run time](../model_inputs/lines.csv) plus the larger of four minutes or 10% for turnaround. Destinations show the [most frequent published headsign](../model_inputs/patterns.csv) for each route and direction. Individual trains may terminate elsewhere.

| Route | Toward | Published / h | Optimized / h | Change / h | Train-minutes added |
|---|---|---:|---:|---:|---:|
| 1 | Van Cortlandt Park-242 St | 14 | 15 | +1 | +55.3 |
| 1 | South Ferry | 17 | 18 | +1 | +62.4 |
| 2 | Wakefield-241 St | 9 | 7 | -2 | -212.3 |
| 2 | Flatbush Av-Brooklyn College | 11 | 9 | -2 | -229.3 |
| 3 | Harlem-148 St | 7 | 8 | +1 | +76.5 |
| 3 | New Lots Av | 11 | 10 | -1 | -75.2 |
| 4 | Woodlawn | 12 | 14 | +2 | +144.7 |
| 4 | Crown Hts-Utica Av | 13 | 13 | 0 | 0.0 |
| 5 | Eastchester-Dyre Av | 9 | 8 | -1 | -95.2 |
| 5 | Flatbush Av-Brooklyn College | 15 | 10 | -5 | -469.1 |
| 6 | Pelham Bay Park | 16 | 20 | +4 | +229.5 |
| 6 | Brooklyn Bridge-City Hall | 8 | 11 | +3 | +178.2 |
| 6X | Brooklyn Bridge-City Hall | 10 | 11 | +1 | +66.0 |
| 7 | Flushing-Main St | 26 | 23 | -3 | -123.9 |
| 7 | 34 St-Hudson Yards | 13 | 15 | +2 | +87.1 |
| 7X | 34 St-Hudson Yards | 14 | 9 | -5 | -207.5 |
| A | Inwood-207 St | 15 | 16 | +1 | +99.2 |
| A | Ozone Park-Lefferts Blvd | 9 | 11 | +2 | +189.1 |
| B | Bedford Park Blvd | 10 | 8 | -2 | -180.0 |
| B | Brighton Beach | 6 | 9 | +3 | +277.2 |
| C | 168 St | 7 | 7 | 0 | 0.0 |
| C | Euclid Av | 6 | 6 | 0 | 0.0 |
| D | Norwood-205 St | 9 | 8 | -1 | -103.4 |
| D | Coney Island-Stillwell Av | 8 | 8 | 0 | 0.0 |
| E | Jamaica Center-Parsons/Archer | 14 | 13 | -1 | -54.4 |
| E | World Trade Center | 14 | 13 | -1 | -52.7 |
| F | Jamaica-179 St | 11 | 6 | -5 | -503.0 |
| F | Coney Island-Stillwell Av | 15 | 13 | -2 | -200.2 |
| FS | Franklin Av | 6 | 7 | +1 | +11.0 |
| FS | Prospect Park | 6 | 7 | +1 | +10.5 |
| FX | Jamaica-179 St | 1 | 8 | +7 | +666.1 |
| G | Court Sq | 8 | 12 | +4 | +158.0 |
| G | Church Av | 8 | 12 | +4 | +161.0 |
| GS | Times Sq-42 St | 18 | 26 | +8 | +44.0 |
| GS | Grand Central-42 St | 18 | 26 | +8 | +44.0 |
| H | Broad Channel | 4 | 4 | 0 | 0.0 |
| H | Rockaway Park-Beach 116 St | 4 | 4 | 0 | 0.0 |
| J | Jamaica Center-Parsons/Archer | 10 | 10 | 0 | 0.0 |
| J | Broad St | 7 | 6 | -1 | -54.6 |
| L | 8 Av | 20 | 20 | 0 | 0.0 |
| L | Canarsie-Rockaway Pkwy | 18 | 18 | 0 | 0.0 |
| M | Forest Hills-71 Av | 8 | 9 | +1 | +78.9 |
| M | Middle Village-Metropolitan Av | 9 | 8 | -1 | -80.8 |
| N | Astoria-Ditmars Blvd | 9 | 8 | -1 | -82.0 |
| N | Coney Island-Stillwell Av | 6 | 7 | +1 | +81.4 |
| Q | 96 St | 9 | 10 | +1 | +71.0 |
| Q | Coney Island-Stillwell Av | 9 | 10 | +1 | +70.4 |
| R | Forest Hills-71 Av | 9 | 9 | 0 | 0.0 |
| R | Bay Ridge-95 St | 10 | 8 | -2 | -191.5 |
| W | Astoria-Ditmars Blvd | 6 | 6 | 0 | 0.0 |
| W | Whitehall St-South Ferry | 6 | 6 | 0 | 0.0 |
| Z | Broad St | 4 | 5 | +1 | +53.4 |

Totals use unrounded values. Positive changes use more of the fleet budget.

[Project](../README.md) | [Frequencies](frequencies.csv) | [Fleet constraint](../src/milp.jl) | [Rebuild this table](../service_changes.py)
