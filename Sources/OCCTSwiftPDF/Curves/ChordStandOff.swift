// ChordStandOff.swift
// OCCTSwiftPDF
//
// How far a spline stands off the chords it replaces, over its whole length and not only at their
// ends. A fit that is held to the vertices alone can swing away between two vertices a long chord
// apart, where nothing holds it. A smooth curve through the vertices does stand off each chord by
// the chord's sagitta, which the turns at the chord's ends say the size of; more than that is the
// fit's own doing.

import Foundation

enum ChordStandOff {
    /// The sagitta each chord of `points` may have: a quarter of its length times the larger turn
    /// at its ends, in radians, a turn counted as at most `turnLimit`.
    ///
    /// On a circle cut into equal chords the sagitta is an eighth of length times turn, so this is
    /// twice that, for curvature that changes along the run. A chord at an end of the run takes the
    /// turn at its other end. A run is cut where it turns by more than `turnLimit`, so a larger
    /// turn is the rounding of a short chord's ends and says nothing of the curve.
    static func sagittae(of points: [SIMD2<Double>], turnLimit: Double) -> [Double] {
        guard points.count >= 2 else { return [] }
        var turns: [Double?] = [Double?](repeating: nil, count: points.count)
        for index in 1..<max(1, points.count - 1) {
            let a = points[index] - points[index - 1]
            let b = points[index + 1] - points[index]
            turns[index] = atan2(abs(a.x * b.y - a.y * b.x), a.x * b.x + a.y * b.y)
        }
        return (0..<(points.count - 1)).map { index in
            let turn = max(turns[index] ?? 0, turns[index + 1] ?? 0)
            let chord = points[index + 1] - points[index]
            let length = (chord.x * chord.x + chord.y * chord.y).squareRoot()
            return length * min(turn, turnLimit) / 4
        }
    }

    /// An upper bound on the largest, over every point of `spline`, of the distance to the chords
    /// of `points` less the chord's `allowance`: within `resolution` of the largest, or above it.
    ///
    /// `parameters` are the spline's parameters at `points`, which say which chords to look at
    /// round each part of the curve. The bound is from the convex hull of each Bezier piece: where
    /// its four control points are all within a distance of one chord, so is the piece. A piece is
    /// halved until that bound is within `resolution` of a point found on it.
    static func largest(
        of spline: BSpline2D, over points: [SIMD2<Double>], at parameters: [Double],
        allowing allowances: [Double], resolution: Double
    ) -> Double {
        guard points.count >= 2, parameters.count == points.count,
            allowances.count == points.count - 1
        else { return .infinity }
        // The parameters in increasing order, so that a range of them is a range of chords.
        var increasing = parameters
        for index in 1..<increasing.count {
            increasing[index] = max(increasing[index], increasing[index - 1])
        }
        var pieces = beziers(of: spline)
        var found = -Double.infinity
        var bound = -Double.infinity
        var halvings = 0
        while let piece = pieces.popLast() {
            let window = chords(from: piece.from, to: piece.to, increasing)
            func value(_ p: SIMD2<Double>) -> Double {
                var least = Double.infinity
                for index in window {
                    let d = distance(p, points[index], points[index + 1]) - allowances[index]
                    least = min(least, d)
                }
                return least
            }
            var upper = Double.infinity
            for index in window {
                var far = 0.0
                for p in piece.control {
                    far = max(far, distance(p, points[index], points[index + 1]))
                }
                upper = min(upper, far - allowances[index])
            }
            let middle = halved(piece)
            found = max(
                found, value(piece.control[0]), value(piece.control[3]), value(middle.0.control[3]))
            // The limit is a guard against a spline that is no number: a fit needs far fewer.
            if upper <= found + resolution || piece.depth >= 30 || halvings >= 1_000_000 {
                bound = max(bound, upper)
            } else {
                halvings += 1
                pieces.append(middle.0)
                pieces.append(middle.1)
            }
        }
        return max(bound, found)
    }

    /// One Bezier piece of a spline: its control points and the parameters it covers.
    private struct Piece {
        var control: [SIMD2<Double>]
        var from: Double
        var to: Double
        var depth = 0
    }

    /// The cubic Bezier pieces of `spline`, one for each span of its knots, by blossoming.
    private static func beziers(of spline: BSpline2D) -> [Piece] {
        var pieces: [Piece] = []
        for k in 3..<spline.control.count where spline.knots[k + 1] > spline.knots[k] {
            let a = spline.knots[k]
            let b = spline.knots[k + 1]
            func blossom(_ arguments: [Double]) -> SIMD2<Double> {
                var d = (0...3).map { spline.control[k - 3 + $0] }
                for r in 1...3 {
                    for j in stride(from: 3, through: r, by: -1) {
                        let left = spline.knots[j + k - 3]
                        let width = spline.knots[j + 1 + k - r] - left
                        let alpha = width > 0 ? (arguments[r - 1] - left) / width : 0
                        d[j] = (1 - alpha) * d[j - 1] + alpha * d[j]
                    }
                }
                return d[3]
            }
            pieces.append(
                Piece(
                    control: [
                        blossom([a, a, a]), blossom([a, a, b]), blossom([a, b, b]),
                        blossom([b, b, b]),
                    ], from: a, to: b))
        }
        return pieces
    }

    /// The two halves of a Bezier piece, by de Casteljau.
    private static func halved(_ piece: Piece) -> (Piece, Piece) {
        let p = piece.control
        let a = (p[0] + p[1]) / 2
        let b = (p[1] + p[2]) / 2
        let c = (p[2] + p[3]) / 2
        let d = (a + b) / 2
        let e = (b + c) / 2
        let f = (d + e) / 2
        let middle = (piece.from + piece.to) / 2
        let depth = piece.depth + 1
        return (
            Piece(control: [p[0], a, d, f], from: piece.from, to: middle, depth: depth),
            Piece(control: [f, e, c, p[3]], from: middle, to: piece.to, depth: depth)
        )
    }

    /// The chords between the parameters `from` and `to`, and two more either side.
    private static func chords(from: Double, to: Double, _ increasing: [Double]) -> Range<Int> {
        /// The number of parameters below `u`.
        func below(_ u: Double) -> Int {
            var low = 0
            var high = increasing.count
            while low < high {
                let middle = (low + high) / 2
                if increasing[middle] < u { low = middle + 1 } else { high = middle }
            }
            return low
        }
        let count = increasing.count - 1
        let first = min(max(below(from) - 3, 0), count - 1)
        let last = min(max(below(to) + 2, first + 1), count)
        return first..<last
    }

    /// The distance of `p` from the segment from `a` to `b`.
    private static func distance(
        _ p: SIMD2<Double>, _ a: SIMD2<Double>, _ b: SIMD2<Double>
    ) -> Double {
        let d = b - a
        let squared = d.x * d.x + d.y * d.y
        let q = p - a
        let t = squared > 0 ? min(max((q.x * d.x + q.y * d.y) / squared, 0), 1) : 0
        let r = q - t * d
        return (r.x * r.x + r.y * r.y).squareRoot()
    }
}
