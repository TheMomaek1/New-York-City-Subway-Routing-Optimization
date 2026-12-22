"""Download morning-peak trips between every pair of station complexes.

Source: MTA Subway Origin-Destination Ridership Estimate, 2024 (data.ny.gov,
jsu2-fbtj). We take trips that start from 8 to 9 AM on weekdays in October 2024
and average the five weekdays. Writes model_inputs/od_8am.csv.
"""
from io import StringIO
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

import pandas as pd

ROOT = Path(__file__).resolve().parent
URL = "https://data.ny.gov/resource/jsu2-fbtj.csv"
PAGE = 50_000
WEEKDAYS = 5

QUERY = {
    "$select": "origin_station_complex_id as origin_complex_id,"
    "destination_station_complex_id as destination_complex_id,"
    "sum(estimated_average_ridership) as riders",
    "$where": "month=10 and hour_of_day=8 and day_of_week not in ('Saturday','Sunday')",
    "$group": "origin_station_complex_id,destination_station_complex_id",
    "$order": "origin_station_complex_id,destination_station_complex_id",
}


def main():
    pages = []
    while not pages or len(pages[-1]) == PAGE:
        query = urlencode({**QUERY, "$limit": PAGE, "$offset": PAGE * len(pages)})
        with urlopen(f"{URL}?{query}", timeout=300) as response:
            pages.append(pd.read_csv(StringIO(response.read().decode())))
    trips = pd.concat(pages)
    trips["riders"] = (trips.riders / WEEKDAYS).round(4)

    served = set(pd.read_csv(ROOT / "model_inputs" / "stops.csv").complex_id)
    in_network = trips.origin_complex_id.isin(served) & trips.destination_complex_id.isin(served)
    between = trips.origin_complex_id != trips.destination_complex_id
    kept = trips[in_network & between & (trips.riders > 0)]
    kept.to_csv(ROOT / "model_inputs" / "od_8am.csv", index=False)
    print(f"{len(kept):,} pairs, {kept.riders.sum():,.0f} riders "
          f"({trips.riders.sum() - kept.riders.sum():,.0f} left out)")


if __name__ == "__main__":
    main()
