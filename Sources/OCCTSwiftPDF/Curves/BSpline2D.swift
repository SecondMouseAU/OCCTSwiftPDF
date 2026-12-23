// BSpline2D.swift
// OCCTSwiftPDF
//
// A clamped cubic B-spline in the plane: its points, derivatives, curvature and arc length. This is
// what a chain of curves and chords is fitted with, so that what one writer cut into many pieces is
// one smooth curve whose curvature can be read.

import Foundation

/// A clamped cubic B-spline in the plane, over the parameter 0 to 1.
struct BSpline2D: Equatable, Sendable {
    static let degree = 3

    /// The knots: four zeros, the interior knots in increasing order, four ones.
    var knots: [Double]
    var control: [SIMD2<Double>]

    /// The spline with these control points and the knots strictly between 0 and 1.
    ///
    /// `interior.count + 4` must equal `control.count`.
    init(control: [SIMD2<Double>], interior: [Double]) {
        precondition(control.count == interior.count + Self.degree + 1)
        self.control = control
        knots =
            [Double](repeating: 0, count: Self.degree + 1) + interior
            + [Double](repeating: 1, count: Self.degree + 1)
    }

    /// The knots strictly inside the parameter range.
    var interior: [Double] {
        Array(knots[(Self.degree + 1)..<(knots.count - Self.degree - 1)])
    }

    /// The index `k` with `knots[k] <= u < knots[k + 1]`, held to the spans that have length.
    static func span(of u: Double, knots: [Double], count n: Int, degree p: Int) -> Int {
        if u >= knots[n] { return n - 1 }
        if u <= knots[p] { return p }
        var low = p
        var high = n
        while high - low > 1 {
            let middle = (low + high) / 2
            if u < knots[middle] { high = middle } else { low = middle }
        }
        return low
    }

    /// The four cubic basis functions that are not zero at `u`, for the span `span`; they weigh
    /// the control points `span - 3` to `span`.
    func basis(span: Int, at u: Double) -> SIMD4<Double> {
        var values = SIMD4<Double>(1, 0, 0, 0)
        var left = SIMD4<Double>(repeating: 0)
        var right = SIMD4<Double>(repeating: 0)
        for j in 1...3 {
            left[j] = u - knots[span + 1 - j]
            right[j] = knots[span + j] - u
            var saved = 0.0
            for r in 0..<j {
                let denominator = right[r + 1] + left[j - r]
                let part = denominator != 0 ? values[r] / denominator : 0
                values[r] = saved + right[r + 1] * part
                saved = left[j - r] * part
            }
            values[j] = saved
        }
        return values
    }

    /// De Boor's evaluation of the B-spline of the given degree, knots and control points.
    static func evaluate(
        degree p: Int, knots: [Double], control: [SIMD2<Double>], at u: Double
    ) -> SIMD2<Double> {
        let n = control.count
        let k = span(of: u, knots: knots, count: n, degree: p)
        var d: [SIMD2<Double>] = (0...p).map { control[$0 + k - p] }
        if p > 0 {
            for r in 1...p {
                for j in stride(from: p, through: r, by: -1) {
                    let left = knots[j + k - p]
                    let denominator = knots[j + 1 + k - r] - left
                    let alpha = denominator > 0 ? (u - left) / denominator : 0
                    d[j] = (1 - alpha) * d[j - 1] + alpha * d[j]
                }
            }
        }
        return d[p]
    }

    /// The B-spline of one degree less that is this one's derivative.
    private static func derivative(
        degree p: Int, knots: [Double], control: [SIMD2<Double>]
    ) -> (knots: [Double], control: [SIMD2<Double>]) {
        var out: [SIMD2<Double>] = []
        out.reserveCapacity(control.count - 1)
        for i in 0..<(control.count - 1) {
            let span = knots[i + p + 1] - knots[i + 1]
            let factor = span > 0 ? Double(p) / span : 0
            out.append(factor * (control[i + 1] - control[i]))
        }
        return (Array(knots[1..<(knots.count - 1)]), out)
    }

    /// The point, first and second derivatives (with respect to the parameter) of the spline,
    /// built once for repeated evaluation.
    struct Derivatives: Sendable {
        var spline: BSpline2D
        var first: (knots: [Double], control: [SIMD2<Double>])
        var second: (knots: [Double], control: [SIMD2<Double>])

        func point(_ u: Double) -> SIMD2<Double> {
            BSpline2D.evaluate(
                degree: 3, knots: spline.knots, control: spline.control, at: u)
        }

        func velocity(_ u: Double) -> SIMD2<Double> {
            BSpline2D.evaluate(degree: 2, knots: first.knots, control: first.control, at: u)
        }

        func acceleration(_ u: Double) -> SIMD2<Double> {
            BSpline2D.evaluate(degree: 1, knots: second.knots, control: second.control, at: u)
        }

        /// The signed curvature at `u`, positive turning counterclockwise, or 0 where the
        /// speed is nearly nothing.
        func curvature(_ u: Double) -> Double {
            let v = velocity(u)
            let a = acceleration(u)
            let speed2 = v.x * v.x + v.y * v.y
            guard speed2 > 1e-24 else { return 0 }
            return (v.x * a.y - v.y * a.x) / (speed2 * speed2.squareRoot())
        }
    }

    func derivatives() -> Derivatives {
        let first = Self.derivative(degree: 3, knots: knots, control: control)
        let second = Self.derivative(degree: 2, knots: first.knots, control: first.control)
        return Derivatives(spline: self, first: first, second: second)
    }

    func point(at u: Double) -> SIMD2<Double> {
        Self.evaluate(degree: 3, knots: knots, control: control, at: u)
    }

    /// The arc length from the start to each of `parameters` (increasing), and in all, by
    /// integrating the speed with Simpson's rule over `steps` equal steps of the parameter.
    func arcLengths(at parameters: [Double], steps: Int = 256) -> (lengths: [Double], total: Double)
    {
        let d = derivatives()
        let h = 1.0 / Double(steps)
        // Cumulative length at each step boundary.
        var cumulative = [Double](repeating: 0, count: steps + 1)
        func speed(_ u: Double) -> Double {
            let v = d.velocity(u)
            return (v.x * v.x + v.y * v.y).squareRoot()
        }
        var previous = speed(0)
        for i in 1...steps {
            let u0 = Double(i - 1) * h
            let middle = speed(u0 + h / 2)
            let end = speed(Double(i) * h)
            cumulative[i] = cumulative[i - 1] + h / 6 * (previous + 4 * middle + end)
            previous = end
        }
        let lengths = parameters.map { u -> Double in
            let position = min(max(u, 0), 1) / h
            let i = min(Int(position), steps - 1)
            let fraction = position - Double(i)
            return cumulative[i] + fraction * (cumulative[i + 1] - cumulative[i])
        }
        return (lengths, cumulative[steps])
    }
}
