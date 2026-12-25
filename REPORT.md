# NYC subway service model

[Project overview](README.md) · [All 52 directions](results/service_changes.md) · [Scenarios](results/scenarios.csv)

The December 2026 rebuild compares weekday service from 8 to 9 AM with the published timetable. The [2025 team project](#the-first-version) is preserved separately. The chart shows the changes in each direction under the base fleet budget.

![Change in trains per hour by line](results/frequency_changes.png)

Most of a trip is spent riding. Even a hypothetical service with 1,000 times the published frequencies reduces modeled rider time by only 17.73%. The base case reduces it by 0.45%.

| Minutes per rider | Published | Optimized | Lower by |
| --- | ---: | ---: | ---: |
| Riding | 19.27 | 19.16 | 0.55% |
| Waiting | 3.46 | 3.44 | 0.62% |
| Walking and changing trains | 1.29 | 1.31 | −1.46% |
| **Total (disutility)** | **24.02** | **23.91** | **0.45%** |

The displayed times are rounded independently. Percentage changes use the original values from the [model run](results/summary.csv).

## How it works

1. **Riders choose routes.** 376,349 trips between 424 station complexes are assigned to the timetable. Each rider boards whichever useful train comes first, choosing the set of trains with the shortest expected trip (the "optimal strategies" method of Spiess and Florian, 1989).
2. **The MILP sets frequencies.** For each set of useful trains with combined frequency F, the expected wait is 30/F minutes. Linear constraints approximate this curve. The objective also accounts for crowding and estimates how changes in frequency shift riders between trains.
3. **Repeat.** Riders choose routes again under the new timetable. A new timetable is kept only if total rider time falls after everyone has rerouted, so the reported result includes riders' reactions.

The model measures **disutility** in rider-minutes. It sums riding, waiting, walking and changing trains, plus one extra minute for every minute ridden above the crowding guideline. In the base case nobody rides above it.

The MILP respects four operating constraints. Each trip counts toward the hour containing its [scheduled midpoint](build_service_patterns.py).

- **Fleet.** No more train-minutes than the published timetable, including turnarounds.
- **Track.** At most 30 trains per hour between two consecutive stops, or today's number where that is higher.
- **Minimum service.** A train at least every 10 minutes, or today's service where that is less frequent.
- **Balance.** No line becomes more lopsided between directions than it is today.

## How sure is the result?

| Change to the model | Total rider time | Waiting time |
| --- | ---: | ---: |
| Base case | −0.45% | −0.62% |
| Fractional trains allowed | −0.45% | −0.61% |
| Crowding ignored, or counted triple | −0.45% | −0.62% |
| Waiting counts double | −0.59% | −1.76% |
| Three random starting timetables | −0.45% | −0.62% to −0.76% |
| 10% less train time | +1.01% | +8.08% |
| 5% less train time | +0.22% | +3.65% |
| 5% more train time | −1.00% | −4.07% |
| 10% more train time | −1.42% | −6.59% |

When waiting counts double, both timetables are scored that way. All runs are in [`results/scenarios.csv`](results/scenarios.csv).

**Limits**

- The search shrinks the allowed change after unsuccessful steps and stops at a one-train step or after 60 iterations. Similar outcomes across starts do not establish global optimality.
- Trains are assumed to be evenly spaced and on time, and riders do not avoid crowded trains.
- Track limits apply between consecutive stops, so they miss places where lines merge between different stops.
- Demand is October 2024, while the timetable starts in December 2025.
- The MTA estimates destinations, because riders do not tap out.

## Run it

You need [Julia](https://julialang.org/downloads/) 1.10 or later. Run these commands from the repository root. The model writes to `results/`.

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. run_model.jl        # about 3 minutes, writes results/
julia --project=. test/runtests.jl    # tests
```

This uses the free HiGHS solver. To use Gurobi, add `Gurobi` to the environment, set up a license and run `julia --project=. run_model.jl gurobi`. The results above are from HiGHS.

The inputs are already in `model_inputs/`. Python can rebuild them and the frequency chart.

```bash
pip install -r requirements.txt
python build_service_patterns.py   # timetable: lines, stopping patterns, run times
python download_demand.py          # trips between stations, from data.ny.gov
python plot_results.py             # the chart, after run_model.jl
```

## What is where

| Path | Contents |
| --- | --- |
| `src/network.jl` | Loads the network |
| `src/assignment.jl` | Riders' route choice |
| `src/milp.jl` | The MILP and the loop around it |
| `run_model.jl` | Runs the comparison and the checks |
| `model_inputs/`, `results/` | Inputs and outputs |
| `model.ipynb` | The first version of the model |

### The first version

`model.ipynb` is the original 2025 model, kept as a record. The rebuild addresses five issues with the original estimates.

- It is a linear program with fractional trains, and waiting time is not in its objective.
- It serves four hours of riders with one hour of trains.
- Stations in the same complex each get the whole complex's riders, which raises 1.09 million entries to 1.53 million.
- It allows 310 to 365 riders per car. The MTA guideline is 110 to 175.
- Its "actual" frequencies count every trip that touches 8 to 9 AM anywhere on its route, about twice the real number on many lines.

Scored by the current model, its timetable makes trips 4.8% longer than the published one and uses 12% more train time. Its inputs come from `GTFS_MTA_with_routes.py`, `aggregate_turnstile_data.py`, `map_turnstile_data_to_gtfs_id.py` and `create_nodes_with_ridership_info.py`, run in that order.

## Data

- **Timetable** · [MTA static GTFS](https://www.mta.info/developers), weekday service from December 8, 2025.
- **Trips** · [MTA Subway Origin-Destination Ridership Estimate: 2024](https://data.ny.gov/d/jsu2-fbtj), average October weekday, trips starting from 8 to 9 AM.
- **Crowding guideline** · [MTA peak loading guidelines](https://www.mta.info/document/188436) allow 110 riders per car on numbered lines, 145 on 60-foot cars and 175 on 75-foot cars. Cars per train are in `datasets/line_capacity_guideline.csv`. The team estimated the shuttle train lengths.
- **Stations** · MTA Subway Stations, `39hk-dx4f`.
- **First version only** · MTA Subway Hourly Ridership, October 21, 2024, `wujg-7c2s`. It counts entries, not exits.

## Credits

By [Junji Qu](https://github.com/TheMomaek1) and [aw03](https://github.com/aw03). The original network script builds on [Roland Beck](https://github.com/Data-Monkey)'s GTFS-NetworkX (`GTFStoGraph.py`), which was inspired by [gtfs-gexf](https://github.com/paulgb/gtfs-gexf).
