// BSplineFit.swift
// OCCTSwiftPDF
//
// A least-squares cubic B-spline through ordered points, found by sampling: the points (a repeated
// vertex counted once) are given chord-length parameters, the spline is fitted with its ends held
// on the first and last point, the parameters are corrected to the nearest point of the spline,
// and a knot is added where the spline is farthest from the points until it is within the
// tolerance everywhere.
//
// It is the spike's own fit, used by `CurveStudy`. A chain of exact Bezier curves is not run
// through it: it needs more control points than the curves have (`BezierChain` is exact).

import Foundation

enum BSplineFit {
    struct Result: Sendable {
        var spline: BSpline2D
        /// The points fitted: those given, less any that repeat the one before.
        var points: [SIMD2<Double>]
        /// The parameter of each of ``points``, corrected to its nearest point on the spline.
        var parameters: [Double]
        /// The distance of each of ``points`` from the spline.
        var errors: [Double]
        var maxError: Double
        var rmsError: Double
    }

    /// The spline through `points` that stays within `tolerance` of every one of them, with as few
    /// control points as the knot search finds, at most `maximumControlPoints`; `nil` if there are
    /// fewer than four distinct points or they do not span a length.
    ///
    /// A point within ``DistinctPoints/coincidence`` of the one before it is left out, so a
    /// repeated vertex neither makes a step of no length nor counts twice; ``Result/points`` are
    /// the ones kept.
    ///
    /// When the cap stops the search the best spline so far is returned, and its `maxError` says
    /// that it did not reach the tolerance.
    static func fit(
        _ given: [SIMD2<Double>], tolerance: Double, maximumControlPoints: Int = 48
    ) -> Result? {
        let points = DistinctPoints.of(given).points
        guard points.count >= 4, let first = points.first, let last = points.last else {
            return nil
        }
        var parameters = chordParameters(points)
        guard parameters.last ?? 0 > 0 else { return nil }
        var interior: [Double] = []
        var best: Result?
        while true {
            let n = interior.count + 4
            // An unknown needs a point: stop before the system is under-determined.
            guard n <= maximumControlPoints, n - 2 <= points.count - 2 else { break }
            var result: Result?
            for _ in 0..<3 {
                guard
                    let control = solve(
                        points, parameters, interior: interior, first: first, last: last)
                else { break }
                let spline = BSpline2D(control: control, interior: interior)
                let projected = project(points, onto: spline, from: parameters)
                parameters = projected.parameters
                result = Result(
                    spline: spline, points: points, parameters: parameters,
                    errors: projected.errors,
                    maxError: projected.errors.max() ?? 0,
                    rmsError: (projected.errors.reduce(0) { $0 + $1 * $1 }
                        / Double(points.count)).squareRoot())
            }
            guard let result else { break }
            best = result
            if result.maxError <= tolerance { break }
            guard let knot = nextKnot(result, interior: interior) else { break }
            interior.append(knot)
            interior.sort()
        }
        return best
    }

    /// Chord-length parameters from 0 to 1, or all zero if the points have no length.
    static func chordParameters(_ points: [SIMD2<Double>]) -> [Double] {
        var out = [Double](repeating: 0, count: points.count)
        for i in 1..<points.count {
            let d = points[i] - points[i - 1]
            out[i] = out[i - 1] + (d.x * d.x + d.y * d.y).squareRoot()
        }
        let total = out[points.count - 1]
        guard total > 0 else { return out }
        return out.map { $0 / total }
    }

