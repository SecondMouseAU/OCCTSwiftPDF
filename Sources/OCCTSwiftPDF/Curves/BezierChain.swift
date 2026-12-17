// BezierChain.swift
// OCCTSwiftPDF
//
// A chain of cubic Bezier curves as one B-spline, exactly: no sampling and no tolerance. Where two
// curves meet with the same tangent the spline's knot there is double, and the joint is not a
// control point of its own; where they do not it is triple, and the corner is kept.

import Foundation

enum BezierChain {
    /// How far the tangents either side of a joint may differ, for the joint to be smooth.
    ///
    /// It is the sine of the angle between them. Writers round their coordinates, so this is the
    /// width of arithmetic, not of a grid: a joint a grid step off is a corner of that size, kept.
    static let tangentTolerance = 1e-9

    /// The spline that is `curves` end to end, or `nil` if there are none or one is a line.
    ///
    /// Each curve gets a stretch of the parameter in proportion to the one before it so that a
    /// smooth joint has the same velocity either side, as it must for the knot to be double. The
    /// result has `3 * curves.count + 1` control points, fewer by one for each smooth joint.
    static func spline(_ curves: [ArcElement]) -> BSpline2D? {
        var bezier: [(SIMD2<Double>, SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)] = []
        for curve in curves {
            guard case .curve(let a, let b, let c, let d) = curve else { return nil }
            bezier.append((a, b, c, d))
        }
        guard let first = bezier.first else { return nil }
        var control: [SIMD2<Double>] = [first.0, first.1, first.2, first.3]
        var breaks: [Double] = [0, 1]
        var interior: [Double] = []
        for index in 1..<bezier.count {
            let left = bezier[index - 1]
            let right = bezier[index]
            let into = left.3 - left.2
            let out = right.1 - right.0
            let lengthIn = (into.x * into.x + into.y * into.y).squareRoot()
            let lengthOut = (out.x * out.x + out.y * out.y).squareRoot()
            let across = into.x * out.y - into.y * out.x
            let along = into.x * out.x + into.y * out.y
            let smooth =
                lengthIn > 1e-12 && lengthOut > 1e-12 && along > 0
                && abs(across) <= tangentTolerance * lengthIn * lengthOut
            // The stretch of this curve's parameter, so the velocities at the joint agree.
            let previous = breaks[breaks.count - 1] - breaks[breaks.count - 2]
            let stretch = smooth ? previous * lengthOut / lengthIn : previous
            let joint = breaks[breaks.count - 1]
            if smooth {
                control.removeLast()
                interior.append(contentsOf: [joint, joint])
            } else {
                interior.append(contentsOf: [joint, joint, joint])
            }
            control.append(contentsOf: [right.1, right.2, right.3])
            breaks.append(joint + stretch)
        }
        // The parameter runs from 0 to 1.
        let end = breaks[breaks.count - 1]
        return BSpline2D(control: control, interior: interior.map { $0 / end })
    }
}
