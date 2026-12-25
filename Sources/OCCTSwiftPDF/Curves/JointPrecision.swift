// JointPrecision.swift
// OCCTSwiftPDF
//
// How exactly a writer put the joints of its curves where they belong, read from the page's own
// joints. Where one curve of a chain meets the next with the same tangent, the two handles that
// meet there point the same way, and what a file shows of a turn is the rounding of the
// coordinates: a turn of `t` between handles `h1` and `h2` long is a rounding of about
// `t / sqrt(1/h1^2 + 1/h2^2)`. Most joints of a drawing are smooth, so the middle of that over all
// of them is the writer's rounding, even where the file shows no grid (a writer that rounds
// internally to a step it then writes in other units) or the subpath is too short to show one.

import Foundation

enum JointPrecision {
    /// The fewest joints a page needs to show its writer's rounding.
    static let minimumJoints = 30

    /// The middle of the rounding a joint's turn shows, in steps of the grid: the middle of the
    /// absolute value of a normal variable (0.6745 of its standard deviation), whose standard
    /// deviation is 0.41 step (see ``CurveJoints/allowance(grid:before:after:)``).
    static let medianPerStep = 0.6745 * 0.41

    /// The rounding of the page's joints, as the step of a grid in millimetres on the paper, or `0`
    /// where there are too few joints to say.
    ///
    /// `subpaths` are the page's subpaths as elements, a repeated point among them passed over, and `limit` is the turn, in radians, from
    /// which a joint is a corner and no rounding. A step coarser than a writer rounds to
    /// (``CoordinateNoise/coarsestGrid``) is not taken: a page whose joints turn that much does
    /// not turn by rounding.
    static func scatter(of subpaths: [[ArcElement]], limit: Double) -> Double {
        var shown: [Double] = []
        for written in subpaths {
            // A point between two curves is a vertex written twice and no element: the curves
            // on either side of it meet at a joint like any other.
            let elements = written.filter { !$0.isPoint }
            for (before, after) in zip(elements, elements.dropFirst())
            where before.isCurve && after.isCurve {
                let h1 = CurveJoints.arrivingReach(before)
                let h2 = CurveJoints.leavingReach(after)
                guard h1 > 0, h2 > 0, let turn = CurveJoints.turn(before, after), turn < limit
                else { continue }
                shown.append(turn / (1 / (h1 * h1) + 1 / (h2 * h2)).squareRoot())
            }
        }
        guard shown.count >= minimumJoints else { return 0 }
        shown.sort()
        let upper = shown.count / 2
        let middle = shown.count % 2 == 1 ? shown[upper] : (shown[upper - 1] + shown[upper]) / 2
        return min(middle / medianPerStep, CoordinateNoise.coarsestGrid)
    }
}
