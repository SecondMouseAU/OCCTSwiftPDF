import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The cubic B-spline the curve fit builds: points, derivatives, curvature and arc length.
@Suite("B-spline")
struct BSplineTests {
    typealias P = SIMD2<Double>

    /// A quarter circle of radius `radius` as one Bezier curve, which is a cubic B-spline with
    /// no interior knot.
    static func quarter(radius: Double) -> BSpline2D {
        let k = 4.0 / 3.0 * tan(Double.pi / 8)
        return BSpline2D(
            control: [
                P(radius, 0), P(radius, k * radius), P(k * radius, radius), P(0, radius),
            ], interior: [])
    }

    @Test("the clamped knots and the ends")
    func ends() {
        let spline = BSpline2D(
            control: [P(0, 0), P(1, 2), P(2, -1), P(3, 1), P(4, 0)], interior: [0.5])
        #expect(spline.knots == [0, 0, 0, 0, 0.5, 1, 1, 1, 1])
        #expect(spline.interior == [0.5])
        #expect(spline.point(at: 0) == P(0, 0))
        #expect(spline.point(at: 1) == P(4, 0))
    }

    @Test("a straight spline has no curvature and the length of its line")
    func straight() {
        let spline = BSpline2D(
            control: [P(0, 0), P(1, 0), P(2, 0), P(3, 0)], interior: [])
        let mid = spline.point(at: 0.5)
        #expect(abs(mid.x - 1.5) < 1e-12 && abs(mid.y) < 1e-12)
        let d = spline.derivatives()
        for u in [0.1, 0.5, 0.9] { #expect(abs(d.curvature(u)) < 1e-12) }
        #expect(abs(spline.arcLengths(at: [0.5]).total - 3) < 1e-9)
    }

    @Test("a quarter circle's curvature is the circle's, and its length is a quarter turn")
    func quarterCircle() {
        let radius = 25.0
        let spline = Self.quarter(radius: radius)
        let d = spline.derivatives()
        for u in [0.0, 0.25, 0.5, 0.75, 1.0] {
            // Counterclockwise is positive. The Bezier is within 3e-4 of the circle in position,
            // but its curvature is 2 per cent high at the ends.
            #expect(abs(d.curvature(u) * radius - 1) < 0.025)
        }
        let lengths = spline.arcLengths(at: [0, 0.5, 1])
        #expect(abs(lengths.total - radius * .pi / 2) < 1e-2)
        #expect(lengths.lengths[0] == 0)
        #expect(abs(lengths.lengths[1] - lengths.total / 2) < 1e-2)
        #expect(abs(lengths.lengths[2] - lengths.total) < 1e-12)
    }
}
