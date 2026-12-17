import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The test of whether points lie on one circle, and the radius's uncertainty.
@Suite("Circle test")
struct CircleTestTests {
    typealias P = SIMD2<Double>

    /// Points of an arc, with the arc length of each from the first.
    static func arc(
        radius: Double, sweepDeg: Double, count: Int, centre: P = P(40, -15)
    ) -> (points: [P], positions: [Double], length: Double) {
        let points = CircleFitTests.points(
            centre: centre, radius: radius, from: 15, sweep: sweepDeg, count: count)
        let step = radius * sweepDeg * Double.pi / 180 / Double(count - 1)
        return (points, (0..<count).map { Double($0) * step }, step * Double(count - 1))
    }

    /// Points of an ellipse's arc, with the arc length of each from the first, by dense chords.
    static func ellipse(
        a: Double, b: Double, sweepDeg: Double, count: Int
    ) -> (points: [P], positions: [Double], length: Double) {
        func at(_ degrees: Double) -> P {
            let t = degrees * Double.pi / 180
            return P(a * cos(t), b * sin(t))
        }
        let dense = 4000
        var length = [0.0]
        var previous = at(0)
        for k in 1...dense {
            let point = at(sweepDeg * Double(k) / Double(dense))
            let d = point - previous
            length.append(length[k - 1] + (d.x * d.x + d.y * d.y).squareRoot())
            previous = point
        }
        var points: [P] = []
        var positions: [Double] = []
        for k in 0..<count {
            let index = k * dense / (count - 1)
            points.append(at(sweepDeg * Double(index) / Double(dense)))
            positions.append(length[index])
        }
        return (points, positions, length[dense])
    }

    /// A standard normal draw.
    static func gaussian(_ generator: inout PDF.CurveStudy.Generator) -> Double {
        let u = Double.random(in: 1e-12..<1, using: &generator)
        let v = Double.random(in: 0..<1, using: &generator)
        return (-2 * log(u)).squareRoot() * cos(2 * Double.pi * v)
    }

