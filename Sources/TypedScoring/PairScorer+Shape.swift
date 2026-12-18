// PairScorer+Shape.swift
// TypedScoring
//
// Whether the shape of the truth survives: how far each truth spline is from the recovered drawing,
// and whether the corners of the truth are still passed through.

import simd

extension PairScorer {
    func truthSplines(
        _ truth: TruthDrawing, _ recovered: [RecoveredCurve], _ found: SegmentGrid,
        into score: inout PairScore
    ) {
        for curve in truth.geometry where curve.kind.isSpline {
            score.truthSplines.append(
                SplineDeviation(
                    kind: .spline, length: curve.curve.length,
                    maxDistance: farthest(curve.curve, from: found), onSpline: true))
        }
    }

    /// A corner is a point where two truth curves end and leave at an angle to each other.
    func corners(_ truth: TruthDrawing, _ found: SegmentGrid, into score: inout PairScore) {
        for corner in Self.corners(of: truth.geometry, turnDeg: settings.cornerTurnDeg) {
            score.corners += 1
            let distance =
                found.nearest(to: corner, within: settings.farSearch) ?? settings.farSearch
            if distance > settings.tolerance { score.cornerMisses.append(distance) }
        }
    }

    /// The corners of `curves`: ends within 0.01 mm of each other with directions more than
    /// `turnDeg` apart.
    static func corners(of curves: [TruthCurve], turnDeg: Double) -> [SIMD2<Double>] {
        var ends: [(point: SIMD2<Double>, direction: SIMD2<Double>)] = []
        for curve in curves where !curve.curve.pieces.isEmpty {
            ends.append((curve.curve.start, curve.curve.startDirection))
            ends.append((curve.curve.end, curve.curve.endDirection))
        }
        ends.sort { ($0.point.x, $0.point.y) < ($1.point.x, $1.point.y) }
        let cosTurn = cos(turnDeg * .pi / 180)
        var used = [Bool](repeating: false, count: ends.count)
        var corners: [SIMD2<Double>] = []
        for first in ends.indices where !used[first] {
            var directions = [ends[first].direction]
            var next = first + 1
            while next < ends.count, ends[next].point.x - ends[first].point.x <= 0.01 {
                if !used[next], simd_length(ends[next].point - ends[first].point) <= 0.01 {
                    used[next] = true
                    directions.append(ends[next].direction)
                }
                next += 1
            }
            let turns = directions.contains { a in
                directions.contains { b in abs(simd_dot(a, b)) < cosTurn }
            }
            if turns { corners.append(ends[first].point) }
        }
        return corners
    }
}