    /// The control points that minimise the summed squared distance of the spline at
    /// `parameters` from `points`, with the first and last control points held on `first` and
    /// `last`.
    private static func solve(
        _ points: [SIMD2<Double>], _ parameters: [Double], interior: [Double],
        first: SIMD2<Double>, last: SIMD2<Double>
    ) -> [SIMD2<Double>]? {
        let n = interior.count + 4
        let m = n - 2
        let shape = BSpline2D(
            control: [SIMD2<Double>](repeating: .zero, count: n), interior: interior)
        var a = [Double](repeating: 0, count: m * m)
        var bx = [Double](repeating: 0, count: m)
        var by = [Double](repeating: 0, count: m)
        for (point, u) in zip(points, parameters) {
            let span = BSpline2D.span(of: u, knots: shape.knots, count: n, degree: 3)
            let basis = shape.basis(span: span, at: u)
            var target = point
            for k in 0..<4 {
                let index = span - 3 + k
                if index == 0 { target -= basis[k] * first }
                if index == n - 1 { target -= basis[k] * last }
            }
            for k in 0..<4 {
                let row = span - 3 + k - 1
                guard row >= 0, row < m else { continue }
                bx[row] += basis[k] * target.x
                by[row] += basis[k] * target.y
                for l in 0..<4 {
                    let column = span - 3 + l - 1
                    guard column >= 0, column < m else { continue }
                    a[row * m + column] += basis[k] * basis[l]
                }
            }
        }
        // A span with little data leaves the system nearly singular: a small ridge solves it.
        var trace = 0.0
        for i in 0..<m { trace += a[i * m + i] }
        for i in 0..<m { a[i * m + i] += 1e-10 * trace / Double(m) }
        guard let solved = DenseSolve.cholesky(a, count: m, rhs: [bx, by]) else { return nil }
        var control: [SIMD2<Double>] = [first]
        for i in 0..<m { control.append(SIMD2(solved[0][i], solved[1][i])) }
        control.append(last)
        return control
    }

    /// Each point's parameter moved to the nearest point of the spline (Newton's steps on the
    /// foot point), and its distance from there.
    private static func project(
        _ points: [SIMD2<Double>], onto spline: BSpline2D, from parameters: [Double]
    ) -> (parameters: [Double], errors: [Double]) {
        let d = spline.derivatives()
        var out = parameters
        var errors = [Double](repeating: 0, count: points.count)
        for i in points.indices {
            var u = parameters[i]
            for _ in 0..<4 {
                let p = d.point(u) - points[i]
                let v = d.velocity(u)
                let a = d.acceleration(u)
                let numerator = p.x * v.x + p.y * v.y
                let denominator = v.x * v.x + v.y * v.y + p.x * a.x + p.y * a.y
                guard abs(denominator) > 1e-18 else { break }
                let next = min(max(u - numerator / denominator, 0), 1)
                if abs(next - u) < 1e-12 {
                    u = next
                    break
                }
                u = next
            }
            out[i] = u
            let p = d.point(u) - points[i]
            errors[i] = (p.x * p.x + p.y * p.y).squareRoot()
        }
        return (out, errors)
    }

    /// Where to put the next knot: in the span with the largest error, at the middle of the
    /// parameters of the points in it; `nil` if no span has two points to divide.
    private static func nextKnot(_ result: Result, interior: [Double]) -> Double? {
        let edges = [0.0] + interior + [1.0]
        var byError: [(error: Double, span: Int)] = []
        var members = [[Double]](repeating: [], count: edges.count - 1)
        var worst = [Double](repeating: 0, count: edges.count - 1)
        for (u, error) in zip(result.parameters, result.errors) {
            var span = 0
            while span < edges.count - 2 && u >= edges[span + 1] { span += 1 }
            members[span].append(u)
            worst[span] = max(worst[span], error)
        }
        for span in worst.indices { byError.append((worst[span], span)) }
        byError.sort { $0.error > $1.error }
        for (_, span) in byError {
            let inside = members[span].sorted()
            guard inside.count >= 2 else { continue }
            let knot = inside[inside.count / 2]
            if knot - edges[span] > 1e-6 && edges[span + 1] - knot > 1e-6 { return knot }
            let middle = (edges[span] + edges[span + 1]) / 2
            if edges[span + 1] - edges[span] > 2e-6 { return middle }
        }
        return nil
    }
}
