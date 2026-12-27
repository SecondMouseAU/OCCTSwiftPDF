// ArcSheetCoverage.swift
// pdfprobe
//
// `pdfprobe arc-pairs`: how much of each sheet its reference has, and what a fit with no
// reference is. A reference that holds less than the PDF (another revision of the drawing, as
// far as the shares can say) leaves fits without a reference that the reader read rightly, and
// they were counted with the fits it may have got wrong (issue 149). Nothing here changes which
// fits are matched, and no count is left out: the totals are given whole, then apart.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF

    /// The covered shares and the classes of the unmatched fits in the report of `arc-pairs`.
    enum ArcSheetCoverage {
        /// A sheet whose reference has under this share of the PDF's length is counted apart
        /// in the summary.
        ///
        /// Of the 326 paired sheets 304 are at 0.95 or over and the median is 1; the sheets
        /// under this are those whose unmatched fits are for the most part circles the
        /// reference has none of (`okf/experiments/option-1-spike.md`, "Sheets whose
        /// reference has less than the PDF").
        static let leastShare = 0.9

        /// The upper ends of the bands the summary counts the sheets in, by the share of the
        /// PDF's length the reference has.
        static let bands = [0.5, 0.75, 0.9, 0.95, 0.99]

        /// The names of the columns `arc-pairs --table` has after `layout`, each after a tab.
        static let head = "\tpdfCovered\treferenceCovered\tinReach\tunmatchedClass"

        /// What the line of a sheet has after its counts: the two shares, in per cent.
        static func line(_ share: PDF.CoveredShare) -> String {
            String(
                format:
                    "\tPDF covered by the reference %.1f %%\treference covered by the PDF %.1f %%",
                share.pdf * 100, share.reference * 100)
        }

        /// The fields of one fit, in the order of ``head``: the sheet's two shares, how many
        /// circles and arcs of the reference the fit was measured against, and the class of
        /// a fit with no reference (empty for any other).
        static func fields(
            position: Int, share: PDF.CoveredShare, comparison: PDF.ArcComparison,
            classes: [Int: PDF.UnmatchedFitClass]
        ) -> [String] {
            [
                "\(share.pdf)", "\(share.reference)",
                comparison.inReach.indices.contains(position)
                    ? "\(comparison.inReach[position])" : "",
                classes[position]?.rawValue ?? "",
            ]
        }

        /// What `--detail` adds to the line of an unmatched fit.
        static func detail(_ found: PDF.UnmatchedFitClass?) -> String {
            switch found {
            case .referenceLacks: "  the reference lacks it"
            case .referenceLacksUnclosed: "  the reference lacks it (a stroke the reader closed)"
            default: ""
            }
        }

        /// The lines of the summary for the pairs `list`: the unmatched fits by class, the
        /// sheets by the share of the PDF their reference has, and the headline counts on
        /// the sheets under ``leastShare`` and on the others.
        static func summary(_ list: [ArcPairResult]) -> [String] {
            /// The unmatched fits, those of them the reference lacks, and the reference's
            /// circles and arcs with no fit, over `sheets`.
            func counts(
                _ sheets: [ArcPairResult]
            ) -> (unmatched: Int, lacks: Int, unclosed: Int, missed: Int) {
                var out = (unmatched: 0, lacks: 0, unclosed: 0, missed: 0)
                for sheet in sheets {
                    out.unmatched += sheet.comparison.unmatchedFits.count
                    out.lacks +=
                        sheet.unmatchedClasses.values.filter { $0 == .referenceLacks }.count
                    out.unclosed +=
                        sheet.unmatchedClasses.values.filter { $0 == .referenceLacksUnclosed }
                        .count
                    out.missed += sheet.comparison.unmatchedReference.count
                }
                return out
            }
            let all = counts(list)
            var lines = [
                "  unmatched fits by class: whole circles the file strokes as one closed subpath "
                    + "of curves with no reference circle or arc within reach (the reference "
                    + "lacks them) \(all.lacks); the same of one subpath the reader closed "
                    + "\(all.unclosed); the others, which the comparison does not decide "
                    + "\(all.unmatched - all.lacks - all.unclosed)"
            ]
            let shares = list.map(\.covered.pdf)
            var banded = Array(repeating: 0, count: bands.count + 1)
            for share in shares { banded[bands.firstIndex { share < $0 } ?? bands.count] += 1 }
            var parts: [String] = []
            for (place, count) in banded.enumerated() {
                let from = place == 0 ? 0 : bands[place - 1] * 100
                let label =
                    place < bands.count
                    ? String(format: "%.0f to under %.0f %%", from, bands[place] * 100)
                    : String(format: "%.0f %% and over", from)
                parts.append("\(label): \(count)")
            }
            lines.append(
                "  sheets by the share of the PDF's length their reference has: "
                    + parts.joined(separator: "; ")
                    + String(format: "; median %.1f %%", median(shares) * 100))
            let under = list.filter { $0.covered.pdf < leastShare }
            let low = counts(under)
            let rest = counts(list.filter { $0.covered.pdf >= leastShare })
            lines.append(
                String(
                    format: "  sheets whose reference has under %.0f %% of the PDF's length: ",
                    leastShare * 100)
                    + "\(under.count), with unmatched fits \(low.unmatched) (the reference lacks "
                    + "\(low.lacks), and \(low.unclosed) the reader closed) and reference "
                    + "circles+arcs with no fit \(low.missed); the other "
                    + "\(list.count - under.count) sheets: unmatched fits \(rest.unmatched) (the "
                    + "reference lacks \(rest.lacks), and \(rest.unclosed) the reader closed), "
                    + "reference circles+arcs with no fit \(rest.missed)"
            )
            return lines
        }
    }
#endif
