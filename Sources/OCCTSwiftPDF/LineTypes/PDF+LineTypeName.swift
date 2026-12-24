// PDF+LineTypeName.swift
// OCCTSwiftPDF
//
// The name of the line type a dash pattern is, made from the pattern alone: the same pattern has
// one name on every page and in every read.

import Foundation

extension PDF {
    /// The line type of a stroke with no dash pattern, spelt as SwiftDXF spells the default of a
    /// layer and as a DXF's own table does.
    public static let continuousLineType = "Continuous"

    /// The step a pattern's lengths are rounded to for its name, in millimetres on the paper: a
    /// micrometre.
    static let lineTypeStep = 0.001

    /// The name of the line type that the dash pattern `dash` is: ``continuousLineType`` for an
    /// empty one, else `PDF_` and the lengths of one period, drawn then skipped, in whole
    /// micrometres on the paper (`PDF_3000_1500` draws 3 mm and skips 1.5 mm).
    ///
    /// `dash` is in millimetres on the paper, as ``ArcFit/dash``, ``EllipseFit/dash`` and
    /// ``CurveChain/dash`` have it. The name is made of the pattern and of nothing else, so it
    /// does not depend on the page, the file or the order things were drawn in. It is the name
    /// of the pattern from its longest dash (``lineTypePattern(ofDash:)``), so `1 1 3 1` and
    /// `3 1 1 1`, which draw the same line from another start, have one name. Only letters,
    /// digits and `_` are used, which every DXF version takes in a symbol name. Lengths that
    /// round to the same micrometres have the same name.
    public static func lineTypeName(ofDash dash: [Double]) -> String {
        let pattern = lineTypePattern(ofDash: dash)
        guard !pattern.isEmpty else { return continuousLineType }
        return "PDF_" + pattern.map { micrometres($0) }.joined(separator: "_")
    }

    /// One period of the dash pattern `dash` (lengths drawn then skipped, in millimetres on the
    /// paper), started from its longest dash; empty for a solid line.
    ///
    /// The phase of a PDF's dash pattern is not read, so where a period starts says nothing: of
    /// the starts that begin with a dash, this takes the one whose lengths, rounded to a
    /// micrometre, come first in descending order (the longest dash, then the longest gap after
    /// it, and so on). A pattern that is no pattern (an odd count, a negative length or one that
    /// is not finite) is empty.
    public static func lineTypePattern(ofDash dash: [Double]) -> [Double] {
        guard !dash.isEmpty, dash.count % 2 == 0, dash.allSatisfy({ $0.isFinite && $0 >= 0 })
        else { return [] }
        var best = dash
        var bestKey = dash.map(rounded)
        for start in stride(from: 2, to: dash.count, by: 2) {
            let turned = Array(dash[start...] + dash[..<start])
            let key = turned.map(rounded)
            if key.lexicographicallyPrecedes(bestKey, by: >) {
                best = turned
                bestKey = key
            }
        }
        return best
    }

    /// A length in steps of ``lineTypeStep``, or the largest count that can be written for one
    /// too long to count.
    private static func rounded(_ length: Double) -> Int64 {
        let steps = (length / lineTypeStep).rounded()
        return steps < 9e18 ? Int64(steps) : Int64.max
    }

    private static func micrometres(_ length: Double) -> String { String(rounded(length)) }
}
