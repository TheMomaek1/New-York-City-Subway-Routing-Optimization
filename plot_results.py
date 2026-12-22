"""Draw results/frequency_changes.png from results/frequencies.csv."""
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

RESULTS = Path(__file__).resolve().parent / "results"
MORE, FEWER, INK, MUTED, GRID = "#257de0", "#ec4647", "#191919", "#666666", "#e7e7e7"
SHUTTLES = {"GS": "42 St shuttle", "FS": "Franklin Av shuttle", "H": "Rockaway shuttle"}

table = pd.read_csv(RESULTS / "frequencies.csv", dtype={"route": str})
lines = table.groupby("route")[["published_tph", "optimized_tph", "change"]].sum()
lines = lines[lines.change != 0].sort_values(["change", "published_tph"])
unchanged = sorted(set(table.route) - set(lines.index))

plt.rcParams["font.family"] = "DejaVu Sans"
fig, ax = plt.subplots(figsize=(8, 0.33 * len(lines) + 1.7), dpi=160)
ax.barh(range(len(lines)), lines.change, height=0.62,
        color=[MORE if c > 0 else FEWER for c in lines.change])
for y, row in enumerate(lines.itertuples()):
    side = 1 if row.change > 0 else -1
    ax.annotate(f"{row.published_tph} → {row.optimized_tph}", (row.change, y),
                xytext=(5 * side, 0), textcoords="offset points", va="center",
                ha="left" if side > 0 else "right", fontsize=8.5, color=INK)
ax.set_yticks(range(len(lines)), [SHUTTLES.get(r, r) for r in lines.index], fontsize=9.5, color=INK)
ax.axvline(0, color=MUTED, linewidth=0.8)
ax.margins(x=0.14)
ax.grid(axis="x", color=GRID, linewidth=0.8)
ax.set_axisbelow(True)
ax.tick_params(length=0)
ax.tick_params(axis="x", colors=MUTED, labelsize=9)
ax.spines[:].set_visible(False)
ax.set_xlabel("Change in trains per hour, both directions combined", color=MUTED, fontsize=9.5)
fig.suptitle("Where the model adds and removes trains, weekdays 8 to 9 AM", x=0.02, ha="left",
             fontsize=12.5, color=INK, fontweight="bold")
names = ", ".join(SHUTTLES.get(r, r) for r in unchanged)
fig.text(0.02, 0.012, f"Labels show published → optimized. No net change: {names}.", fontsize=8.5, color=MUTED)
fig.tight_layout(rect=(0, 0.025, 1, 0.99))
fig.savefig(RESULTS / "frequency_changes.png")
