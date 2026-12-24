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

    /// The step a pattern's lengths are rounded to for its line type, in millimetres on the
    /// paper: a micrometre.
    static let lineTypeStep = 0.001

    /// The most dashes and gaps a period may have and still be named by its lengths: the 12 an
    /// `LTYPE` record of a DXF takes.
    static let lineTypeElements = 12

    /// The name of the line type that the dash pattern `dash` is: ``continuousLineType`` for one
    /// that draws a solid line, else `PDF_` and the lengths of one period, drawn then skipped, in
    /// whole micrometres on the paper (`PDF_3000_1500` draws 3 mm and skips 1.5 mm).
    ///
    /// `dash` is in millimetres on the paper, as ``ArcFit/dash``, ``EllipseFit/dash`` and
    /// ``CurveChain/dash`` have it. The name is that of ``lineTypePattern(ofDash:)``, which is
    /// made of the lengths rounded to a micrometre and of nothing else: not the page, the file
    /// or the order things were drawn in, and not what the rounding takes off. So two arrays
    /// that are one pattern to the micrometre have one name, however each was written.
    ///
    /// Only letters, digits and `_` are used, which every DXF version takes in a symbol name. A
    /// period of more than 12 dashes and gaps, which an `LTYPE` record cannot hold, is named
    /// `PDF_H` and a hash of its rounded lengths (sixteen hexadecimal digits), so that no name
    /// is over 255 characters; its record still has every length.
    public static func lineTypeName(ofDash dash: [Double]) -> String {
        let steps = lineTypeSteps(ofDash: dash)
        guard !steps.isEmpty else { return continuousLineType }
        guard steps.count <= lineTypeElements else {
            // FNV-1a over the lengths as text: the same on every machine and in every run.
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325
            for byte in steps.map(String.init).joined(separator: "_").utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x0000_0100_0000_01b3
            }
            let digits = String(hash, radix: 16, uppercase: true)
            return "PDF_H" + String(repeating: "0", count: 16 - digits.count) + digits
        }
        return "PDF_" + steps.map(String.init).joined(separator: "_")
    }

    /// One period of the line type the dash pattern `dash` is (lengths drawn then skipped, in
    /// millimetres on the paper, each a whole number of micrometres); empty for a solid line.
    ///
    /// This is the pattern the name is made of and the one the drawing's `LTYPE` record has:
    ///
    /// - Each length is rounded to a micrometre, a half going up. A length within a millionth of
    ///   a micrometre of a half is taken as the half, so that what arithmetic adds to a length
    ///   such as 4.5 points (1587.5 micrometres) does not decide its name.
    /// - A gap that rounds to nothing is no gap: the dashes either side of it are one dash
    ///   (`3 0 2 1` draws `5 1`). A pattern left with no gap is a solid line, and so is one
    ///   whose lengths all round to nothing, which cannot be seen.
    /// - A dash that rounds to nothing is kept, as the dot a DXF pattern writes as `0`. Whether
    ///   it shows depends on the line cap (a round or square cap draws a dot, a butt cap
    ///   nothing), which this reader does not read.
    /// - The period is the shortest the rounded lengths repeat in (`3 2 3 2` is `3 2`).
    /// - The phase of a PDF's dash pattern is not read, so where a period starts says nothing:
    ///   of the starts that begin with a dash, the one whose lengths come first in descending
    ///   order is taken (the longest dash, then the longest gap after it, and so on).
    ///
    /// An array that is no pattern (an odd count, a negative length or one that is not finite)
    /// is empty.
    public static func lineTypePattern(ofDash dash: [Double]) -> [Double] {
        lineTypeSteps(ofDash: dash).map { Double($0) / 1000 }
    }

    /// ``lineTypePattern(ofDash:)`` in whole steps of ``lineTypeStep``.
    static func lineTypeSteps(ofDash dash: [Double]) -> [Int64] {
        guard !dash.isEmpty, dash.count % 2 == 0, dash.allSatisfy({ $0.isFinite && $0 >= 0 })
        else { return [] }
        var steps = dash.map(rounded)
        guard steps.contains(where: { $0 > 0 }) else { return [] }
        // Start at a dash that follows a real gap, so that no dash to be joined to the one
        // before it comes first; with no real gap the line is solid.
        guard let gap = stride(from: 1, to: steps.count, by: 2).first(where: { steps[$0] > 0 })
        else { return [] }
        let start = (gap + 1) % steps.count
        steps = Array(steps[start...] + steps[..<start])
        var merged: [Int64] = []
        var index = 0
        while index < steps.count {
            var drawn = steps[index]
            // The gap after this dash; while it is nothing, the next dash is part of this one.
            while steps[index + 1] == 0 {
                index += 2
                drawn = sum(drawn, steps[index])
            }
            merged += [drawn, steps[index + 1]]
            index += 2
        }
        steps = merged
        for period in stride(from: 2, to: steps.count, by: 2) where steps.count % period == 0 {
            if steps.indices.allSatisfy({ steps[$0] == steps[$0 % period] }) {
                steps = Array(steps[..<period])
                break
            }
        }
        var best = steps
        for start in stride(from: 2, to: steps.count, by: 2) {
            let turned = Array(steps[start...] + steps[..<start])
            if turned.lexicographicallyPrecedes(best, by: >) { best = turned }
        }
        return best
    }

    /// A length in steps of ``lineTypeStep``, or the largest count that can be written for one
    /// too long to count.
    ///
    /// A length on a half step is rounded up, and one within a millionth of a step of a half is
    /// taken to be on it: 4.5 points is 1587.5 micrometres, and arithmetic leaves it a hair to
    /// one side or the other, depending on the transform it was drawn under. Without this the
    /// one pattern would have two names.
    private static func rounded(_ length: Double) -> Int64 {
        var steps = length / lineTypeStep
        if steps < 1e9 { steps = (steps * 1e6).rounded() / 1e6 }
        steps = steps.rounded()
        return steps < 9e18 ? Int64(steps) : Int64.max
    }

    private static func sum(_ a: Int64, _ b: Int64) -> Int64 {
        let (value, overflow) = a.addingReportingOverflow(b)
        return overflow ? Int64.max : value
    }
}
