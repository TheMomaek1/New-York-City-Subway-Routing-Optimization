# NYC subway frequency optimization

How much time could riders save if the MTA changed how often each line runs while keeping the same train-time budget?

For the weekday **8–9 AM** rush, a Julia model reallocates service across 52 directions and cuts modeled trip time by **0.45%**. That works out to about **6.5 seconds per trip** or **680 rider-hours** across 376,349 estimated trips.

[Explore all 52 directions](results/service_changes.md) · [Compare scenarios](results/scenarios.csv) · [Read the technical report](REPORT.md)

[![A 10% cut in train-minutes increases modeled waiting time by 8.08% and total rider time by 1.01%.](results/fleet_budget.png)](results/scenarios.csv)

## How 23 more train trips fit the budget

A trip on the 42nd Street Shuttle takes 1.5 minutes plus a four-minute turnaround in the model. Adding eight trips in each direction costs **88 train-minutes** in total. A single F local toward Jamaica costs about **101 train-minutes**. Shifting service across routes takes the system from 542 to 565 train trips per hour while staying just under the original budget.

That flexibility has a cost. Riders spend less time on trains and platforms, but slightly more time walking and transferring. The [time breakdown](results/summary.csv) captures all three.

## How the model works

1. [Assign trips](src/assignment.jl) to routes using MTA demand estimates and scheduled service. Riders can board the first useful train when multiple lines serve a trip.
2. [Optimize frequencies](src/milp.jl) with a mixed-integer linear program in **JuMP and HiGHS**. It enforces fleet, track, minimum service and directional balance constraints.
3. Reassign riders after each proposal. In the base case, keep a change only when it improves the network-wide result after rerouting.

The model assumes evenly spaced trains and combines October 2024 demand with a December 2025 timetable. The result estimates potential savings under those assumptions. It does not establish a global optimum or predict actual service reliability.

## Check the numbers

Run `python service_changes.py` from the repository root with Python 3.10+ to rebuild the route table and check the fleet budget. It uses the saved CSVs and the standard library. The [Julia setup and tests](REPORT.md#run-it) cover the full optimization.

By [Junji Qu](https://github.com/TheMomaek1) and [aw03](https://github.com/aw03). The [original 2025 notebook](model.ipynb) documents the team project. Results above use the December 2026 rebuild.
