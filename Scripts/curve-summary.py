#!/usr/bin/env python3
"""Summarise the tables of the curve spike: `pdfprobe curve-study` and `pdfprobe arc-misses`.

    curve-summary.py study <study.tsv> [<grid>]
    curve-summary.py runs <misses.tsv>
    curve-summary.py fits <table.tsv>

`study` gives, for arcs of ellipses drawn as curves and as chords on a writer's coordinate grid
(`0.0212` by default, Acrobat Distiller's), the share of placements the circle test takes for a
circle, by sweep and by the ellipse's aspect (1 is a circle), with what the existing recovery takes
for the same placements. `runs` reads the misses table of `arc-misses`: the reference arcs no fit
matched where the page draws 8 or more chords in one piece on the circle, above the writer's noise
floor, measured on their own (the columns `runMax` to `runDup`): which gates of arc recovery they
trip, what the circle test makes of them, and whether the radius's sigma says how far the radius is
from the reference's. The figures in the experiment page (okf/experiments/option-1-spike.md) come
from these. `fits` reads the table of `arc-pairs --noise producer --table` and checks the
`radiusSigma` of each fit that a reference arc confirms against the radius error to that arc.

Standard library only.
"""

import collections
import csv
import statistics
import sys

# The writers' coordinate grids on the paper, in millimetres, and the noise floor in grid steps, as
# in arc-misses-summary.py.
GRID = {"Acrobat PDFWriter": 0.0353, "Acrobat Distiller": 0.0212}
NOISE_STEPS = 20

# The gates of arc recovery for a run of chords (PDF.ArcFitting defaults).
LINE_TOLERANCE = 0.003
MAXIMUM_STEP_RATIO = 1.5
MAXIMUM_LINE_STEP_DEG = 24.0
# The calibrated test: the cubic and quartic terms not significant at 1 per cent (two degrees of
# freedom), or the curvature varying under 5 per cent.
CHI_SQUARE_LIMIT = 9.21
VARIATION_LIMIT = 0.05


