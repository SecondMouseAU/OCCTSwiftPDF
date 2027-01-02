// CurveRuns.swift
// OCCTSwiftPDF
//
// The stretches of a subpath that no circle or arc took and that may still be one typed curve: a
// chain of Bezier curves that runs smoothly from end to end, or a run of short chords. A corner
// ends a stretch. A point the subpath repeats (a `lineto` to where the pen already is) does not:
// the stretches are looked for in the elements that have length (`DrawnElements`), and one has
// in its range the points between its elements.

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
        if let drawn = DrawnElements(elements) {
            return placed(
                curves(drawn.elements, owners: drawn.drawn(owners), grid: grid, options), drawn)
        }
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
        if let drawn = DrawnElements(elements) {
            return placed(
                chords(drawn.elements, owners: drawn.drawn(owners), minimum: minimum), drawn)
        }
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
    /// (a turn over `chordStepDeg` and the rounding).
    ///
    /// A joint of two curves is smooth to within the rounding of `jointGrid`, which is `grid`
    /// where it is not given.
    ///
    /// With `windowSigma`, the noise of a coordinate, the turn at a joint of segments is read
    /// over windows of chords ``windowGrids`` grid steps long either side of it (so that the
    /// rounding of each vertex turns the heading by little) and held to `chordStepDeg` plus three
    /// standard deviations of what the noise does to that turn. That sees a corner of 25 degrees
    /// that rounding hides between chords a grid step long, and is what a run is cut by before it
    /// is smoothed to a spline.
    static func smooth(
        _ elements: [ArcElement], owners: [Int32], grid: Double, jointGrid: Double? = nil,
        chordStepDeg: Double, windowSigma: Double? = nil, _ options: PDF.ArcFitting
    ) -> [CurveRun] {
        if let drawn = DrawnElements(elements) {
            return placed(
                smooth(
                    drawn.elements, owners: drawn.drawn(owners), grid: grid, jointGrid: jointGrid,
                    chordStepDeg: chordStepDeg, windowSigma: windowSigma, options), drawn)
        }
        let cornerLimit = options.cornerDeg * .pi / 180
        let chordLimit = chordStepDeg * .pi / 180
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
                joined = CurveJoints.isSmooth(
                    before, after, grid: jointGrid ?? grid, limit: cornerLimit)
            } else if let windowSigma {
                joined = !isWindowedCorner(
                    elements, owners: owners, joint: index, sigma: windowSigma, limit: chordLimit)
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

    /// `runs`, found in the elements of a subpath that have length, among all its elements.
    private static func placed(_ runs: [CurveRun], _ drawn: DrawnElements) -> [CurveRun] {
        runs.map { CurveRun(kind: $0.kind, range: drawn.placed($0.range)) }
    }

    /// How long the windows are that a corner is read over, in standard deviations of the noise:
    /// 10 grid steps (a step is the square root of 12 deviations).
    static let windowGrids = 10 * 12.0.squareRoot()

    /// Whether the straight segments `joint - 1` and `joint` meet at a corner, read over windows
    /// of the segments either side (as far as they go, no further than the segments that are
    /// still straight and free).
    private static func isWindowedCorner(
        _ elements: [ArcElement], owners: [Int32], joint: Int, sigma: Double, limit: Double
    ) -> Bool {
        let wanted = windowGrids * sigma
        let vertex = elements[joint].start
        func free(_ index: Int) -> Bool {
            index >= 0 && index < elements.count && !elements[index].isCurve && owners[index] < 0
        }
        var back = joint - 1
        var far = vertex
        var backLength = 0.0
        while free(back), backLength < wanted {
            far = elements[back].start
            backLength = hypot(vertex.x - far.x, vertex.y - far.y)
            back -= 1
        }
        var ahead = joint
        var near = vertex
        var aheadLength = 0.0
        while free(ahead), aheadLength < wanted {
            near = elements[ahead].end
            aheadLength = hypot(near.x - vertex.x, near.y - vertex.y)
            ahead += 1
        }
        guard backLength > 0, aheadLength > 0 else { return false }
        let before = atan2(vertex.y - far.y, vertex.x - far.x)
        let after = atan2(near.y - vertex.y, near.x - vertex.x)
        var turn = abs(after - before)
        if turn > .pi { turn = 2 * .pi - turn }
        let spread = 2.0.squareRoot() * sigma
        let allowance = min(
            3 * spread
                * (1 / (backLength * backLength) + 1 / (aheadLength * aheadLength))
                .squareRoot(), .pi)
        return turn > limit + allowance
    }
}
