// EllipseFit.swift
// OCCTSwiftPDF
//
// A least-squares ellipse through points. The start is the direct fit of Fitzgibbon, Pilu and
// Fisher in the stable form of Halir and Flusser (an algebraic fit whose conic can only be an
// ellipse); it is refined by Levenberg-Marquardt on the first-order distance of each point from
// the ellipse, which is the distance to a few parts in a thousand where a point is within a
// tenth of the smaller axis, so the axes are not biased as an algebraic fit's are.

import Foundation

extension Ellipse {
    /// The smallest ratio of the axes a fit may have.
    static let smallestRatio = 0.02

    /// The ellipse that minimises the summed squared distance of `points` from it, or `nil` when
    /// there are fewer than five points, or they are nearly collinear, or no ellipse of a
    /// sensible shape fits them.
    static func fitting(_ points: [SIMD2<Double>]) -> Ellipse? {
        guard points.count >= 5, let start = direct(points) else { return nil }
        let refined = refine(start, points)
        let fit = refined ?? start
        guard fit.major.isFinite, fit.minor > 0, fit.ratio >= smallestRatio else { return nil }
        return fit
    }

    /// The direct least-squares ellipse (algebraic distance, constrained to an ellipse).
    static func direct(_ points: [SIMD2<Double>]) -> Ellipse? {
        let n = Double(points.count)
        var mean = SIMD2<Double>.zero
        for p in points { mean += p }
        mean /= n
        var spread = 0.0
        for p in points {
            let d = p - mean
            spread += d.x * d.x + d.y * d.y
        }
        let scale = (spread / n).squareRoot()
        guard scale > 1e-12, scale.isFinite else { return nil }

        // The scatter of the quadratic terms, of the linear terms, and between them.
        var s1 = [Double](repeating: 0, count: 9)
        var s2 = [Double](repeating: 0, count: 9)
        var s3 = [Double](repeating: 0, count: 9)
        for p in points {
            let x = (p.x - mean.x) / scale
            let y = (p.y - mean.y) / scale
            let quadratic = [x * x, x * y, y * y]
            let linear = [x, y, 1]
            for i in 0..<3 {
                for j in 0..<3 {
                    s1[i * 3 + j] += quadratic[i] * quadratic[j]
                    s2[i * 3 + j] += quadratic[i] * linear[j]
                    s3[i * 3 + j] += linear[i] * linear[j]
                }
            }
        }
        guard let s3Inverse = DenseSolve.inverse(s3, count: 3) else { return nil }
        // T = -S3^-1 S2^T maps the quadratic coefficients to the linear ones; R = S1 + S2 T.
        var t = [Double](repeating: 0, count: 9)
        for i in 0..<3 {
            for j in 0..<3 {
                var sum = 0.0
                for k in 0..<3 { sum += s3Inverse[i * 3 + k] * s2[j * 3 + k] }
                t[i * 3 + j] = -sum
            }
        }
        var r = [Double](repeating: 0, count: 9)
        for i in 0..<3 {
            for j in 0..<3 {
                var sum = s1[i * 3 + j]
                for k in 0..<3 { sum += s2[i * 3 + k] * t[k * 3 + j] }
                r[i * 3 + j] = sum
            }
        }
        // M = C^-1 R, with the constraint matrix C of 4ac - b^2 (its inverse is written out).
        var m = [Double](repeating: 0, count: 9)
        for j in 0..<3 {
            m[0 * 3 + j] = 0.5 * r[2 * 3 + j]
            m[1 * 3 + j] = -r[1 * 3 + j]
            m[2 * 3 + j] = 0.5 * r[0 * 3 + j]
        }
        var best: (cost: Double, a: [Double])?
        for lambda in realRoots(ofCharacteristicPolynomialOf: m) {
            guard let v = nullVector(of: m, minus: lambda) else { continue }
            let constraint = 4 * v[0] * v[2] - v[1] * v[1]
            guard constraint > 0 else { continue }
            // The algebraic cost a^T R a, with the vector scaled so that its constraint is 1.
            let size = 1 / constraint.squareRoot()
            let a = v.map { $0 * size }
            var cost = 0.0
            for i in 0..<3 {
                for j in 0..<3 { cost += a[i] * r[i * 3 + j] * a[j] }
            }
            if cost < (best?.cost ?? .infinity) { best = (cost, a) }
        }
        guard let a1 = best?.a else { return nil }
        var a2 = [0.0, 0.0, 0.0]
        for i in 0..<3 {
            for k in 0..<3 { a2[i] += t[i * 3 + k] * a1[k] }
        }
        return ellipse(
            a: a1[0], b: a1[1], c: a1[2], d: a2[0], e: a2[1], f: a2[2], mean: mean, scale: scale)
    }

