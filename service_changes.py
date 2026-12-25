"""Reconcile the saved timetable with its fleet budget, without solving the MILP."""

import csv
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def read(name):
    with (ROOT / name).open(encoding="utf-8-sig", newline="") as f:
        yield from csv.DictReader(f)


def services():
    lines = {(r["route_id"], r["direction_id"]): r for r in read("model_inputs/lines.csv")}
    destinations = defaultdict(Counter)
    for row in read("model_inputs/patterns.csv"):
        key = row["route_id"], row["direction_id"]
        destinations[key][row["headsign"]] += int(row["trains"])

    for row in read("results/frequencies.csv"):
        key = row["route"], row["direction_id"]
        line = lines.pop(key)
        old, new = int(row["published_tph"]), int(row["optimized_tph"])
        if old != int(line["published_tph"]) or new - old != int(row["change"]):
            raise ValueError(f"Inconsistent frequency for {key}")
        run = float(line["run_minutes"])
        minutes = run + max(4, 0.1 * run)  # trip_minutes in src/milp.jl
        headsign = destinations[key].most_common(1)[0][0]
        yield key, headsign, old, new, minutes
    if lines:
        raise ValueError(f"Missing results for {list(lines)}")


def main():
    rows = list(services())
    old_cost = sum(old * minutes for _, _, old, _, minutes in rows)
    new_cost = sum(new * minutes for _, _, _, new, minutes in rows)
    if new_cost > old_cost + 1e-6:
        raise ValueError("The base timetable exceeds the published fleet budget")
    print("# Where the train time goes\n")
    print(f"Across {len(rows)} service directions, scheduled trips per hour change from "
          f"**{sum(r[2] for r in rows)} to {sum(r[3] for r in rows)}**. "
          f"Train-minutes change from **{old_cost:,.2f} to {new_cost:,.2f}**. "
          "A short shuttle trip costs fewer train-minutes than a full-length run.\n")
    print("A [trip counts toward the peak hour](../build_service_patterns.py) if its midpoint falls between 8 and 9 AM. Each trip costs its [scheduled run time](../model_inputs/lines.csv) "
          "plus the larger of four minutes or 10% for turnaround. "
          "Destinations show the [most frequent published headsign](../model_inputs/patterns.csv) "
          "for each route and direction. Individual trains may terminate elsewhere.\n")
    print("| Route | Toward | Published / h | Optimized / h | Change / h | Train-minutes added |")
    print("|---|---|---:|---:|---:|---:|")
    for (route, _), dest, old, new, minutes in rows:
        change = new - old
        delta = f"{change:+d}" if change else "0"
        cost = f"{change * minutes:+.1f}" if change else "0.0"
        print(f"| {route} | {dest} | {old} | {new} | {delta} | {cost} |")
    print("\nTotals use unrounded values. Positive changes use more of the fleet budget.\n")
    print("[Project](../README.md) | [Frequencies](frequencies.csv) | "
          "[Fleet constraint](../src/milp.jl) | [Rebuild this table](../service_changes.py)")


if __name__ == "__main__":
    main()
