// DistinctPoints.swift
// OCCTSwiftPDF
//
// A chain of vertices with the repeated ones taken out. A writer often repeats a vertex (a `lineto`
// to where the pen already is, or two chords that share an end after rounding), which gives a step
// of no length: no chord-length parameter, no sweep, and a measurement counted twice that is really
// one. The fit and the test both read a chain through this first.

import Foundation

enum DistinctPoints {
    /// How near a point is to the one before it, in the units of the points, to be the same
    /// vertex: the width of the rounding of arithmetic, not of a writer's grid.
    static let coincidence = 1e-7

    /// The positions of the points that are not near the one kept before them.
    ///
    /// Near is within `tolerance`. The first point is always kept, and a point is compared with
    /// the last one kept, not the last one seen, so a slow drift is not taken for repeats.
    static func indices(
        _ points: [SIMD2<Double>], tolerance: Double = coincidence
    ) -> [Int] {
        guard !points.isEmpty else { return [] }
        var kept = [0]
        var last = points[0]
        for index in 1..<points.count {
            let d = points[index] - last
            if (d.x * d.x + d.y * d.y).squareRoot() > tolerance {
                kept.append(index)
                last = points[index]
            }
        }
        return kept
    }

    /// The points with the repeated ones taken out, and how many were.
    static func of(
        _ points: [SIMD2<Double>], tolerance: Double = coincidence
    ) -> (points: [SIMD2<Double>], dropped: Int) {
        let kept = indices(points, tolerance: tolerance)
        return (kept.map { points[$0] }, points.count - kept.count)
    }
}
