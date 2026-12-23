import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The cubic B-spline fitted to points by sampling.
@Suite("B-spline fit")
struct BSplineFitTests {
    typealias P = SIMD2<Double>

    static func arc(radius: Double, sweepDeg: Double, count: Int) -> [P] {
        CircleFitTests.points(
            centre: P(40, -15), radius: radius, from: 20, sweep: sweepDeg, count: count)
    }

    @Test("an arc is one spline within the tolerance, with few control points")
    func arc() throws {
        let points = Self.arc(radius: 20, sweepDeg: 120, count: 60)
        let fit = try #require(BSplineFit.fit(points, tolerance: 0.002))
        #expect(fit.maxError <= 0.002)
        #expect(fit.spline.control.count <= 8)
        #expect(fit.points == points)
        #expect(fit.spline.point(at: 0) == points[0])
        #expect(fit.spline.point(at: 1) == points[points.count - 1])
        // Its length is the arc's, to a part in a thousand.
        let length = 20 * 120 * Double.pi / 180
        #expect(abs(fit.spline.arcLengths(at: []).total - length) < length * 1e-3)
    }

    @Test("collinear points are one spline of four control points")
    func line() throws {
        var points: [P] = []
        for k in 0..<12 { points.append(P(Double(k), 2 * Double(k) + 1)) }
        let fit = try #require(BSplineFit.fit(points, tolerance: 1e-6))
        #expect(fit.spline.control.count == 4)
        #expect(fit.maxError < 1e-9)
    }

    @Test("repeated vertices are fitted as one, and the points kept say which")
    func repeated() throws {
        let points = Self.arc(radius: 20, sweepDeg: 120, count: 40)
        var doubled: [P] = []
        for (index, point) in points.enumerated() {
            doubled.append(point)
            // Every third vertex twice, and the end three times.
            if index % 3 == 0 { doubled.append(point) }
            if index == points.count - 1 { doubled.append(point) }
        }
        let plain = try #require(BSplineFit.fit(points, tolerance: 0.002))
        let fit = try #require(BSplineFit.fit(doubled, tolerance: 0.002))
        #expect(fit.points == points)
        #expect(fit.parameters.count == points.count && fit.errors.count == points.count)
        #expect(fit.parameters == plain.parameters)
        #expect(fit.spline == plain.spline)
        #expect(fit.maxError <= 0.002)
        for pair in zip(fit.parameters, fit.parameters.dropFirst()) {
            #expect(pair.0 < pair.1)
        }
    }

    @Test("under four distinct points, or no length, is nothing to fit")
    func tooFew() {
        let three: [P] = [P(0, 0), P(1, 1), P(2, 0)]
        #expect(BSplineFit.fit(three, tolerance: 0.01) == nil)
        // Five points, but three distinct.
        let repeated: [P] = [P(0, 0), P(0, 0), P(1, 1), P(1, 1), P(2, 0)]
        #expect(BSplineFit.fit(repeated, tolerance: 0.01) == nil)
        let same = [P](repeating: P(4, 4), count: 9)
        #expect(BSplineFit.fit(same, tolerance: 0.01) == nil)
        #expect(BSplineFit.fit([], tolerance: 0.01) == nil)
    }

    @Test("the control point cap stops the search, and the error says the tolerance was not met")
    func capped() throws {
        var wave: [P] = []
        for k in 0..<80 { wave.append(P(Double(k) * 0.5, 3 * sin(Double(k) * 0.4))) }
        let fit = try #require(BSplineFit.fit(wave, tolerance: 1e-9, maximumControlPoints: 7))
        #expect(fit.spline.control.count <= 7)
        #expect(fit.maxError > 1e-9)
    }
}