    /// The ellipse of the conic `a x^2 + b x y + c y^2 + d x + e y + f = 0` in coordinates that
    /// were moved by `mean` and divided by `scale`, or `nil` if it is not a real ellipse.
    private static func ellipse(
        a: Double, b: Double, c: Double, d: Double, e: Double, f: Double,
        mean: SIMD2<Double>, scale: Double
    ) -> Ellipse? {
        let sign: Double = a + c < 0 ? -1 : 1
        let (a, b, c, d, e, f) = (sign * a, sign * b, sign * c, sign * d, sign * e, sign * f)
        let determinant = 4 * a * c - b * b
        guard determinant > 0 else { return nil }
        let x0 = (b * e - 2 * c * d) / determinant
        let y0 = (b * d - 2 * a * e) / determinant
        let f0 = f + (d * x0 + e * y0) / 2
        let spread = (((a - c) / 2) * ((a - c) / 2) + (b / 2) * (b / 2)).squareRoot()
        let larger = (a + c) / 2 + spread
        let smaller = (a + c) / 2 - spread
        guard f0 < 0, larger > 0, smaller > 0 else { return nil }
        let along = (-f0 / larger).squareRoot()
        let across = (-f0 / smaller).squareRoot()
        let theta = 0.5 * atan2(b, a - c)
        let centre = SIMD2(mean.x + scale * x0, mean.y + scale * y0)
        return canonical(centre: centre, scale * along, scale * across, angle: theta)
    }

