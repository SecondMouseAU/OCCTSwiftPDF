// DashedStrokesPairs.swift
// pdfprobe
//
// The part of `pdfprobe arc-pairs` that reports the runs of dashes that were given a line type
// and no shape (`--dashes marked|merged`): the circular arcs refused where an ellipse fits
// markedly better.

import Foundation

#if os(macOS)
    import OCCTSwiftPDF

    /// The field of the per-file line for the runs of dashes with no shape; nothing where the
    /// page has none.
    func dashedStrokesLine(_ runs: [PDF.DashedStrokes]) -> String {
        runs.isEmpty ? "" : "\tdashes with no shape \(runs.count)"
    }

    /// One line for each run of dashes with no shape, for `--detail`.
    func dashedStrokesDetails(_ runs: [PDF.DashedStrokes]) -> [String] {
        runs.map { run in
            String(
                format:
                    "    dashes with no shape %@ x%d entities %d..<%d %@: circle refused centre"
                    + " (%.3f, %.3f) radius %.4f residual %.4f gap %.3f %@",
                run.strokes[0].id, run.strokes.count, run.entities.lowerBound,
                run.entities.upperBound, run.reason.rawValue, run.circleCenter.x,
                run.circleCenter.y, run.circleRadius, run.circleResidual, run.gap, run.lineType)
        }
    }

    /// The total of the runs of dashes with no shape over every pair; nothing where no pair
    /// has one.
    func printDashedStrokesSummary(_ results: [ArcPairResult]) {
        let files = results.filter { !$0.dashedStrokes.isEmpty }
        guard !files.isEmpty else { return }
        let runs = files.flatMap(\.dashedStrokes)
        print(
            "all, from dashes: runs with a line type and no shape \(runs.count) in"
                + " \(files.count) files from \(runs.reduce(0) { $0 + $1.strokes.count }) strokes"
                + " (a circle refused, an ellipse fitting better)")
    }
#endif
