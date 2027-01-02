// DashedEllipsePairs.swift
// pdfprobe
//
// The part of `pdfprobe arc-pairs` that reports the ellipses recovered from dashes drawn as short
// solid strokes (`--dashes marked|merged`), against the chords each PDF's reference has along
// them, by coordinates.

import Foundation

#if os(macOS)
    import OCCTSwiftPDF
    import SwiftDXF

    /// One pair's ellipses recovered from dashes, against the reference.
    struct DashedEllipsePair {
        var ellipses: [PDF.DashedEllipse]
        var matches: [PDF.DashedEllipseMatch]

        /// The fields of the per-file line.
        var line: String {
            "\tdashed ellipses \(ellipses.count)"
                + "\tconfirmed \(matches.filter(\.isConfirmed).count)"
        }

        /// One line for each ellipse, for `--detail`.
        var details: [String] {
            zip(ellipses, matches).map { ellipse, match in
                String(
                    format:
                        "    dashed ellipse %@ x%d centre (%.3f, %.3f) axes %.4f %.4f"
                        + " residual %.4f circle %.4f gap %.3f by %@ %@: reference chord ends %d"
                        + " max %.4f median %.4f widest gap %.1f%@",
                    ellipse.strokes[0].id, ellipse.strokes.count, ellipse.center.x,
                    ellipse.center.y, ellipse.semiMajor, ellipse.semiMinor, ellipse.maxResidual,
                    ellipse.circleResidual, ellipse.gap, ellipse.spacing.rawValue,
                    ellipse.lineType, match.ends, match.maxDistance, match.medianDistance,
                    match.widestGapDeg, match.isConfirmed ? "" : " NOT CONFIRMED")
            }
        }
    }

    /// The ellipses recovered from dashes on a page, against `reference`; `nil` where there
    /// are none.
    func dashedEllipsePair(
        _ fitted: PDF.FittedDrawing, reference: DXF.Drawing, placement: PDF.Placement
    ) -> DashedEllipsePair? {
        guard !fitted.dashedEllipses.isEmpty else { return nil }
        return DashedEllipsePair(
            ellipses: fitted.dashedEllipses,
            matches: PDF.compareDashedEllipses(fitted, with: reference, placedBy: placement))
    }

    /// The totals of the ellipses recovered from dashes over every pair; nothing where no
    /// pair has one.
    func printDashedEllipseSummary(_ results: [ArcPairResult]) {
        let pairs = results.compactMap(\.dashedEllipses)
        guard !pairs.isEmpty else { return }
        let ellipses = pairs.flatMap(\.ellipses)
        let matches = pairs.flatMap(\.matches)
        let confirmed = matches.filter(\.isConfirmed)
        var spacing: [String: Int] = [:]
        for ellipse in ellipses { spacing[ellipse.spacing.rawValue, default: 0] += 1 }
        print(
            "all, from dashes: ellipses \(ellipses.count) in \(pairs.count) files from"
                + " \(ellipses.reduce(0) { $0 + $1.strokes.count }) strokes"
                + " (\(spacing.sorted { $0.key < $1.key }.map { "\($0.value) even by \($0.key)" }.joined(separator: ", "))),"
                + " with the reference's chords round them \(confirmed.count),"
                + " not confirmed \(matches.count - confirmed.count)")
        guard !confirmed.isEmpty else { return }
        print(
            String(
                format:
                    "  reference chord ends on a confirmed ellipse: fewest %d, median %d;"
                    + " their distance from it on the paper (mm): median of the medians %.4f,"
                    + " largest %.4f",
                confirmed.map(\.ends).min() ?? 0,
                Int(median(confirmed.map { Double($0.ends) })),
                median(confirmed.map(\.medianDistance)),
                confirmed.map(\.maxDistance).max() ?? 0))
        let ratios = ellipses.map(\.ratio)
        print(
            String(
                format:
                    "  axis ratio %.3f to %.3f, semi-major %.3f to %.3f mm, dashes %d to %d,"
                    + " largest residual %.4f, smallest circle residual %.4f",
                ratios.min() ?? 0, ratios.max() ?? 0, ellipses.map(\.semiMajor).min() ?? 0,
                ellipses.map(\.semiMajor).max() ?? 0, ellipses.map(\.dashes.count).min() ?? 0,
                ellipses.map(\.dashes.count).max() ?? 0, ellipses.map(\.maxResidual).max() ?? 0,
                ellipses.map(\.circleResidual).min() ?? 0))
    }
#endif