    @Test("points on a circle: no cubic or quartic term, no change of curvature")
    func exact() throws {
        let data = Self.arc(radius: 30, sweepDeg: 120, count: 30)
        let test = try #require(
            CircleTest.run(
                points: data.points, positions: data.positions, length: data.length, sigma: 0.01))
        #expect(abs(test.circle.radius - 30) < 1e-9)
        #expect(test.maxResidual < 1e-9)
        #expect(test.chiSquare < 1e-6)
        #expect(test.curvatureVariation < 1e-6)
        #expect(test.points == 30 && test.coincident == 0)
        #expect(abs(test.sweep - 120 * Double.pi / 180) < 1e-9)
    }

    @Test("an ellipse of aspect 0.8 is not a circle, at the noise of a coarse writer")
    func ellipse() throws {
        let data = Self.ellipse(a: 30, b: 24, sweepDeg: 110, count: 40)
        let sigma = 0.0212 / 12.0.squareRoot()
        let test = try #require(
            CircleTest.run(
                points: data.points, positions: data.positions, length: data.length, sigma: sigma))
        #expect(test.chiSquare > 9.21)
        #expect(test.curvatureVariation > 0.05)
    }

    @Test("the radius's sigma is the noise over the square root of the points, round a circle")
    func wholeCircle() throws {
        let data = Self.arc(radius: 10, sweepDeg: 360, count: 65)
        // The last point is the first again: take it away so the points are even.
        let points = Array(data.points.dropLast())
        let positions = Array(data.positions.dropLast())
        let test = try #require(
            CircleTest.run(
                points: points, positions: positions, length: data.length, sigma: 0.01))
        // Round a whole circle the radius is the mean distance: sigma over root n.
        #expect(abs(test.radiusSigma - 0.01 / 64.0.squareRoot()) < 0.01 / 64.0.squareRoot() * 0.05)
        // A quarter of it has far less hold on the radius.
        let quarter = Self.arc(radius: 10, sweepDeg: 90, count: 17)
        let short = try #require(
            CircleTest.run(
                points: quarter.points, positions: quarter.positions, length: quarter.length,
                sigma: 0.01))
        #expect(short.radiusSigma > 5 * test.radiusSigma)
    }

    @Test("the radius error over its sigma is about one, over many noisy placements")
    func calibration() throws {
        var generator = PDF.CurveStudy.Generator(state: 11)
        let sigma = 0.01
        var squares = 0.0
        var trials = 0
        var ratios: [Double] = []
        for _ in 0..<400 {
            var data = Self.arc(radius: 30, sweepDeg: 120, count: 24)
            for index in data.points.indices {
                data.points[index] += P(
                    sigma * Self.gaussian(&generator), sigma * Self.gaussian(&generator))
            }
            guard
                let test = CircleTest.run(
                    points: data.points, positions: data.positions, length: data.length,
                    sigma: sigma)
            else { continue }
            let ratio = (test.circle.radius - 30) / test.radiusSigma
            squares += ratio * ratio
            ratios.append(abs(ratio))
            trials += 1
        }
        try #require(trials == 400)
        let rms = (squares / Double(trials)).squareRoot()
        // The standard error of an rms over 400 draws is 3.5 per cent: allow five of those.
        #expect(rms > 0.82 && rms < 1.18)
        ratios.sort()
        // The median of |z| for a normal is 0.674.
        #expect(ratios[ratios.count / 2] > 0.55 && ratios[ratios.count / 2] < 0.8)
    }

    @Test("a repeated vertex is one measurement: the test reads the chain without it")
    func repeated() throws {
        var generator = PDF.CurveStudy.Generator(state: 5)
        var data = Self.arc(radius: 20, sweepDeg: 100, count: 24)
        for index in data.points.indices {
            data.points[index] += P(
                0.01 * Self.gaussian(&generator), 0.01 * Self.gaussian(&generator))
        }
        let again = Self.repeating(data, [2, 8, 14, 20])
        let plain = try #require(
            CircleTest.run(
                points: data.points, positions: data.positions, length: data.length, sigma: 0.01))
        let doubled = try #require(
            CircleTest.run(
                points: again.points, positions: again.positions, length: data.length,
                sigma: 0.01))
        #expect(doubled.coincident == again.points.count - data.points.count)
        #expect(doubled.coincident == 4)
        #expect(doubled.points == plain.points)
        #expect(doubled.circle == plain.circle)
        #expect(doubled.chiSquare == plain.chiSquare)
        #expect(doubled.radiusSigma == plain.radiusSigma)
        #expect(doubled.curvatureVariation == plain.curvatureVariation)
    }

    /// The points with each one of `indices` written again right after itself.
    static func repeating(
        _ data: (points: [P], positions: [Double], length: Double), _ indices: Set<Int>
    ) -> (points: [P], positions: [Double]) {
        var points: [P] = []
        var positions: [Double] = []
        for index in data.points.indices {
            let times = indices.contains(index) ? 2 : 1
            for _ in 0..<times {
                points.append(data.points[index])
                positions.append(data.positions[index])
            }
        }
        return (points, positions)
    }

    @Test("too few distinct points, no length and no noise give no test")
    func refused() {
        let seven = Self.arc(radius: 20, sweepDeg: 90, count: 7)
        #expect(
            CircleTest.run(
                points: seven.points, positions: seven.positions, length: seven.length, sigma: 0.01)
                == nil)
        // Eight distinct points are enough, however many times each is written.
        let eight = Self.arc(radius: 20, sweepDeg: 90, count: 8)
        let again = Self.repeating(eight, [0, 3, 7])
        #expect(again.points.count == 11)
        let kept = CircleTest.run(
            points: again.points, positions: again.positions, length: eight.length, sigma: 0.01)
        #expect(kept?.points == 8 && kept?.coincident == 3)
        // Nine written, seven distinct: not enough.
        let base = Self.arc(radius: 20, sweepDeg: 90, count: 7)
        let short = Self.repeating(base, [0, 1])
        #expect(short.points.count == 9)
        #expect(
            CircleTest.run(
                points: short.points, positions: short.positions, length: base.length, sigma: 0.01)
                == nil)
        #expect(
            CircleTest.run(
                points: eight.points, positions: eight.positions, length: 0, sigma: 0.01) == nil)
        #expect(
            CircleTest.run(
                points: eight.points, positions: eight.positions, length: eight.length, sigma: 0)
                == nil)
    }
}
