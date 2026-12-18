// EllipseThrough.swift
// TypedScoring
//
// Whether a truth spline lies on an ellipse, so that reading it as one is fair. The manifest flags
// the splines that lie on a circle; nothing flags those on an ellipse (an ellipse seen obliquely
// that hidden line removal returns as a spline), so they are found here, from the truth alone. The
// fit is the comparison's own and not the reader's, so the reader does not mark its own work.

import simd

/// An algebraic least squares ellipse through points, and how far the points are from it.
public struct EllipseThrough: Sendable {
    public var shape: ConicShape
    /// The largest distance of a point from the ellipse, to the first order.
    public var deviation: Double

    /// The ellipse through `points`, or `nil` where fewer than six are given or the conic that
    /// fits them best is no ellipse.
    public static func fit(_ points: [SIMD2<Double>]) -> EllipseThrough? {
        guard points.count >= 6 else { return nil }
        // Centred and scaled, so the system is well conditioned. The centroid of an arc lies
        // inside its ellipse, so the conic is not zero there and its constant can be taken as -1.
        let middle = points.reduce(SIMD2<Double>.zero, +) / Double(points.count)
        let size =
            (points.reduce(0) { $0 + simd_length_squared($1 - middle) } / Double(points.count))
            .squareRoot()
        guard size > 1e-9 else { return nil }
        let local = points.map { ($0 - middle) / size }
        var normal = [[Double]](repeating: [Double](repeating: 0, count: 6), count: 5)
        for p in local {
            let row = [p.x * p.x, p.x * p.y, p.y * p.y, p.x, p.y]
            for i in 0..<5 {
                for j in 0..<5 { normal[i][j] += row[i] * row[j] }
                normal[i][5] += row[i]
            }
        }
        guard let c = solve(normal) else { return nil }
        let (a, b, d) = (c[0], c[1], c[2])
        let determinant = 4 * a * d - b * b
        guard determinant > 0 else { return nil }
        let x = (b * c[4] - 2 * d * c[3]) / determinant
        let y = (b * c[3] - 2 * a * c[4]) / determinant
        let atCentre = a * x * x + b * x * y + d * y * y + c[3] * x + c[4] * y - 1
        // The quadratic form about the centre, divided so that the ellipse is where it is 1.
        let p = a / -atCentre
        let q = b / 2 / -atCentre
        let r = d / -atCentre
        let spread = (((p - r) / 2) * ((p - r) / 2) + q * q).squareRoot()
        let small = (p + r) / 2 - spread
        let large = (p + r) / 2 + spread
        guard small > 0 else { return nil }
        var worst = 0.0
        for point in local {
            let value =
                a * point.x * point.x + b * point.x * point.y + d * point.y * point.y
                + c[3] * point.x + c[4] * point.y - 1
            let slope = SIMD2(
                2 * a * point.x + b * point.y + c[3], b * point.x + 2 * d * point.y + c[4])
            guard simd_length(slope) > 1e-12 else { return nil }
            worst = max(worst, abs(value) / simd_length(slope))
        }
        // The major axis is the direction of the smaller value of the form.
        let turn = atan2(2 * q, p - r) / 2 + .pi / 2
        let shape = ConicShape(
            center: middle + SIMD2(x, y) * size, major: size / small.squareRoot(),
            minor: size / large.squareRoot(), rotationDeg: turn * 180 / .pi)
        return EllipseThrough(shape: shape, deviation: worst * size)
    }

    /// Gaussian elimination with partial pivoting of a 5 by 5 system with its right side.
    private static func solve(_ system: [[Double]]) -> [Double]? {
        var m = system
        for column in 0..<5 {
            var pivot = column
            for row in (column + 1)..<5 where abs(m[row][column]) > abs(m[pivot][column]) {
                pivot = row
            }
            guard abs(m[pivot][column]) > 1e-12 else { return nil }
            m.swapAt(column, pivot)
            for row in (column + 1)..<5 {
                let factor = m[row][column] / m[column][column]
                for k in column..<6 { m[row][k] -= factor * m[column][k] }
            }
        }
        var x = [Double](repeating: 0, count: 5)
        for row in stride(from: 4, through: 0, by: -1) {
            var rest = m[row][5]
            for k in (row + 1)..<5 { rest -= m[row][k] * x[k] }
            x[row] = rest / m[row][row]
        }
        return x
    }
}
