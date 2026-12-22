import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A spline smoothed from chords is held between their ends too, not only at them.
@Suite("Chord stand-off")
struct ChordStandOffTests {
    typealias P = ArcShapes.P

    /// A sine wave of `waves` wavelengths, flattened as a CAD's PDF writer flattens a curve.
    ///
    /// Each chord is as long as keeps it within `deflection` of the curve, at most `longest`, so
    /// that the bends have short chords and the flats long ones. Sizes are in millimetres on the
    /// paper.
    static func flattenedWave(
        amplitude: Double, wavelength: Double, waves: Double, deflection: Double = 0.005,
        longest: Double = 6, phase: Double = 0
    ) -> [ArcElement] {
        let k = 2 * Double.pi / wavelength
        var points: [P] = []
        var x = phase * wavelength
        while x < wavelength * (phase + waves) {
            points.append(P(40 + x, 100 + amplitude * sin(k * x)) * (72 / 25.4))
            let slope = amplitude * k * cos(k * x)
            let speed = (1 + slope * slope).squareRoot()
            let curvature = abs(amplitude * k * k * sin(k * x)) / (speed * speed * speed)
            x += min(longest, (8 * deflection / max(curvature, 1e-9)).squareRoot()) / speed
        }
        return zip(points, points.dropFirst()).map { .line($0, $1) }
    }

    /// The farthest a point of the drawing's splines is from the chords, in millimetres on the
    /// paper; 0 where there is no spline.
    static func farthest(_ fitted: PDF.FittedDrawing, from chords: [ArcElement]) -> Double {
        let ends = chords.map(\.start) + [chords[chords.count - 1].end]
        let source = ends.map { DXF.Point2($0.x * 25.4 / 72, $0.y * 25.4 / 72) }
        var worst = 0.0
        for spline in SplineChainTests.splines(fitted.drawing) {
            for p in spline.flattened(tolerance: 0.0005) {
                worst = max(
                    worst, SplineChainTests.distance(DXF.Point2(p.x, p.y), from: source))
            }
        }
        return worst
    }

    @Test("a fit that swings away between two vertices a long chord apart is not drawn")
    func swingBetweenVertices() throws {
        // Fitted to the vertices alone, this run's spline is within 0.0015 mm of each of them and
        // over 100 mm from the chords between two.
        let chords = Self.flattenedWave(
            amplitude: 5, wavelength: 20, waves: 1.75, longest: 4, phase: 0.375)
        #expect(chords.count == 74)
        let fitted = try TypedRecoveryTests.fitted(chords)
        // The run is still drawn, as lines or as a spline held to them, and not left out.
        #expect(!fitted.drawing.entities.isEmpty)
        // A curve through the vertices stands off a chord by its sagitta, here under 0.1 mm.
        #expect(Self.farthest(fitted, from: chords) < 0.1)
    }

    @Test("maxError bounds the spline's distance from the chords over its whole length")
    func maxErrorBoundsTheWhole() throws {
        let chords = Self.flattenedWave(amplitude: 8, wavelength: 30, waves: 1.5)
        let fitted = try TypedRecoveryTests.fitted(chords)
        let chain = try #require(fitted.chains.first)
        #expect(fitted.chains.count == 1 && chain.input == .lines)
        let farthest = Self.farthest(fitted, from: chords)
        // The sagitta of the long chords, far over the tolerance of a vertex.
        #expect(farthest > 0.01 && farthest < 0.1)
        #expect(chain.maxError >= farthest - 0.0005)
        #expect(chain.maxError < farthest + 0.002)
    }

    @Test("the bound is the distance of a spline that bulges from its one chord")
    func boundOfABulge() {
        // A cubic from (0, 0) to (10, 0) with both handles 4 up is 3 high at its middle.
        let spline = BSpline2D(
            control: [SIMD2(0, 0), SIMD2(3, 4), SIMD2(7, 4), SIMD2(10, 0)], interior: [])
        let chord = [SIMD2<Double>(0, 0), SIMD2(10, 0)]
        let high = ChordStandOff.largest(
            of: spline, over: chord, at: [0, 1], allowing: [0], resolution: 1e-6)
        #expect(abs(high - 3) < 1e-5)
        let allowed = ChordStandOff.largest(
            of: spline, over: chord, at: [0, 1], allowing: [1], resolution: 1e-6)
        #expect(abs(allowed - 2) < 1e-5)
    }

    @Test("a chord may stand off by a quarter of its length times the turn at its ends")
    func sagittae() {
        // Three chords of a circle of radius 10, 20 degrees each.
        let step = Double.pi / 9
        let points = (0...3).map { index -> SIMD2<Double> in
            let angle = Double(index) * step
            return SIMD2(10 * cos(angle), 10 * sin(angle))
        }
        let chord = 20 * sin(step / 2)
        let sagitta = 10 * (1 - cos(step / 2))
        let allowances = ChordStandOff.sagittae(of: points, turnLimit: 3)
        #expect(allowances.count == 3)
        for allowed in allowances {
            #expect(abs(allowed - chord * step / 4) < 1e-12)
            #expect(allowed > sagitta && allowed < 2.1 * sagitta)
        }
        // A turn over the limit counts as the limit.
        let limited = ChordStandOff.sagittae(of: points, turnLimit: 0.1)
        #expect(limited.count == 3)
        for allowed in limited {
            #expect(abs(allowed - chord * 0.1 / 4) < 1e-12)
        }
    }
}
