// ArcMatchQuality.swift
// pdfprobe
//
// `pdfprobe arc-pairs`: what lets a reader of the report see a doubtful match. "Matched" asks that
// a fit be on the circle of a reference within 0.2 mm, which a polygon drawn round a small circle
// is (issue 115) and which says little of a fit no wider than that (issue 121). The columns here
// are added at the end of the table of `--table`, after those it had, so a reader of the earlier
// columns by position still reads them. Nothing here changes which fits are matched.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF

    /// The columns `arc-pairs --table` has after `grid`, and the lines of the summary on them.
    enum ArcMatchQuality {
        /// The names of the columns, each after a tab.
        static let head =
            "\tradiusRatio\tsharing\tsides\tsideShare\twidth\treference\tcentreX\tcentreY"
            + "\talong\tdoubt"

        /// The radius of a matched fit is doubtful where it is over this many times its
        /// reference's, or under one part in this many: the bound of issue 121.
        static let ratioBound = 2.0

        /// A matched fit is not along its reference where under this share of it is
        /// (`PDF.ArcMatch.along`).
        static let leastAlong = 0.5

        /// The widths, in millimetres on the paper, the summary counts the radius ratio by:
        /// up to the on-circle tolerance's half, the tolerance, twice it and 1 mm, and wider.
        static let widths = [0.1, 0.2, 0.4, 1.0]

        /// The doubts about one fit, as the letters of the `doubt` column: `s` where a matched
        /// fit shares a stretch of its reference with another fit, `r` where its radius is past
        /// ``ratioBound``, `a` where under ``leastAlong`` of it is along its reference, and `p`
        /// where a fit from chords, matched or not, has a polygon of the reference on it.
        static func doubts(match: PDF.ArcMatch?, sides: PDF.ReferenceSides?) -> String {
            var letters = ""
            if let match {
                if match.sharing > 0 { letters += "s" }
                if match.radiusRatio > ratioBound || match.radiusRatio < 1 / ratioBound {
                    letters += "r"
                }
                if match.along < leastAlong { letters += "a" }
            }
            if sides?.isPolygon == true { letters += "p" }
            return letters
        }

        /// The fields of one fit, in the order of ``head``: those of a match are empty for a fit
        /// with none, and the two of the sides for a fit that did not come from chords.
        static func fields(
            _ fit: PDF.ArcFit, match: PDF.ArcMatch?, sides: PDF.ReferenceSides?
        ) -> [String] {
            let asked = fit.input == .lines ? sides : nil
            return [
                match.map { "\($0.radiusRatio)" } ?? "", match.map { "\($0.sharing)" } ?? "",
                asked.map { "\($0.count)" } ?? "", asked.map { "\($0.share)" } ?? "",
                "\(fit.width)", match.map { "\($0.reference)" } ?? "", "\(fit.center.x)",
                "\(fit.center.y)", match.map { "\($0.along)" } ?? "",
                doubts(match: match, sides: asked),
            ]
        }

        /// What `--detail` adds to the line of a match.
        static func detail(_ match: PDF.ArcMatch, sides: PDF.ReferenceSides?) -> String {
            let found = doubts(match: match, sides: sides)
            return String(
                format: " ratio %.3f along %.2f sharing %d%@", match.radiusRatio, match.along,
                match.sharing, found.isEmpty ? "" : " doubt " + found)
        }

        /// The lines of the summary for the pairs `list`: the matched fits that are doubtful by
        /// each flag, the fits from chords on a polygon of the reference, and the radius ratio
        /// by the width of the fit.
        static func summary(_ list: [ArcPairResult]) -> [String] {
            var sharing = 0
            var radius = 0
            var along = 0
            var any = 0
            var polygons = (matched: 0, unmatched: 0)
            var ratios: [[Double]] = Array(repeating: [], count: widths.count + 1)
            for result in list {
                let sides = result.comparison.sides
                var matched = Set<Int>()
                for match in result.matches {
                    matched.insert(match.fit)
                    let fit = result.fits[match.fit]
                    let side = sides.indices.contains(match.fit) ? sides[match.fit] : nil
                    let found = doubts(match: match, sides: side)
                    if found.contains("s") { sharing += 1 }
                    if found.contains("r") { radius += 1 }
                    if found.contains("a") { along += 1 }
                    if found.contains("p") { polygons.matched += 1 }
                    if !found.isEmpty { any += 1 }
                    ratios[widths.firstIndex { fit.width <= $0 } ?? widths.count].append(
                        match.radiusRatio)
                }
                for (position, side) in sides.enumerated()
                where side.isPolygon && !matched.contains(position) {
                    polygons.unmatched += 1
                }
            }
            var lines = [
                "  doubtful among the matched: \(any) (sharing a stretch of their reference with "
                    + "another fit \(sharing); under half along their reference \(along); a radius "
                    + "over twice or under half the reference's \(radius); from chords on a polygon "
                    + "of the reference \(polygons.matched)); unmatched fits from chords on a "
                    + "polygon of the reference \(polygons.unmatched)"
            ]
            lines.append(
                "  fit radius over reference radius, by the width of the fit (mm): matched, median, "
                    + "outside 0.8 to 1.25, outside 0.5 to 2")
            for (place, values) in ratios.enumerated() where !values.isEmpty {
                let label =
                    place < widths.count
                    ? "to \(widths[place])" : "over \(widths[widths.count - 1])"
                let wide = values.filter { $0 < 0.8 || $0 > 1.25 }.count
                let wider = values.filter { $0 < 1 / ratioBound || $0 > ratioBound }.count
                lines.append(
                    String(
                        format: "    %@: %d, %.3f, %d, %d", label, values.count, median(values),
                        wide, wider))
            }
            return lines
        }
    }
#endif
