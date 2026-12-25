// CircleTest+WholeTurn.swift
// OCCTSwiftPDF
//
// What a whole turn shows that a piece of one does not: an oval leaves the best circle twice a
// turn, and over a whole turn that is told from the noise.

import Foundation

extension CircleTest {
    /// How significant the second harmonic of what `points`, once round `circle`, leave over
    /// is, given noise of `sigma` in each coordinate: a chi square of two degrees of freedom,
    /// so ``chiSquareLimit`` is its 1 per cent point.
    ///
    /// An ellipse of semi-axes `a` and `b` lies off its best circle by `(a - b) / 2` times the
    /// cosine of twice the angle. The test of ``run(points:positions:length:sigma:)`` reads
    /// the cubic and the quartic of the residual along the curve, which is what tells a piece
    /// of a spiral or of an ellipse from an arc; over a whole turn those terms see little of
    /// a cosine of two periods, and this does. The residuals are taken as independent and the
    /// points as spread evenly round the circle, where the sum of the residuals times the
    /// cosine, and times the sine, each has a variance of half the number of points times
    /// `sigma` squared.
    ///
    /// The points are distinct, the first not repeated at the end. Zero for fewer than five,
    /// which fix a circle and little more.
    static func ovality(of points: [SIMD2<Double>], about circle: Circle, sigma: Double) -> Double {
        guard points.count >= 5, sigma > 0 else { return 0 }
        var cosine = 0.0
        var sine = 0.0
        for point in points {
            let residual = circle.deviation(of: point)
            let angle = atan2(point.y - circle.centre.y, point.x - circle.centre.x)
            cosine += residual * cos(2 * angle)
            sine += residual * sin(2 * angle)
        }
        return 2 * (cosine * cosine + sine * sine) / (Double(points.count) * sigma * sigma)
    }
}
