// RadiusUncertainty.swift
// OCCTSwiftPDF
//
// How well points fix a circle's radius and centre: the covariance of the geometric least-squares
// fit, from the noise of the points and where they lie round the circle. A short arc leaves the
// radius loose however well the writer drew it, and this says by how much.

import Foundation

enum RadiusUncertainty {
    /// The standard errors of the radius and of the centre of `circle`, fitted through `points`,
    /// when each point is off the circle by noise of standard deviation `sigma`; `nil` if the
    /// points do not fix a circle (fewer than three, or all on one side of nothing: a singular
    /// system).
    ///
    /// It is the inverse of `J^T J` for the rows `(-ux, -uy, -1)`, where `u` is the unit vector
    /// from the centre to the point. The points are taken as independent: repeated vertices
    /// should be taken out first (``DistinctPoints``).
    static func of(
        _ circle: Circle, points: [SIMD2<Double>], sigma: Double
    ) -> (radius: Double, centre: Double)? {
        guard points.count >= 3, sigma > 0 else { return nil }
        var jtj = [Double](repeating: 0, count: 9)
        for p in points {
            let d = p - circle.centre
            let distance = (d.x * d.x + d.y * d.y).squareRoot()
            guard distance > 1e-300 else { continue }
            let row = [-d.x / distance, -d.y / distance, -1.0]
            for i in 0..<3 {
                for j in 0..<3 { jtj[i * 3 + j] += row[i] * row[j] }
            }
        }
        guard let covariance = DenseSolve.inverse(jtj, count: 3) else { return nil }
        let radius = sigma * covariance[8].squareRoot()
        let centre = sigma * (covariance[0] + covariance[4]).squareRoot()
        guard radius.isFinite, centre.isFinite else { return nil }
        return (radius, centre)
    }
}
