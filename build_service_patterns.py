"""Turn the published weekday timetable into the model's service inputs.

A trip belongs to the peak hour if the midpoint of its run falls inside it, so
every train is counted exactly once. Trips of one route and direction that make
the same stops form a "pattern" (for example, the A to Lefferts Blvd and the A
to Far Rockaway are two patterns of one line).

Writes to model_inputs/:
  lines.csv          one row per route and direction, with published trains/hour
  patterns.csv       one row per stopping pattern, with its share of the line
  pattern_stops.csv  the stops of each pattern and the scheduled minutes between them
  stops.csv          stations, with their complex and the minutes to change trains there
  transfers.csv      walking links between stations, in minutes
"""
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "datasets"
OUT = ROOT / "model_inputs"

HOUR_START = 8 * 60  # 8 AM, in minutes after midnight
HOUR_END = 9 * 60
DEFAULT_CHANGE_MINUTES = 3  # for the few stations missing from transfers.txt
EXCLUDED_ROUTES = {"SI"}  # Staten Island Railway is not connected to the subway


def to_minutes(times):
    h, m, s = (times.str.split(":", expand=True).astype(int)[i] for i in range(3))
    return h * 60 + m + s / 60


def main():
    OUT.mkdir(exist_ok=True)
    trips = pd.read_csv(DATA / "trips.txt", dtype=str)
    trips = trips[(trips.service_id == "Weekday") & ~trips.route_id.isin(EXCLUDED_ROUTES)]
    stops = pd.read_csv(DATA / "stops.txt", dtype=str)
    parent = stops.set_index("stop_id").parent_station.fillna("")
    parent = parent.where(parent != "", parent.index)

    times = pd.read_csv(DATA / "stop_times.txt", dtype=str)
    times = times[times.trip_id.isin(trips.trip_id)].copy()
    times["stop_sequence"] = times.stop_sequence.astype(int)
    times["minute"] = to_minutes(times.arrival_time)
    times["station"] = times.stop_id.map(parent)
    times = times.sort_values(["trip_id", "stop_sequence"])

    span = times.groupby("trip_id").minute.agg(["first", "last"])
    midpoint = span.mean(axis=1)
    peak = midpoint[(midpoint >= HOUR_START) & (midpoint < HOUR_END)].index
    times = times[times.trip_id.isin(peak)].copy()
    times["to_next"] = times.groupby("trip_id").minute.shift(-1) - times.minute

    trips = trips[trips.trip_id.isin(peak)].set_index("trip_id")
    trips["sequence"] = times.groupby("trip_id").station.agg(">".join)
    keys = ["route_id", "direction_id", "sequence"]
    trips["pattern"] = trips.groupby(keys).ngroup() + 1

    times["pattern"] = times.trip_id.map(trips.pattern)
    times["position"] = times.groupby("trip_id").cumcount() + 1
    pattern_stops = (
        times.groupby(["pattern", "position"])
        .agg(stop_id=("station", "first"), minutes_to_next=("to_next", "median"))
        .reset_index()
    )
    run = pattern_stops.groupby("pattern").minutes_to_next.sum()

    patterns = trips.groupby("pattern").agg(
        route_id=("route_id", "first"),
        direction_id=("direction_id", "first"),
        headsign=("trip_headsign", "first"),
        trains=("sequence", "size"),
    )
    patterns["run_minutes"] = run
    line = patterns.groupby(["route_id", "direction_id"])
    patterns["share"] = patterns.trains / line.trains.transform("sum")

    lines = line.apply(
        lambda g: pd.Series(
            {
                "published_tph": int(g.trains.sum()),
                "run_minutes": round((g.run_minutes * g.share).sum(), 2),
            }
        ),
        include_groups=False,
    ).reset_index()
    lines["published_tph"] = lines.published_tph.astype(int)

    stations = pd.read_csv(DATA / "MTA_Subway_Stations_20251204.csv", dtype=str)
    served = set(pattern_stops.stop_id)
    all_stops = stations.rename(
        columns={"GTFS Stop ID": "stop_id", "Complex ID": "complex_id", "Stop Name": "name"}
    )[["stop_id", "complex_id", "name"]]
    all_stops = all_stops[all_stops.stop_id.isin(served)]
    missing = served - set(all_stops.stop_id)
    if missing:
        raise ValueError(f"Stations without a complex ID: {sorted(missing)}")

    transfers = pd.read_csv(DATA / "transfers.txt", dtype=str)
    same_station = transfers[transfers.from_stop_id == transfers.to_stop_id]
    change = same_station.set_index("from_stop_id").min_transfer_time.astype(float) / 60
    # The MTA lists 3 minutes at most stations and 0 where the change is across the platform.
    all_stops["change_minutes"] = all_stops.stop_id.map(change).fillna(DEFAULT_CHANGE_MINUTES)
    transfers["from_stop_id"] = transfers.from_stop_id.map(parent)
    transfers["to_stop_id"] = transfers.to_stop_id.map(parent)
    transfers = transfers[
        (transfers.from_stop_id != transfers.to_stop_id)
        & transfers.from_stop_id.isin(served)
        & transfers.to_stop_id.isin(served)
    ]
    transfers["walk_minutes"] = transfers.min_transfer_time.astype(float) / 60

    lines.to_csv(OUT / "lines.csv", index=False)
    patterns.reset_index().round(5).to_csv(OUT / "patterns.csv", index=False)
    pattern_stops.round(3).to_csv(OUT / "pattern_stops.csv", index=False)
    all_stops.to_csv(OUT / "stops.csv", index=False)
    transfers[["from_stop_id", "to_stop_id", "walk_minutes"]].drop_duplicates().to_csv(
        OUT / "transfers.csv", index=False
    )
    print(f"{len(peak)} trains, {len(lines)} line directions, {len(patterns)} patterns")


if __name__ == "__main__":
    main()
