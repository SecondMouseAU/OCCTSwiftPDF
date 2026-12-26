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
    /// The number of distinct points the test ran on.
    var points: Int
    /// The number of points left out for repeating the one before.
    var coincident: Int

    /// The sweep of the curve about the circle's centre, in radians.
    var sweep: Double { length / circle.radius }

    /// The fewest distinct points the test is run on, unless a caller gives fewer.
    static let fewestPoints = 8
    /// The 1 per cent point of chi square with two degrees of freedom.
    static let chiSquareLimit = 9.21
    /// The change of curvature, as a fraction of the circle's, under which a chain is taken for
    /// a circle even where the cubic and quartic terms are significant.
    static let variationLimit = 0.05

    /// Whether the chain is taken for one circle: its cubic and quartic terms are not
    /// significant, or the curvature varies by less than ``variationLimit``.
    ///
    /// The second covers a chain so well measured that a real but tiny change of curvature is
    /// significant.
    var isCircular: Bool {
        chiSquare < Self.chiSquareLimit || curvatureVariation < Self.variationLimit
    }

    /// Tests that the points, at arc lengths `positions` (increasing, the last being `length`)
    /// along a curve, lie on one circle, given noise of `sigma` in each coordinate.
    ///
    /// A point within ``DistinctPoints/coincidence`` of the one before it is left out: a vertex
    /// the writer repeated is one measurement, and counted twice it would make the radius look
    /// better known than it is.
    ///
    /// Returns `nil` when there are fewer than `fewest` distinct points, or no circle fits
    /// them. Eight is what the chi square is calibrated on; a caller that does not ask it,
    /// and wants the circle's residuals and uncertainty of a closed stroke of fewer vertices,
    /// may give less, down to the five terms of the regression and one.
    static func run(
        points given: [SIMD2<Double>], positions givenPositions: [Double], length: Double,
        sigma: Double, fewest: Int = fewestPoints
    ) -> CircleTest? {
        guard given.count == givenPositions.count, length > 0, sigma > 0 else { return nil }
        let kept = DistinctPoints.indices(given)
        let points = kept.map { given[$0] }
        let positions = kept.map { givenPositions[$0] }
        guard points.count >= max(fewest, 6), let circle = Circle.fitting(points) else {
            return nil
        }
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

        // The circle's covariance, from where the points lie round it.
        let spread = RadiusUncertainty.of(circle, points: points, sigma: sigma)
        let radiusSigma = spread?.radius ?? .infinity
        let centreSigma = spread?.centre ?? .infinity
        return CircleTest(
            circle: circle, length: length, maxResidual: worst,
            rmsResidual: (squares / Double(n)).squareRoot(), curvatureVariation: variation,
            curvatureVariationSigma: variationSigma, chiSquare: chi, radiusSigma: radiusSigma,
            centreSigma: centreSigma, points: n, coincident: given.count - n)
    }
}
