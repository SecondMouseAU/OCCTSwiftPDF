// DashedArcPairs.swift
// pdfprobe
//
// The part of `pdfprobe arc-pairs` that reports the circles and arcs recovered from dashes drawn
// as short solid strokes (`--dashes marked|merged`), against the circles and arcs of each PDF's
// reference, by coordinates.

import Foundation

#if os(macOS)
    import OCCTSwiftPDF
    import SwiftDXF

    /// One pair's circles and arcs recovered from dashes, against the reference's.
    struct DashedArcPair {
        var arcs: [PDF.DashedArc]
        var comparison: PDF.ArcComparison

        /// The matches whose shape and ends agree as well: a circle on a reference circle, or
        /// an arc on a reference arc with both ends within the comparison's bound of its ends.
        var agreeing: [PDF.ArcMatch] {
            comparison.matches.filter { match in
                let whole = arcs[match.fit].shape == .circle
                guard whole == match.referenceIsCircle else { return false }
                return whole || (match.endpointError ?? .infinity) <= comparison.bound
            }
        }

        /// The fields of the per-file line.
        var line: String {
            "\tdashed circles+arcs \(arcs.count)\tmatched \(comparison.matches.count)"
                + "\tin shape and ends \(agreeing.count)"
                + "\tpoint markers \(comparison.pointMarkers.count)"
                + "\tunmatched \(comparison.unmatchedFits.count)"
        }

        /// One row for each circle or arc, for `--dashed-table`.
        func rows(file: String, producer: String, scale: Double) -> [String] {
            var byArc: [Int: PDF.ArcMatch] = [:]
            for match in comparison.matches { byArc[match.fit] = match }
            return arcs.enumerated().map { position, arc in
                let match = byArc[position]
                let fields: [String] = [
                    file, producer, arc.strokes[0].id, arc.shape.rawValue,
                    "\(arc.strokes.count)", "\(arc.radius)", "\(arc.sweepDeg)",
                    "\(arc.maxResidual)", "\(arc.gap)", "\(arc.dashes.max() ?? 0)",
                    arc.lineType, match == nil ? "0" : "1",
                    match.map { $0.referenceIsCircle ? "circle" : "arc" } ?? "",
                    match.map { "\($0.radiusError)" } ?? "",
                    match.map { "\($0.centreError)" } ?? "",
                    match?.endpointError.map { "\($0)" } ?? "",
                    "\(comparison.support[position])",
                    comparison.pointMarkers.contains(position) ? "1" : "0", "\(scale)",
                    "\(arc.center.x)", "\(arc.center.y)",
                    "\(arc.radiusSigma)",
                ]
                return fields.joined(separator: "\t")
            }
        }

        static let tableHead =
            "file\tproducer\tid\tshape\tstrokes\tradius\tsweep\tmax\tgap\tlongest\tlineType"
            + "\tmatched\treference\tradiusError\tcentreError\tendpointError\tsupport\tmarker"
            + "\tscale\tx\ty\tradiusSigma"
    }

    /// The circles and arcs recovered from dashes on a page, against `reference`; `nil` where
    /// there are none.
    func dashedArcPair(
        _ fitted: PDF.FittedDrawing, reference: DXF.Drawing, placement: PDF.Placement,
        bound: Double, onCircle: Double = PDF.onCircleTolerance
    ) -> DashedArcPair? {
        guard !fitted.dashedArcs.isEmpty else { return nil }
        return DashedArcPair(
            arcs: fitted.dashedArcs,
            comparison: PDF.compareDashedArcs(
                fitted, with: reference, placedBy: placement, within: bound, onCircle: onCircle))
    }

    /// The totals of the circles and arcs recovered from dashes over every pair; nothing where
    /// no pair has one.
    func printDashedArcSummary(_ results: [ArcPairResult]) {
        func block(_ title: String, _ list: [ArcPairResult]) {
            let pairs = list.compactMap(\.dashed)
            guard !pairs.isEmpty else { return }
            let arcs = pairs.reduce(0) { $0 + $1.arcs.count }
            let circles = pairs.reduce(0) { $0 + $1.arcs.filter { $0.shape == .circle }.count }
            let strokes = pairs.reduce(0) { $0 + $1.arcs.reduce(0) { $0 + $1.strokes.count } }
            let matches = pairs.flatMap { pair in pair.comparison.matches.map { (pair, $0) } }
            let agreeing = pairs.reduce(0) { $0 + $1.agreeing.count }
            let markers = pairs.reduce(0) { $0 + $1.comparison.pointMarkers.count }
            let unmatched = pairs.reduce(0) { $0 + $1.comparison.unmatchedFits.count }
            // What neither the fits nor the dashed circles and arcs matched.
            let missed = list.reduce(0) { sum, result in
                guard let dashed = result.dashed else {
                    return sum + result.comparison.unmatchedReference.count
                }
                let found = Set(dashed.comparison.matches.flatMap(\.references))
                return sum
                    + result.comparison.unmatchedReference.filter { !found.contains($0.index) }
                    .count
            }
            print(
                "\(title), from dashes: circles+arcs \(arcs) (\(circles) circles) from"
                    + " \(strokes) strokes, matched \(matches.count), in shape and ends"
                    + " \(agreeing), circles on a reference point \(markers),"
                    + " unmatched \(unmatched)")
            print("  reference circles+arcs with no fit and none from dashes \(missed)")
            func spread(_ label: String, _ values: [Double]) {
                print(
                    String(
                        format: "  %@ on the paper (mm): median %.4f p90 %.4f max %.4f", label,
                        median(values), percentile(values, 0.9), values.max() ?? 0))
            }
            spread("radius error", matches.map { abs($0.1.radiusError) })
            spread("centre error", matches.map { $0.1.centreError })
            spread("end error of an arc on an arc", matches.compactMap { $0.1.endpointError })
            var shapes: [String: Int] = [:]
            for (pair, match) in matches {
                let mine = pair.arcs[match.fit].shape.rawValue
                shapes["\(mine) on \(match.referenceIsCircle ? "circle" : "arc")", default: 0] += 1
            }
            print(
                "  "
                    + shapes.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }
                    .joined(separator: ", "))
        }
        block("all", results)
        for (producer, list) in Dictionary(grouping: results, by: \.producer).sorted(by: {
            $0.key < $1.key
        }) {
            block(producer, list)
        }
    }
#endif
