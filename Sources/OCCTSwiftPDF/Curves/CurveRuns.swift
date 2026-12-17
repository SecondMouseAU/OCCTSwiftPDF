// CurveRuns.swift
// OCCTSwiftPDF
//
// The stretches of a subpath that no circle or arc took and that may still be one typed curve: a
// chain of Bezier curves that runs smoothly from end to end, or a run of short chords. A corner
// ends a stretch.

import Foundation

/// A stretch of a subpath's elements that is a candidate for one circle, ellipse or spline.
struct CurveRun: Equatable, Sendable {
    enum Kind: Sendable {
        /// Bezier curves, each joined smoothly to the next.
        case curves
        /// Short straight segments.
        case chords
    }

    var kind: Kind
    /// The positions in the subpath's elements.
    var range: Range<Int>
}

enum CurveRuns {
    /// The stretches of Bezier curves in `elements` that no arc took, cut at corners.
    ///
    /// `owners` says for each element the arc that took it, or `-1`. Two curves are in one stretch
    /// when the turn at the joint is within what the rounding of the coordinates to `grid`
    /// (millimetres on the paper) explains, and under `options.cornerDeg` whatever the grid.
    static func curves(
        _ elements: [ArcElement], owners: [Int32], grid: Double, _ options: PDF.ArcFitting
    ) -> [CurveRun] {
        var runs: [CurveRun] = []
        var index = 0
        let limit = options.cornerDeg * .pi / 180
        while index < elements.count {
            guard owners[index] < 0, elements[index].isCurve else {
                index += 1
                continue
            }
            var end = index
            while end < elements.count, owners[end] < 0, elements[end].isCurve { end += 1 }
            let chain = Array(elements[index..<end])
            for stretch in CurveJoints.smoothStretches(chain, grid: grid, limit: limit) {
                runs.append(
                    CurveRun(
                        kind: .curves,
                        range: (index + stretch.lowerBound)..<(index + stretch.upperBound)))
            }
            index = end
        }
        return runs
    }

    /// The stretches of straight segments in `elements` that no arc took: each maximal run of
    /// them, from `minimum` segments.
    static func chords(
        _ elements: [ArcElement], owners: [Int32], minimum: Int
    ) -> [CurveRun] {
        var runs: [CurveRun] = []
        var index = 0
        while index < elements.count {
            guard owners[index] < 0, !elements[index].isCurve else {
                index += 1
                continue
            }
            var end = index
            while end < elements.count, owners[end] < 0, !elements[end].isCurve { end += 1 }
            if end - index >= minimum { runs.append(CurveRun(kind: .chords, range: index..<end)) }
            index = end
        }
        return runs
    }

    /// The maximal stretches of `elements` that no arc took, of curves only or of straight
    /// segments only, that run smoothly from end to end: a joint of two curves is smooth
    /// within the rounding of `grid` and `options.cornerDeg`, and two segments meet at no corner
    /// (a turn over `options.maximumLineStepDeg` and the rounding).
    static func smooth(
        _ elements: [ArcElement], owners: [Int32], grid: Double, _ options: PDF.ArcFitting
    ) -> [CurveRun] {
        let cornerLimit = options.cornerDeg * .pi / 180
        let chordLimit = options.maximumLineStepDeg * .pi / 180
        var runs: [CurveRun] = []
        var start = 0
        func close(at end: Int) {
            guard end > start, owners[start] < 0 else { return }
            runs.append(
                CurveRun(kind: elements[start].isCurve ? .curves : .chords, range: start..<end))
        }
        for index in 1..<max(elements.count, 1) {
            let before = elements[index - 1]
            let after = elements[index]
            let joined: Bool
            if before.isCurve != after.isCurve || owners[index - 1] >= 0 || owners[index] >= 0 {
                joined = false
            } else if before.isCurve {
                joined = CurveJoints.isSmooth(before, after, grid: grid, limit: cornerLimit)
            } else {
                joined = !CurveJoints.isCorner(before, after, grid: grid, limit: chordLimit)
            }
            if !joined {
                close(at: index)
                start = index
            }
        }
        if !elements.isEmpty { close(at: elements.count) }
        return runs
    }
}
