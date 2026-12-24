// CircleMoments.swift
// OCCTSwiftPDF
//
// The sums a circle through points is found from, kept as the points arrive: the search for the
// dashes of an arc asks of each stroke whether it lies on the circle of the run so far, and may
// not look at the run again to answer.

import Foundation

/// The moments of a set of points, to the third order, about the first of them.
struct CircleMoments {
    /// The first point: the others are summed from it, so that a run far from the page's
    /// origin loses no figures.
    private var origin: SIMD2<Double>?
    private var count = 0.0
    private var su = 0.0
    private var sv = 0.0
    private var suu = 0.0
    private var svv = 0.0
    private var suv = 0.0
    /// The sums of `u (u^2 + v^2)`, of `v (u^2 + v^2)` and of `u^2 + v^2`.
    private var suz = 0.0
    private var svz = 0.0
    private var sz = 0.0

    mutating func add(_ point: SIMD2<Double>) {
        let from = origin ?? point
        origin = from
        let u = point.x - from.x
        let v = point.y - from.y
        let z = u * u + v * v
        count += 1
        su += u
        sv += v
        suu += u * u
        svv += v * v
        suv += u * v
        suz += u * z
        svz += v * z
        sz += z
    }

    /// The circle that fits the points algebraically (Kasa: `u^2 + v^2 + D u + E v + F = 0` by
    /// least squares), or `nil` for fewer than three points and for points on one line.
    ///
    /// It costs the same whatever the number of points. It is what a search goes by, not what
    /// is reported: its radius is short for a short noisy arc, which ``Circle/fitting(_:)``
    /// puts right over the points themselves.
    var circle: Circle? {
        guard count >= 3, let origin else { return nil }
        // The spread about the centroid says whether the points lie on one line.
        let cuu = suu - su * su / count
        let cvv = svv - sv * sv / count
        let cuv = suv - su * sv / count
        let det = cuu * cvv - cuv * cuv
        guard det.isFinite, abs(det) > 1e-12 * max(cuu * cuu, cvv * cvv, 1e-300) else {
            return nil
        }
        guard
            let solved = Circle.solve3(
                [suu, suv, su, suv, svv, sv, su, sv, count], [-suz, -svz, -sz])
        else { return nil }
        let a = -solved[0] / 2
        let b = -solved[1] / 2
        let square = a * a + b * b - solved[2]
        guard square.isFinite, square > 0 else { return nil }
        return Circle(centre: SIMD2(origin.x + a, origin.y + b), radius: square.squareRoot())
    }
}
