// CircleTest.swift
// OCCTSwiftPDF
//
// Whether a fitted curve is one circle, and how well the data fix its radius. The best circle is
// fitted to the points; what is left over, as a function of arc length, is regressed on the
// terms a circle cannot have (the cubic and the quartic), and read as a change of curvature along
// the curve; the circle's own covariance, from the noise of the coordinates, gives the radius's
// uncertainty.

import Foundation

struct CircleTest: Sendable {
    var circle: Circle
    /// The arc length of the curve, in the units of the points.
    var length: Double
    /// The largest distance of a point from the circle.
    var maxResidual: Double
    var rmsResidual: Double
    /// The largest departure of the curvature from the circle's along the curve, as a fraction of
    /// the circle's curvature, read from the cubic and quartic terms of the residual.
    var curvatureVariation: Double
    /// The standard error of ``curvatureVariation``, as a fraction of the circle's curvature,
    /// at the place it is largest.
    var curvatureVariationSigma: Double
    /// The significance of the cubic and quartic terms together: the sum of squares of the
    /// coefficients, each over its standard error and joined by their covariance; two degrees of
    /// freedom, so 9.21 is the 1 per cent point where the noise is as given.
    var chiSquare: Double
    /// The standard error of the radius, from the noise of the coordinates.
    var radiusSigma: Double
    /// The standard error of the centre's distance from where it was fitted.
    var centreSigma: Double
    var points: Int

    /// The sweep of the curve about the circle's centre, in radians.
    var sweep: Double { length / circle.radius }

    /// Tests that the points, at arc lengths `positions` (increasing, the last being `length`)
    /// along a curve, lie on one circle, given noise of `sigma` in each coordinate.
    ///
    /// Returns `nil` when there are fewer than eight points, or no circle fits them.
    static func run(
        points: [SIMD2<Double>], positions: [Double], length: Double, sigma: Double
    ) -> CircleTest? {
        guard points.count >= 8, points.count == positions.count, length > 0, sigma > 0,
            let circle = Circle.fitting(points)
        else { return nil }
        let n = points.count
        let residuals = points.map { circle.deviation(of: $0) }
        var worst = 0.0
        var squares = 0.0
        for r in residuals {
            worst = max(worst, abs(r))
            squares += r * r
        }

        // The residual on 1, t, t^2, t^3, t^4, with t from -1 to 1 along the curve.
        let columns = 5
        var xtx = [Double](repeating: 0, count: columns * columns)
        var xtr = [Double](repeating: 0, count: columns)
        for (position, r) in zip(positions, residuals) {
            let t = 2 * position / length - 1
            let row = [1.0, t, t * t, t * t * t, t * t * t * t]
            for i in 0..<columns {
                xtr[i] += row[i] * r
                for j in 0..<columns { xtx[i * columns + j] += row[i] * row[j] }
            }
        }
        for i in 0..<columns { xtx[i * columns + i] += 1e-12 }
        guard let inverse = DenseSolve.inverse(xtx, count: columns) else { return nil }
        var coefficients = [Double](repeating: 0, count: columns)
        for i in 0..<columns {
            for j in 0..<columns { coefficients[i] += inverse[i * columns + j] * xtr[j] }
        }
        let c3 = coefficients[3]
        let c4 = coefficients[4]
        // The covariance of (c3, c4) is sigma^2 times the block of the inverse.
        let v33 = sigma * sigma * inverse[3 * columns + 3]
        let v34 = sigma * sigma * inverse[3 * columns + 4]
        let v44 = sigma * sigma * inverse[4 * columns + 4]
        let determinant = v33 * v44 - v34 * v34
        var chi = 0.0
        if determinant > 0 {
            chi = (c3 * c3 * v44 - 2 * c3 * c4 * v34 + c4 * c4 * v33) / determinant
        }

        // The residual c3 t^3 + c4 t^4 over half the length h is a curvature change of
        // (6 c3 t + 12 c4 t^2) / h^2 (the second derivative with respect to arc length).
        let h = length / 2
        let r0 = circle.radius
        var variation = 0.0
        var variationSigma = 0.0
        for step in 0...40 {
            let t = -1 + Double(step) / 20
            let g3 = 6 * t / (h * h) * r0
            let g4 = 12 * t * t / (h * h) * r0
            let value = abs(g3 * c3 + g4 * c4)
            if value > variation {
                variation = value
                let variance = g3 * g3 * v33 + 2 * g3 * g4 * v34 + g4 * g4 * v44
                variationSigma = variance > 0 ? variance.squareRoot() : 0
            }
        }

        // The circle's covariance: the inverse of J^T J for rows (-ux, -uy, -1).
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
        var radiusSigma = Double.infinity
        var centreSigma = Double.infinity
        if let covariance = DenseSolve.inverse(jtj, count: 3) {
            radiusSigma = sigma * covariance[8].squareRoot()
            centreSigma = sigma * (covariance[0] + covariance[4]).squareRoot()
        }
        return CircleTest(
            circle: circle, length: length, maxResidual: worst,
            rmsResidual: (squares / Double(n)).squareRoot(), curvatureVariation: variation,
            curvatureVariationSigma: variationSigma, chiSquare: chi, radiusSigma: radiusSigma,
            centreSigma: centreSigma, points: n)
    }
}
