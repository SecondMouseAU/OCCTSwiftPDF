// TurnHarmonics.swift
// OCCTSwiftPDF
//
// Whether what a circle leaves of a stroke that goes once round it is noise: the residual,
// as a function of the angle about the centre, is regressed on the harmonics a circle cannot
// have, the second to the sixth, which are what an oval and a polygon of three to six sides
// with rounded corners leave.

import Foundation

enum TurnHarmonics {
    /// The harmonics asked.
    ///
    /// The first is a circle moved and the fit takes it. The second is an oval or an obround,
    /// the third to the sixth a triangle, a square, a pentagon and a hexagon with rounded
    /// corners, the shapes of a symbol that is no circle.
    static let orders = 2...6

    /// The most the statistic may be for the harmonics to be taken for noise.
    ///
    /// It is the 1 per cent point of chi square with ten degrees of freedom, two for each
    /// harmonic, as ``CircleTest/chiSquareLimit`` is for its two. That level is nominal: the
    /// statistic takes each sampled point for a measurement of its own, and the eight along a
    /// curve are weighted means of its few stored points, so it does not follow chi square.
    /// Of true circles rounded to a grid it is over this for none in 4 curves, 6 per cent in
    /// 6, 22 in 8, 47 in 12, 56 in 16 and 66 in 32, which errs towards refusing. A statistic
    /// with the stored points' covariance keeps to the level (0 to 2 per cent up to 16
    /// curves) and reads nearly twice the rounded hexagons as circles, so it is not used.
    static let chiSquareLimit = 23.21

    /// The significance of the harmonics together in the distances of `points` from `circle`,
    /// given noise of `sigma` in each coordinate.
    ///
    /// The sum of squares of the ten coefficients, each over its standard error and joined by
    /// their covariance. It does not depend on which of the points is first: the angle of a
    /// point is its own, where ``CircleTest`` reads a residual against the length from the
    /// start of a stretch, so a stroke that closes is asked one question wherever its writer
    /// began it. `nil` where the points do not fix the terms (too few, or at too few angles).
    static func chiSquare(of points: [SIMD2<Double>], about circle: Circle, sigma: Double)
        -> Double?
    {
        let columns = 1 + 2 * orders.upperBound
        guard points.count > columns, sigma > 0 else { return nil }
        var xtx = [Double](repeating: 0, count: columns * columns)
        var xtr = [Double](repeating: 0, count: columns)
        var row = [Double](repeating: 1, count: columns)
        for point in points {
            let angle = atan2(point.y - circle.centre.y, point.x - circle.centre.x)
            for order in 1...orders.upperBound {
                row[2 * order - 1] = cos(Double(order) * angle)
                row[2 * order] = sin(Double(order) * angle)
            }
            let residual = circle.deviation(of: point)
            for i in 0..<columns {
                xtr[i] += row[i] * residual
                for j in 0..<columns { xtx[i * columns + j] += row[i] * row[j] }
            }
        }
        guard let inverse = DenseSolve.inverse(xtx, count: columns) else { return nil }
        var coefficients = [Double](repeating: 0, count: columns)
        for i in 0..<columns {
            for j in 0..<columns { coefficients[i] += inverse[i * columns + j] * xtr[j] }
        }
        // The covariance of the asked coefficients is sigma squared times their block of the
        // inverse; the chi square is the coefficients through the inverse of that.
        let first = 2 * orders.lowerBound - 1
        let asked = columns - first
        var block = [Double](repeating: 0, count: asked * asked)
        for i in 0..<asked {
            for j in 0..<asked { block[i * asked + j] = inverse[(first + i) * columns + first + j] }
        }
        guard let weights = DenseSolve.inverse(block, count: asked) else { return nil }
        var sum = 0.0
        for i in 0..<asked {
            for j in 0..<asked {
                sum += coefficients[first + i] * weights[i * asked + j] * coefficients[first + j]
            }
        }
        return sum / (sigma * sigma)
    }
}
