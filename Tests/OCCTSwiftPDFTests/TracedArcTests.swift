import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Arc recovery on a drawing traced from a picture: vertices on a pixel grid, chords of unequal
/// length, and the floor that keeps a bow of a few pixels from being called an arc.
@Suite("Traced arcs")
struct TracedArcTests {
    typealias P = ArcShapes.P

    /// The size of a pixel, in millimetres on the paper: a page scanned at about 125 to the inch.
    static let pixel = 0.2
    /// Points to the millimetre: the test pages are written in points.
    static let points = 72 / 25.4

    /// An arc as a tracer leaves it, in points.
    ///
    /// Chords of unequal steps, cycling through `stepsDeg`, with their ends rounded to the pixel
    /// grid.
    static func tracedArc(
        centre: P, radius: Double, from start: Double, sweep: Double,
        stepsDeg: [Double] = [7, 11, 5, 13, 8], pixel: Double = TracedArcTests.pixel
    ) -> [ArcElement] {
        func snapped(_ degrees: Double) -> P {
            let p = ArcShapes.point(centre, radius, degrees) / pixel
            return P(p.x.rounded(), p.y.rounded()) * pixel * points
        }
        var out: [ArcElement] = []
        var at = start
        var index = 0
        while at < start + sweep - 1e-9 {
            let next = min(at + stepsDeg[index % stepsDeg.count], start + sweep)
            out.append(.line(snapped(at), snapped(next)))
            at = next
            index += 1
        }
        return out
    }

    @Test("the preset sets its limits from the pixel, and no pixel gives the defaults")
    func preset() {
        let traced = PDF.ArcFitting.traced(pixel: 0.2)
        #expect(traced.tolerance == 0.2 && traced.lineTolerance == 0.2)
        #expect(traced.relativeTolerance == 0 && traced.gridLineTolerance == 0)
        #expect(abs(traced.minimumSagitta - 0.7) < 1e-12 && traced.minimumRadius == 1)
        #expect(traced.coordinateNoise == 0.2 / 12.0.squareRoot())
        #expect(traced.maximumStepRatio == .infinity && !traced.ellipses)
        // The rules that read a CAD writer's rounding are off.
        #expect(traced.gridMaximumChord == .infinity)
        #expect(!traced.closedCurveCircles && !traced.gridGapCircles && !traced.bridgedCircles)
        #expect(traced.chainCircles && traced.closedCurvePieces && traced.dashedLines == .off)
        #expect(PDF.ArcFitting.traced(pixel: 0) == PDF.ArcFitting())
        #expect(PDF.ArcFitting.traced(pixel: -.infinity) == PDF.ArcFitting())
        #expect(PDF.ArcFitting.traced(pixel: .nan) == PDF.ArcFitting())
        #expect(PDF.ArcFitting().minimumSagitta == 0)
    }

    @Test("an arc bows by its radius from a half turn on")
    func sagitta() {
        #expect(abs(ArcRecovery.sagitta(radius: 10, sweep: .pi / 2) - 2.9289) < 1e-4)
        #expect(abs(ArcRecovery.sagitta(radius: 10, sweep: -.pi) - 10) < 1e-12)
        #expect(abs(ArcRecovery.sagitta(radius: 10, sweep: 1.5 * .pi) - 10) < 1e-12)
        #expect(!ArcRecovery.isTooFlat(radius: 10, sweep: 0.01, PDF.ArcFitting()))
        #expect(ArcRecovery.isTooFlat(radius: 10, sweep: 0.01, .traced(pixel: 0.2)))
    }

    @Test("a traced fillet is no arc by the defaults and one arc by the preset")
    func fillet() throws {
        let chords = Self.tracedArc(centre: P(60, 80), radius: 9, from: 10, sweep: 85)
        #expect(try TypedRecoveryTests.fitted(chords).fits.isEmpty)
        let fitted = try TypedRecoveryTests.fitted(chords, .traced(pixel: Self.pixel))
        #expect(fitted.fits.count == 1)
        if let fit = fitted.fits.first {
            #expect(fit.shape == .arc && fit.input == .lines)
            // The radius to a pixel or so, the centre likewise, and the sweep to a chord.
            #expect(abs(fit.radius - 9) < 0.4)
            #expect(hypot(fit.center.x - 60, fit.center.y - 80) < 0.5)
            #expect(abs(fit.sweepDeg - 85) < 14)
            #expect(fit.maxResidual <= Self.pixel)
            // The radius has an error to its name, from the noise the preset gives.
            let sigma = try #require(fit.radiusSigma)
            #expect(sigma > 0)
        }
    }

