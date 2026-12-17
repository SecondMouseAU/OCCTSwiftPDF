import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The least-squares ellipse under the ellipse recovery.
@Suite("Ellipse fit")
struct EllipseFitTests {
    /// Points of `ellipse` at parameters `from` to `from + sweep` (degrees).
    static func points(
        _ ellipse: Ellipse, from start: Double, sweep: Double, count: Int
    ) -> [SIMD2<Double>] {
        (0..<count).map { k in
            let t = (start + sweep * Double(k) / Double(count - 1)) * .pi / 180
            return ellipse.point(atParameter: t)
        }
    }

    static let sample = Ellipse(
        centre: SIMD2(120, -40), major: 30, minor: 18, angle: 35 * .pi / 180)

    @Test("points on an ellipse give that ellipse back")
    func exact() throws {
        let fit = try #require(
            Ellipse.fitting(Self.points(Self.sample, from: 10, sweep: 340, count: 60)))
        #expect(abs(fit.major - 30) < 1e-7 && abs(fit.minor - 18) < 1e-7)
        #expect(abs(fit.centre.x - 120) < 1e-7 && abs(fit.centre.y + 40) < 1e-7)
        #expect(abs(fit.angle - 35 * .pi / 180) < 1e-7)
    }

    @Test("an arc of 150 degrees is enough, far from the origin")
    func arc() throws {
        let far = Ellipse(
            centre: SIMD2(800, 600), major: 50, minor: 30, angle: 100 * .pi / 180)
        let fit = try #require(Ellipse.fitting(Self.points(far, from: 20, sweep: 150, count: 30)))
        #expect(abs(fit.major - 50) < 1e-5 && abs(fit.minor - 30) < 1e-5)
        #expect(abs(fit.centre.x - 800) < 1e-5 && abs(fit.centre.y - 600) < 1e-5)
    }

    @Test("an ellipse given with the axes the other way round has the major axis first")
    func canonical() throws {
        let tall = Ellipse.canonical(centre: SIMD2(0, 0), 10, 25, angle: 0)
        #expect(tall.major == 25 && tall.minor == 10)
        #expect(abs(tall.angle - .pi / 2) < 1e-12)
        let fit = try #require(Ellipse.fitting(Self.points(tall, from: 0, sweep: 330, count: 40)))
        #expect(abs(fit.major - 25) < 1e-7 && abs(fit.minor - 10) < 1e-7)
        #expect(abs(fit.angle - .pi / 2) < 1e-7)
    }

    @Test("noise on the points moves the axes by about the noise, not more")
    func noisy() throws {
        var points = Self.points(Self.sample, from: 0, sweep: 360, count: 80)
        for index in points.indices {
            let sign = index % 2 == 0 ? 1.0 : -1.0
            let outward = points[index] - Self.sample.centre
            let size = (outward.x * outward.x + outward.y * outward.y).squareRoot()
            points[index] += sign * 0.005 * outward / size
        }
        let fit = try #require(Ellipse.fitting(points))
        #expect(abs(fit.major - 30) < 0.01 && abs(fit.minor - 18) < 0.01)
        for point in points { #expect(abs(fit.deviation(of: point)) <= 0.0055) }
    }

    @Test("the distance of a point from an ellipse is exact")
    func deviation() {
        let ellipse = Ellipse(centre: SIMD2(0, 0), major: 10, minor: 5, angle: 0)
        // On the major axis, 2 outside, and 2 inside.
        #expect(abs(ellipse.deviation(of: SIMD2(12, 0)) - 2) < 1e-9)
        #expect(abs(ellipse.deviation(of: SIMD2(8, 0)) + 2) < 1e-9)
        #expect(abs(ellipse.deviation(of: SIMD2(0, -6.5)) - 1.5) < 1e-9)
        // The first-order distance is the same to a part in a thousand near the curve.
        let near = ellipse.point(atParameter: 1) * 1.001
        #expect(abs(ellipse.deviation(of: near) - ellipse.approximateDeviation(of: near)) < 1e-4)
    }

    @Test("the parameter of a point runs counterclockwise from the major axis")
    func parameter() {
        let ellipse = Ellipse(centre: SIMD2(5, 5), major: 8, minor: 3, angle: .pi / 2)
        // The major axis points up, so parameter 0 is above the centre and pi / 2 to its left.
        #expect(abs(ellipse.parameter(of: SIMD2(5, 13)) - 0) < 1e-12)
        #expect(abs(ellipse.parameter(of: SIMD2(2, 5)) - .pi / 2) < 1e-12)
        let p = ellipse.point(atParameter: 2.2)
        #expect(abs(ellipse.parameter(of: p) - 2.2) < 1e-12)
    }

    @Test("collinear points and too few points are not an ellipse")
    func degenerate() {
        var line: [SIMD2<Double>] = []
        for k in 0..<10 { line.append(SIMD2(Double(k), 2 * Double(k) + 1)) }
        #expect(Ellipse.fitting(line) == nil)
        #expect(Ellipse.fitting(Array(line.prefix(4))) == nil)
        #expect(Ellipse.fitting([]) == nil)
    }
}
