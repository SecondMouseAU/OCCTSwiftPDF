// ClosedCurvePieces.swift
// OCCTSwiftPDF
//
// How a closed stroke of curves is cut into its curves, which is the one thing in the file that
// tells a circle from a rounded shape lying as near one as the file's rounding: a circle is cut
// into curves of one sweep, a driver puts a piece of a step between its two halves, and a
// polygon with rounded corners has a side between every two of its corners.

import Foundation

/// The pieces of a closed stroke of curves, parted into the hooks of a step and the curves of the
/// cut.
///
/// ``CurveClassifier/closedCurveCircle(_:sigma:grid:_:)`` asks it of a stroke before it reads
/// the stroke as one circle (issue 125).
struct ClosedCurvePieces: Sendable {
    /// The most hooks a circle has: the one driver measured draws a circle as two halves, with
    /// a piece of one device step where each ends.
    static let mostHooks = 2
    /// The longest chord of a hook, in steps of the file's rounding: a step in each coordinate
    /// is 1.41.
    static let hookSteps = 1.5
    /// The longest chord of a hook in tolerances, for a file whose numbers are finer than the
    /// device its driver laid the stroke out on: one step of 0.021 mm is 2.1 of the default.
    static let hookTolerances = 3.0
    /// The longest chord of a hook as a share of the longest chord of the stroke: a piece that
    /// is a third of another or more is a curve of the cut, however short.
    static let hookShare = 1.0 / 3
    /// How far from its circle, as a share of the radius, a stroke may be that neither the
    /// rounding of the file nor a hook explains: a quarter circle drawn as one curve is 0.027
    /// per cent off, a third of one 0.14.
    static let roundness = 0.002

    /// The sweep about the circle's centre of each curve that is no hook, in radians, positive
    /// the way the stroke goes round.
    var sweeps: [Double] = []
    /// The chord of each hook: a curve no longer than a step and a half of the file's rounding,
    /// or three tolerances where that is more, and under ``hookShare`` of the longest; and a
    /// joint where the stroke repeats a point, whose chord is 0.
    ///
    /// One curve of no length is none: a writer that closes its stroke with a curve to where
    /// the pen is leaves one, and it says nothing of the cut. A second is a hook. A straight
    /// segment of no length (``ArcElement/isPoint``) is a side that the rounding left nothing
    /// of (issue 160): those at one joint are one hook, and the stroke's two ends are a joint.
    var hooks: [Double] = []
    /// The longest chord a hook of this stroke may have: the smaller of the two bounds above.
    var hookLimit = 0.0

    /// The pieces of the closed stroke `elements` about `circle`, in a file rounded to `step`
    /// and read with `tolerance`.
    ///
    /// The elements are its curves in order, with any straight segments of no length between
    /// them.
    init(_ elements: [ArcElement], about circle: Circle, step: Double, tolerance: Double) {
        let curves = elements.filter { !$0.isPoint }
        // The joints with a repeated point: the first of each run of them, round the stroke.
        let repeated = elements.indices.filter {
            elements[$0].isPoint && !elements[($0 + elements.count - 1) % elements.count].isPoint
        }
        hooks = Array(repeating: 0, count: repeated.count)
        let chords = curves.map { ArcRecovery.distance($0.start, $0.end) }
        let longest = chords.max() ?? 0
        let limit = min(
            max(Self.hookSteps * step, Self.hookTolerances * tolerance), Self.hookShare * longest)
        hookLimit = limit
        var turn = 0.0
        var closing = false
        for (curve, chord) in zip(curves, chords) {
            let along = [curve.start] + curve.samples
            if !closing, DistinctPoints.indices(along).count == 1 {
                closing = true
                continue
            }
            let sweep = ArcRecovery.walk(along, about: circle).total
            turn += sweep
            if chord <= limit { hooks.append(chord) } else { sweeps.append(sweep) }
        }
        if turn < 0 { sweeps = sweeps.map { -$0 } }
    }

    /// The chord of the longest hook, or 0 where there is none.
    var longestHook: Double { hooks.max() ?? 0 }

    /// Whether the stroke is cut as a circle of `radius` is, where a point of it may be `bound`
    /// from where the drawing has it.
    ///
    /// It has no more than ``mostHooks`` hooks, and its other curves each sweep the same angle
    /// about the centre, to within what two ends moved by `bound` add to one.
    func isCut(bound: Double, radius: Double) -> Bool {
        guard hooks.count <= Self.mostHooks, !sweeps.isEmpty, radius > 0 else { return false }
        let mean = sweeps.reduce(0, +) / Double(sweeps.count)
        let allowed = 2 * bound / radius
        return sweeps.allSatisfy { abs($0 - mean) <= allowed }
    }
}
