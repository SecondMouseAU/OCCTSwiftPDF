// SampledCurve.swift
// TypedScoring
//
// A curve as short straight pieces, each with its middle, direction and length, which is what
// coverage by length is measured over.

import simd

/// One short straight piece of a curve.
public struct CurvePiece: Sendable, Equatable {
    public var mid: SIMD2<Double>
    /// The unit direction of the piece.
    public var direction: SIMD2<Double>
    public var length: Double
}

/// A curve as pieces no longer than a spacing, in order along it.
public struct SampledCurve: Sendable, Equatable {
    public private(set) var pieces: [CurvePiece] = []
    public private(set) var length: Double = 0
    public private(set) var start: SIMD2<Double>
    public private(set) var end: SIMD2<Double>

    /// The curve through `points`, cut into pieces of at most `spacing`.
    ///
    /// Points that repeat are passed over.
    public init(points: [SIMD2<Double>], spacing: Double) {
        start = points.first ?? .zero
        end = points.last ?? .zero
        for (a, b) in zip(points, points.dropFirst()) {
            let span = simd_length(b - a)
            guard span > 1e-9, span.isFinite else { continue }
            let direction = (b - a) / span
            let count = max(1, Int((span / spacing).rounded(.up)))
            let step = span / Double(count)
            for index in 0..<count {
                let mid = a + direction * (step * (Double(index) + 0.5))
                pieces.append(CurvePiece(mid: mid, direction: direction, length: step))
            }
            length += span
        }
    }

    /// The direction the curve leaves its start in.
    public var startDirection: SIMD2<Double> { pieces.first?.direction ?? .zero }

    /// The direction the curve arrives at its end in.
    public var endDirection: SIMD2<Double> { pieces.last?.direction ?? .zero }
}