    /// The real roots of the characteristic polynomial of the 3 by 3 matrix `m` (row-major).
    private static func realRoots(ofCharacteristicPolynomialOf m: [Double]) -> [Double] {
        let trace = m[0] + m[4] + m[8]
        let minors =
            (m[0] * m[4] - m[1] * m[3]) + (m[0] * m[8] - m[2] * m[6]) + (m[4] * m[8] - m[5] * m[7])
        let determinant =
            m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6])
            + m[2] * (m[3] * m[7] - m[4] * m[6])
        // lambda^3 - trace lambda^2 + minors lambda - determinant, as a depressed cubic.
        let c2 = -trace
        let c1 = minors
        let c0 = -determinant
        let p = c1 - c2 * c2 / 3
        let q = 2 * c2 * c2 * c2 / 27 - c2 * c1 / 3 + c0
        var roots: [Double] = []
        let discriminant = (q / 2) * (q / 2) + (p / 3) * (p / 3) * (p / 3)
        if discriminant < 0 {
            let radius = 2 * (-p / 3).squareRoot()
            let cosine = max(-1, min(1, 3 * q / (2 * p) * (-3 / p).squareRoot()))
            let phi = acos(cosine) / 3
            for k in 0..<3 {
                roots.append(radius * cos(phi - 2 * Double.pi * Double(k) / 3) - c2 / 3)
            }
        } else {
            let root = discriminant.squareRoot()
            roots.append(cbrt(-q / 2 + root) + cbrt(-q / 2 - root) - c2 / 3)
        }
        // A few Newton steps remove what the closed form loses to rounding.
        return roots.map { start in
            var x = start
            for _ in 0..<3 {
                let value = ((x + c2) * x + c1) * x + c0
                let slope = (3 * x + 2 * c2) * x + c1
                guard abs(slope) > 1e-300 else { break }
                x -= value / slope
            }
            return x.isFinite ? x : start
        }
    }

    /// A unit vector `v` with `(m - lambda I) v` near zero: the cross product of the two rows of
    /// the matrix that are least parallel, or `nil` when they all are.
    private static func nullVector(of m: [Double], minus lambda: Double) -> [Double]? {
        var rows = m
        for i in 0..<3 { rows[i * 3 + i] -= lambda }
        func cross(_ i: Int, _ j: Int) -> [Double] {
            let a = Array(rows[(i * 3)..<(i * 3 + 3)])
            let b = Array(rows[(j * 3)..<(j * 3 + 3)])
            return [
                a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0],
            ]
        }
        var best: [Double]?
        var bestSize = 0.0
        for (i, j) in [(0, 1), (0, 2), (1, 2)] {
            let v = cross(i, j)
            let size = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).squareRoot()
            if size > bestSize {
                bestSize = size
                best = v.map { $0 / size }
            }
        }
        return bestSize > 1e-14 ? best : nil
    }

    // MARK: Refinement

    /// The five parameters the refinement moves: the centre, the logarithms of the axes, and the
    /// angle of the first.
    private typealias Parameters = [Double]

    /// Each point's first-order signed distance from the ellipse the parameters give.
    private static func residuals(
        _ q: Parameters, _ points: [SIMD2<Double>], about origin: SIMD2<Double>
    ) -> [Double] {
        let a = exp(q[2])
        let b = exp(q[3])
        let c = cos(q[4])
        let s = sin(q[4])
        return points.map { p in
            let dx = p.x - origin.x - q[0]
            let dy = p.y - origin.y - q[1]
            let u = c * dx + s * dy
            let v = -s * dx + c * dy
            let f = (u * u) / (a * a) + (v * v) / (b * b) - 1
            let gx = 2 * u / (a * a)
            let gy = 2 * v / (b * b)
            let size = (gx * gx + gy * gy).squareRoot()
            return size > 1e-12 ? f / size : -min(a, b)
        }
    }

    /// The ellipse moved to the least first-order squared distance from `points`, starting at
    /// `start`, or `nil` when the search runs off to a shape that is not one.
    static func refine(_ start: Ellipse, _ points: [SIMD2<Double>]) -> Ellipse? {
        // Work about the start's centre, so the coordinates are small.
        let origin = start.centre
        var q: Parameters = [0, 0, log(start.major), log(start.minor), start.angle]
        var current = residuals(q, points, about: origin)
        var cost = current.reduce(0) { $0 + $1 * $1 }
        var damping = 1e-3
        for _ in 0..<60 {
            // The Jacobian by central differences.
            var jacobian = [[Double]](repeating: [], count: 5)
            for k in 0..<5 {
                let step = k < 2 ? 1e-6 * max(start.major, 1e-3) : 1e-6
                var plus = q
                var minus = q
                plus[k] += step
                minus[k] -= step
                let up = residuals(plus, points, about: origin)
                let down = residuals(minus, points, about: origin)
                jacobian[k] = zip(up, down).map { ($0 - $1) / (2 * step) }
            }
            var normal = [Double](repeating: 0, count: 25)
            var gradient = [Double](repeating: 0, count: 5)
            for i in 0..<5 {
                for j in 0...i {
                    var sum = 0.0
                    for row in current.indices { sum += jacobian[i][row] * jacobian[j][row] }
                    normal[i * 5 + j] = sum
                    normal[j * 5 + i] = sum
                }
                var sum = 0.0
                for row in current.indices { sum += jacobian[i][row] * current[row] }
                gradient[i] = sum
            }
            var improved = false
            for _ in 0..<12 {
                var damped = normal
                for i in 0..<5 { damped[i * 5 + i] *= 1 + damping }
                for i in 0..<5 { damped[i * 5 + i] += 1e-18 }
                guard let step = DenseSolve.cholesky(damped, count: 5, rhs: [gradient])?.first
                else {
                    damping *= 10
                    continue
                }
                var next = q
                for k in 0..<5 { next[k] -= step[k] }
                guard next[2].isFinite, next[3].isFinite, abs(next[2] - next[3]) < 6 else {
                    damping *= 10
                    continue
                }
                let candidate = residuals(next, points, about: origin)
                let candidateCost = candidate.reduce(0) { $0 + $1 * $1 }
                if candidateCost.isFinite, candidateCost <= cost {
                    let change = cost - candidateCost
                    q = next
                    current = candidate
                    let finished = change <= 1e-14 * max(cost, 1e-30)
                    cost = candidateCost
                    damping = max(damping / 3, 1e-12)
                    improved = true
                    if finished { return canonical(from: q, origin) }
                    break
                }
                damping *= 4
            }
            if !improved { break }
        }
        return canonical(from: q, origin)
    }

    private static func canonical(from q: Parameters, _ origin: SIMD2<Double>) -> Ellipse? {
        guard q.allSatisfy(\.isFinite) else { return nil }
        return canonical(
            centre: SIMD2(origin.x + q[0], origin.y + q[1]), exp(q[2]), exp(q[3]), angle: q[4])
    }
}
