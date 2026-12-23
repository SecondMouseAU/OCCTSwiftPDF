// CurveJoints.swift
// OCCTSwiftPDF
//
// Where one drawn piece meets the next, is the curve smooth or does it turn a corner? A writer that
// rounds its coordinates to a grid leaves a smooth joint a little off: the two handles that meet
// there point a fraction of a degree apart. That is rounding, and the joint is smooth. A turn the
// rounding cannot explain is a corner, where a chain of curves is cut.

import Foundation

enum CurveJoints {
    /// The angle between the direction the piece before arrives in and the one the piece after
    /// leaves in, in radians from 0 (straight on) to pi, or `nil` where either has no direction.
    static func turn(_ before: ArcElement, _ after: ArcElement) -> Double? {
        guard let a = before.endDirection, let b = after.startDirection else { return nil }
        return atan2(abs(a.x * b.y - a.y * b.x), a.x * b.x + a.y * b.y)
    }

    /// The length of the handle a curve arrives at its end by, or a chord's length: the distance
    /// over which a coordinate's rounding turns the direction.
    static func arrivingReach(_ element: ArcElement) -> Double {
        switch element {
        case .line(let a, let b): return length(a, b)
        case .curve(let a, let b, let c, let d):
            for (p, q) in [(c, d), (b, d), (a, d)] where length(p, q) > 1e-12 {
                return length(p, q)
            }
            return 0
        }
    }

    /// The length of the handle a curve leaves its start by, or a chord's length.
    static func leavingReach(_ element: ArcElement) -> Double {
        switch element {
        case .line(let a, let b): return length(a, b)
        case .curve(let a, let b, let c, let d):
            for (p, q) in [(a, b), (a, c), (a, d)] where length(p, q) > 1e-12 {
                return length(p, q)
            }
            return 0
        }
    }

    /// How large a turn at a joint the rounding of coordinates to `grid` (millimetres on the
    /// paper) explains, in radians.
    ///
    /// Each end of a handle is off by up to a step in each coordinate, uniformly; the direction of
    /// a handle of length `h` is then off by 1.5 steps over `h` at the 3 sigma mark (the
    /// perpendicular part of the difference of two roundings has a standard deviation of 0.41
    /// step), and the joint's two handles add in quadrature. Where the handle is shorter than the
    /// rounding, the direction is not known and anything goes. With no grid the allowance is
    /// the width of arithmetic.
    static func allowance(grid: Double, before: ArcElement, after: ArcElement) -> Double {
        guard grid > 0 else { return exact }
        let h1 = arrivingReach(before)
        let h2 = leavingReach(after)
        guard h1 > 0, h2 > 0 else { return .pi }
        let spread = 1.5 * grid * (1 / (h1 * h1) + 1 / (h2 * h2)).squareRoot()
        return min(spread, .pi)
    }

    /// The turn that exact arithmetic leaves, in radians: the sine of the angle is under a
    /// billionth.
    static let exact = 1e-9

    /// Whether the joint is smooth: the turn is within what the grid explains and under `limit`.
    static func isSmooth(
        _ before: ArcElement, _ after: ArcElement, grid: Double, limit: Double
    ) -> Bool {
        guard let turn = turn(before, after) else { return false }
        return turn <= min(allowance(grid: grid, before: before, after: after), limit)
    }

    /// Whether two straight segments that meet make a corner: they turn by more than `limit`
    /// radians (a flattened curve turns by a little at each vertex) and more than the rounding of
    /// the coordinates to `grid` explains on top of it.
    static func isCorner(
        _ before: ArcElement, _ after: ArcElement, grid: Double, limit: Double
    ) -> Bool {
        guard let turn = turn(before, after) else { return false }
        let slack = grid > 0 ? allowance(grid: grid, before: before, after: after) : 0
        return turn > limit + slack
    }

    /// `curves` cut where a joint is a corner: the ranges of the pieces, in order, each smooth from
    /// end to end.
    static func smoothStretches(
        _ curves: [ArcElement], grid: Double, limit: Double
    ) -> [Range<Int>] {
        var stretches: [Range<Int>] = []
        var start = 0
        for index in 1..<max(curves.count, 1)
        where !isSmooth(curves[index - 1], curves[index], grid: grid, limit: limit) {
            stretches.append(start..<index)
            start = index
        }
        if !curves.isEmpty { stretches.append(start..<curves.count) }
        return stretches
    }

    /// `curves` with each joint that is smooth to within the grid's rounding made exactly smooth:
    /// the two handles that meet there are set along one direction, each keeping its length.
    ///
    /// The direction is the mean of the two weighted by the square of the handle's length, since
    /// the rounding turns a handle by about a step over its length: a long handle's direction is
    /// the better known, and a short one moves to it. No control point then moves by more than
    /// the turn times the shorter handle, which is about two steps of the grid at the most the
    /// rounding explains.
    ///
    /// Returns the curves and the farthest a control point moved, in millimetres on the paper. A
    /// joint that is exactly smooth already moves nothing, and a corner is not touched.
    static func healed(
        _ curves: [ArcElement], grid: Double, limit: Double
    ) -> (curves: [ArcElement], moved: Double) {
        var parts: [[SIMD2<Double>]] = curves.map { element in
            if case .curve(let a, let b, let c, let d) = element { return [a, b, c, d] }
            return []
        }
        var moved = 0.0
        for index in 1..<max(curves.count, 1) {
            let before = curves[index - 1]
            let after = curves[index]
            guard parts[index - 1].count == 4, parts[index].count == 4,
                distance(parts[index - 1][2], parts[index - 1][3]) > 1e-12,
                distance(parts[index][0], parts[index][1]) > 1e-12,
                let turn = turn(before, after), turn > exact,
                isSmooth(before, after, grid: grid, limit: limit), let a = before.endDirection,
                let b = after.startDirection
            else { continue }
            let h1 = arrivingReach(before)
            let h2 = leavingReach(after)
            var direction = h1 * h1 * a + h2 * h2 * b
            let size = (direction.x * direction.x + direction.y * direction.y).squareRoot()
            guard size > 1e-12 else { continue }
            direction /= size
            let joint = parts[index - 1][3]
            let incoming = joint - h1 * direction
            let outgoing = joint + h2 * direction
            moved = max(moved, distance(incoming, parts[index - 1][2]))
            moved = max(moved, distance(outgoing, parts[index][1]))
            parts[index - 1][2] = incoming
            parts[index][1] = outgoing
        }
        let healed = parts.enumerated().map { index, points -> ArcElement in
            points.count == 4 ? .curve(points[0], points[1], points[2], points[3]) : curves[index]
        }
        return (healed, moved)
    }

    private static func length(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        distance(a, b)
    }

    private static func distance(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        let d = a - b
        return (d.x * d.x + d.y * d.y).squareRoot()
    }
}