    @Test("a traced circle is found whole")
    func circle() throws {
        let chords = Self.tracedArc(centre: P(60, 80), radius: 4, from: 0, sweep: 360)
        let fitted = try TypedRecoveryTests.fitted(chords, .traced(pixel: Self.pixel))
        #expect(fitted.fits.count == 1)
        if let fit = fitted.fits.first {
            #expect(fit.sweepDeg > 300 && abs(fit.radius - 4) < 0.15)
        }
    }

    @Test("a traced circle in long chords on a coarse grid is a circle")
    func longChordsOnAGrid() throws {
        // A page traced at 300 to the inch in whole pixels lies on a grid of 0.085 mm, where
        // the read of a CAD writer's page takes a whole turn of chords of more than three
        // steps for a polygon. These chords are 6 to 9 pixels long.
        let pixel = 25.4 / 300
        let chords = Self.tracedArc(
            centre: P(60, 80), radius: 20 * pixel, from: 0, sweep: 360,
            stepsDeg: [20, 26, 18, 24], pixel: pixel)
        let fitted = try TypedRecoveryTests.fitted(chords, .traced(pixel: pixel))
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        if let fit = fitted.fits.first {
            #expect(abs(fit.radius - 20 * pixel) < pixel / 2)
            #expect(abs(fit.gridStep - pixel) < 1e-6)
        }
    }

    @Test("a bow of under three and a half pixels is left as it was drawn")
    func tooFlat() throws {
        // 16 degrees of a circle of 30 mm bow 0.29 mm from the chord: a pixel and a half.
        let shallow = Self.tracedArc(
            centre: P(60, 20), radius: 30, from: 80, sweep: 16, stepsDeg: [2, 3, 1.5, 2.5])
        let preset = PDF.ArcFitting.traced(pixel: Self.pixel)
        #expect(try TypedRecoveryTests.fitted(shallow, preset).fits.isEmpty)
        // With the floor off the same chords are an arc: the floor is what refuses them.
        var noFloor = preset
        noFloor.minimumSagitta = 0
        let rough = try TypedRecoveryTests.fitted(shallow, noFloor).fits
        #expect(rough.count == 1)
        if let fit = rough.first { #expect(abs(fit.radius - 30) < 3) }
        // The same as exact curves.
        let curves = ArcShapes.bezierArc(
            centre: P(60, 20) * Self.points, radius: 30 * Self.points, from: 80, sweep: 16,
            curves: 2)
        #expect(try TypedRecoveryTests.fitted(curves, preset).fits.isEmpty)
        let fits = try TypedRecoveryTests.fitted(curves, noFloor).fits
        #expect(fits.count == 1)
        if let fit = fits.first { #expect(abs(fit.radius - 30) < 0.01) }
        // And a circle of under five pixels, a letter's loop, is refused by its radius.
        let loop = ArcShapes.bezierArc(
            centre: P(60, 80) * Self.points, radius: 0.5 * Self.points, sweep: 300, curves: 4)
        #expect(try TypedRecoveryTests.fitted(loop, preset).fits.isEmpty)
    }

    @Test("the floor is an option of its own, and the defaults find what they found")
    func floorAlone() throws {
        // A quarter of a circle of 0.5 mm, exact: it bows 0.146 mm.
        let small = ArcShapes.bezierArc(
            centre: P(100, 100), radius: 0.5 * Self.points, sweep: 90, curves: 1)
        #expect(try TypedRecoveryTests.fitted(small).fits.count == 1)
        #expect(
            try TypedRecoveryTests.fitted(small, PDF.ArcFitting(minimumSagitta: 0.14))
                .fits.count == 1)
        #expect(
            try TypedRecoveryTests.fitted(small, PDF.ArcFitting(minimumSagitta: 0.15))
                .fits.isEmpty)
    }

    @Test("the circle test of chords on a coarse grid holds to the floor too")
    func chordCirclesFloor() {
        // 20 degrees of a circle of 30 mm, in millimetres on the paper: a bow of 0.456 mm.
        let chords = ArcShapes.flattened(
            centre: P(60, 20), radius: 30, from: 80, sweep: 20, segments: 24)
        let grid = 25.4 / 300
        var options = PDF.ArcFitting.traced(pixel: grid)
        options.minimumSagitta = 0
        func found(_ options: PDF.ArcFitting) -> Int {
            let runs = CurveClassifier.chordRuns(
                chords, range: 0..<chords.count, sigma: grid / 12.0.squareRoot(), grid: grid,
                options)
            return runs.count(where: { $0.circle != nil })
        }
        #expect(found(options) == 1)
        options.minimumSagitta = 0.45
        #expect(found(options) == 1)
        options.minimumSagitta = 0.46
        #expect(found(options) == 0)
    }
}