def read(path):
    with open(path, newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t"))


def number(text):
    try:
        return float(text)
    except ValueError:
        return float("nan")


def percentile(values, p):
    values = sorted(values)
    if not values:
        return float("nan")
    return values[min(len(values) - 1, int(p * len(values)))]


def study(path, grid="0.0212"):
    rows = read(path)
    sweeps = sorted({r["sweep"] for r in rows}, key=float)
    aspects = sorted({r["aspect"] for r in rows}, key=float, reverse=True)
    print(f"{len(rows)} cells; grid {grid} mm; cells weighted by the placements tested\n")
    for field, what in (
        ("accepted", "taken for a circle by the test (chi square under 9.21, or variation under 5%)"),
        ("legacy", "taken whole for one arc by the existing recovery, floors lowered to 10 degrees"),
    ):
        for drawn in ("curves", "chords"):
            print(f"{drawn}: share {what}")
            print("| sweep | " + " | ".join(f"aspect {a}" for a in aspects) + " |")
            print("|---|" + "---|" * len(aspects))
            for sweep in sweeps:
                cells = []
                for aspect in aspects:
                    sub = [
                        r
                        for r in rows
                        if r["drawn"] == drawn
                        and r["grid"] == grid
                        and r["sweep"] == sweep
                        and r["aspect"] == aspect
                    ]
                    # The legacy share is of all trials; the test's is of those it could run on.
                    weights = [
                        float(r["tested"]) if field == "accepted" else 1.0 for r in sub
                    ]
                    if not sub or sum(weights) == 0:
                        cells.append("n/a")
                        continue
                    total = sum(w * number(r[field]) for w, r in zip(weights, sub))
                    cells.append(f"{100 * total / sum(weights):.0f}%")
                print(f"| {sweep} | " + " | ".join(cells) + " |")
            print()
    if "medVertexZ" in rows[0]:
        print("the fitted radius's error over its sigma, circles (aspect 1), by radius: median/p90")
        print("(the sigma is the vertices' where there are three or more, else all points'; about")
        print("0.67/1.64 where the sigma is right)")
        radii = sorted({r["radius"] for r in rows}, key=float)
        for drawn in ("curves", "chords"):
            print(f"\n{drawn}")
            print("| sweep | " + " | ".join(f"radius {x}" for x in radii) + " |")
            print("|---|" + "---|" * len(radii))
            for sweep in sweeps:
                cells = []
                for radius in radii:
                    sub = [
                        r
                        for r in rows
                        if r["drawn"] == drawn
                        and r["grid"] == grid
                        and r["sweep"] == sweep
                        and r["aspect"] == "1.00"
                        and r["radius"] == radius
                    ]
                    if not sub or sub[0]["medZ"] == "nan":
                        cells.append("n/a")
                        continue
                    r = sub[0]
                    vertex = r["medVertexZ"] != "nan"
                    med = r["medVertexZ"] if vertex else r["medZ"]
                    p90 = r["p90VertexZ"] if vertex else r["p90Z"]
                    cells.append(f"{float(med):.2f}/{float(p90):.2f}")
                print(f"| {sweep} | " + " | ".join(cells) + " |")
        print()
    print("median standard error of the radius over the radius, circles, curves, by radius")
    for radius in sorted({r["radius"] for r in rows}, key=float):
        sub = [
            r
            for r in rows
            if r["drawn"] == "curves" and r["grid"] == grid and r["aspect"] == "1.00"
            and r["radius"] == radius
        ]
        text = ", ".join(
            f"{r['sweep']} deg {100 * number(r['medRadiusSigma']):.2f}%" for r in sub
        )
        print(f"  radius {radius} mm: {text}")


def above_floor(row):
    return float(row["radius"]) >= NOISE_STEPS * GRID.get(row["producer"], 0.0)


def chord_run(row):
    """The reference arcs the page draws as 8 or more chords in one piece on the circle."""
    return (
        float(row["support"]) >= 0.5
        and float(row["covered"]) >= 0.8
        and int(row["lines"]) > 0
        and int(row["curves"]) == 0
        and int(row["run"]) >= 8
    )


def runs(path):
    table = read(path)
    population = [r for r in table if chord_run(r) and above_floor(r)]
    measured = [r for r in population if r["runMax"] != ""]
    unmeasured = [r for r in population if r["runMax"] == ""]
    print(f"{len(table)} unmatched reference circles and arcs")
    print(
        f"{len(population)} with 8 or more chords in one piece on the circle, above the noise floor"
    )
    print(f"  {len(measured)} measured, {len(unmeasured)} with no stats")
    if "runDup" in table[0]:
        dup = sum(1 for r in measured if int(r["runDup"] or 0) > 0)
        print(f"  of the measured, {dup} had a repeated vertex taken out")
    by = collections.Counter(r["producer"] for r in unmeasured)
    if by:
        print("  no stats, by producer: " + ", ".join(f"{k} {v}" for k, v in by.most_common(6)))
    if not measured:
        return
    n = len(measured)

    def share(test):
        return sum(1 for r in measured if test(r))

    print(f"\ngates of arc recovery, over the {n} measured:")
    print(f"  residual over {LINE_TOLERANCE} mm: {share(lambda r: number(r['runMax']) > LINE_TOLERANCE)}"
          f" ({100 * share(lambda r: number(r['runMax']) > LINE_TOLERANCE) / n:.1f}%)")
    print(f"  step ratio over {MAXIMUM_STEP_RATIO}: {share(lambda r: number(r['runStep']) > MAXIMUM_STEP_RATIO)}"
          f" ({100 * share(lambda r: number(r['runStep']) > MAXIMUM_STEP_RATIO) / n:.1f}%)")
    print(f"  a chord over {MAXIMUM_LINE_STEP_DEG} degrees: {share(lambda r: number(r['runMaxStep']) > MAXIMUM_LINE_STEP_DEG)}")
    every = share(
        lambda r: number(r["runMax"]) > LINE_TOLERANCE
        and number(r["runStep"]) > MAXIMUM_STEP_RATIO
    )
    print(f"  both: {every} ({100 * every / n:.1f}%)")
    none = share(
        lambda r: number(r["runMax"]) <= LINE_TOLERANCE
        and number(r["runStep"]) <= MAXIMUM_STEP_RATIO
        and number(r["runMaxStep"]) <= MAXIMUM_LINE_STEP_DEG
    )
    print(f"  none: {none}")

    def accepted(r):
        chi = number(r["runChi"])
        variation = number(r["runVar"])
        return chi < CHI_SQUARE_LIMIT or variation < VARIATION_LIMIT

    tested = [r for r in measured if r["runChi"] != "" and number(r["runChi"]) == number(r["runChi"])]
    took = sum(1 for r in tested if accepted(r))
    print(f"\ncircle test over the {len(tested)} it ran on:")
    print(f"  taken for a circle: {took} ({100 * took / len(tested):.1f}%)")
    print(
        f"  chi square under {CHI_SQUARE_LIMIT}: {sum(1 for r in tested if number(r['runChi']) < CHI_SQUARE_LIMIT)}"
        f", variation under {VARIATION_LIMIT}: {sum(1 for r in tested if number(r['runVar']) < VARIATION_LIMIT)}"
    )
    print(f"  median variation {statistics.median(number(r['runVar']) for r in tested):.4f}")

    print("\nthe radius's sigma against the reference's radius (|error| / sigma), by sigma, mm:")
    bands = [(0.0, 0.003), (0.003, 0.01), (0.01, 0.03), (0.03, 0.1), (0.1, 1e9)]
    for low, high in bands:
        sub = [
            abs(number(r["runRadErr"])) / number(r["runRadSigma"])
            for r in tested
            if low <= number(r["runRadSigma"]) < high and number(r["runRadSigma"]) > 0
        ]
        if not sub:
            continue
        label = f"{low:g} to {high:g}" if high < 1e9 else f"{low:g} and over"
        print(
            f"  sigma {label:>12}: {len(sub):5} rows, median {statistics.median(sub):6.2f},"
            f" p90 {percentile(sub, 0.90):7.2f}, p99 {percentile(sub, 0.99):8.2f}"
        )


def fits(path):
    table = read(path)
    matched = [r for r in table if r["matched"] == "1" and r["radiusError"] != ""]
    withsigma = [r for r in matched if r["radiusSigma"] != ""]
    print(f"{len(table)} fits, {len(matched)} matched, {len(withsigma)} matched with a radiusSigma")
    for kind in ("curves", "lines", "mixed"):
        print(f"\narcs and circles from {kind}")
        sub = [r for r in withsigma if r["input"] == kind]
        if not sub:
            print("  none")
            continue
        edges = [(0, 1e-3), (1e-3, 3e-3), (3e-3, 1e-2), (1e-2, 3e-2), (3e-2, 1e-1), (1e-1, 1e9)]
        for low, high in edges:
            z = [
                abs(number(r["radiusError"])) / number(r["radiusSigma"])
                for r in sub
                if low <= number(r["radiusSigma"]) < high and number(r["radiusSigma"]) > 0
            ]
            if not z:
                continue
            label = f"{low:g} to {high:g}" if high < 1e9 else f"{low:g} and over"
            print(
                f"  sigma {label:>12} mm: {len(z):6} fits, median {statistics.median(z):6.2f},"
                f" p90 {percentile(z, 0.90):7.2f}, p99 {percentile(z, 0.99):8.2f}"
            )
    print("\nby producer, sigma 0.01 mm and over (median, p90 of |error| / sigma)")
    for producer in sorted({r["producer"] for r in withsigma}):
        z = [
            abs(number(r["radiusError"])) / number(r["radiusSigma"])
            for r in withsigma
            if r["producer"] == producer and number(r["radiusSigma"]) >= 0.01
        ]
        if z:
            print(
                f"  {producer:32} {len(z):6} fits, median {statistics.median(z):6.2f},"
                f" p90 {percentile(z, 0.90):7.2f}"
            )


def main(argv):
    if len(argv) in (3, 4) and argv[1] == "study":
        study(argv[2], argv[3] if len(argv) == 4 else "0.0212")
    elif len(argv) == 3 and argv[1] == "runs":
        runs(argv[2])
    elif len(argv) == 3 and argv[1] == "fits":
        fits(argv[2])
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
