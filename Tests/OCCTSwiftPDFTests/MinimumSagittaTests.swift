import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// `ArcFitting.minimumSagitta` at every place the typed read makes a circle, an arc or an
/// ellipse.
///
/// Each test reads one page twice, with the floor just under what the shape bows and just over
/// it. The first read finds the shape, which is what shows that the floor is what refuses it in
/// the second.
@Suite("Minimum sagitta")
struct MinimumSagittaTests {
    typealias P = ArcShapes.P

    static let millimetres = 25.4 / 72

    static func floor(_ sagitta: Double, _ base: PDF.ArcFitting = PDF.ArcFitting())
        -> PDF.ArcFitting
    {
        var options = base
        options.minimumSagitta = sagitta
        return options
    }

    // MARK: Runs of fewer than eight chords

    @Test("a run of seven chords is held to the floor")
    func shortRun() throws {
        let page = try FittedDrawingTests.page(
            FittedDrawingTests.operators(
                ArcShapes.flattened(centre: P(200, 200), radius: 20, sweep: 90, segments: 7))
                + " S")
        // A quarter of a circle of 20 points bows 2.067 mm.
        let found = page.fittedDrawing(Self.floor(2.0))
        #expect(found.fits.count == 1)
        #expect(found.fits.first?.segments == 7)
        let refused = page.fittedDrawing(Self.floor(2.1))
        #expect(refused.fits.isEmpty)
        #expect(RepeatedPointTests.kinds(refused.drawing) == ["POLYLINE"])
    }

    @Test("the floor is asked of the whole two short runs make")
    func shortRunsJoined() throws {
        let strokes = [0.0, 50.0].map {
            FittedDrawingTests.operators(
                ArcShapes.flattened(
                    centre: P(200, 200), radius: 20, from: $0, sweep: 50, segments: 7)) + " S"
        }
        let page = try FittedDrawingTests.page(strokes.joined(separator: "\n"))
        // Each run of 50 degrees bows 0.661 mm and the 100 degrees they make 2.520 mm.
        let found = page.fittedDrawing(Self.floor(1.0))
        #expect(found.fits.count == 1)
        #expect(found.fits.first?.segments == 14)
        #expect(page.fittedDrawing(Self.floor(2.6)).fits.isEmpty)
    }

    @Test("the parts of one circle in two dash patterns are asked as the whole they make")
    func dashPatternsTogether() throws {
        let halves = [0.0, 45.0].map {
            FittedDrawingTests.operators(
                ArcShapes.bezierArc(
                    centre: P(200, 200), radius: 20, from: $0, sweep: 45, curves: 1))
        }
        let page = try FittedDrawingTests.page("\(halves[0]) S [3 2] 0 d \(halves[1]) S")
        // Each half bows 0.537 mm and the quarter they make 2.067 mm.
        let found = page.fittedDrawing(Self.floor(2.0))
        #expect(found.fits.map(\.shape) == [.arc, .arc])
        #expect(page.fittedDrawing(Self.floor(2.1)).fits.isEmpty)
    }

    // MARK: Whole circles read by rules of their own

    @Test("the driver's circle of one unit is held to the floor")
    func gridStartCircle() throws {
        let page = try GridGapCircleTests.page(GridStartCircleTests.coarse, unit: 0.24)
        // Half a unit of 0.24 points is a radius of 0.0423 mm.
        let found = page.fittedDrawing(Self.floor(0.042))
        #expect(GridGapCircleTests.kinds(found) == (1, 0, 0))
        let refused = page.fittedDrawing(Self.floor(0.043))
        #expect(refused.fits.isEmpty)
        #expect(refused.drawing.counts.spline == 1)
    }

    @Test("a closed stroke of chords is held to the floor when it is asked whole")
    func closedChords() throws {
        let page = try ClosedChordCircleTests.page(ClosedChordCircleTests.thirty)
        // A circle of 0.796 mm in radius.
        let found = page.fittedDrawing(Self.floor(0.79))
        #expect(RepeatedPointTests.kinds(found.drawing) == ["CIRCLE"])
        let refused = page.fittedDrawing(Self.floor(0.80))
        #expect(refused.fits.isEmpty)
        #expect(!refused.drawing.entities.isEmpty)
    }

    @Test("a closed stroke of curves is held to the floor when it is asked whole")
    func closedCurves() throws {
        let page = try ClosedCurveCircleTests.page(ClosedCurveCircleTests.fromCorner)
        // A circle of four steps of 0.0212 mm: a radius of 0.0848 mm.
        let found = page.fittedDrawing(Self.floor(0.08))
        #expect(RepeatedPointTests.kinds(found.drawing) == ["CIRCLE"])
        let refused = page.fittedDrawing(Self.floor(0.09))
        #expect(refused.fits.isEmpty)
        #expect(!refused.drawing.entities.isEmpty)
    }

    @Test("the circle the closed-stroke rule fits is held to the floor itself")
    func closedCurveCircleItself() throws {
        let page = try ClosedCurveCircleTests.page(ClosedCurveCircleTests.fromCorner)
        // The tolerances take an arc of 270 degrees and a radius of 0.0864 mm, which passes a
        // floor of 0.0855, so the whole stroke is asked; its circle, of 0.0848 mm, does not.
        let found = page.fittedDrawing(Self.floor(0.0855))
        #expect(!found.fits.isEmpty)
        #expect(!RepeatedPointTests.kinds(found.drawing).contains("CIRCLE"))
        #expect(
            found.fits.allSatisfy {
                ArcRecovery.sagitta(radius: $0.radius, sweep: $0.sweepDeg * .pi / 180) >= 0.0855
            })
    }

    @Test("a circle that bows enough is found though the arcs of it do not")
    func wholeOverItsArcs() throws {
        // The tolerances take this circle as four arcs that bow 0.8 mm each, and the
        // closed-stroke rule, which is asked where they took arcs, makes it one of 2.75 mm.
        let page = try ClosedCurveCircleTests.page(ClosedCurveCircleTests.fromHook, scale: 2)
        let found = page.fittedDrawing(Self.floor(1.1))
        #expect(RepeatedPointTests.kinds(found.drawing) == ["CIRCLE"])
        #expect(found.fits.count == 1 && found.curvesReplaced == 6)
        #expect(RepeatedPointTests.kinds(page.fittedDrawing(Self.floor(2.8)).drawing) != ["CIRCLE"])
    }

    // MARK: Ellipses

    @Test("a whole ellipse bows by its semi-minor axis")
    func wholeEllipse() throws {
        let curves = ArcShapes.ellipseCurves(centre: P(300, 300), a: 90, b: 54)
        // 54 points are 19.05 mm.
        let found = try EllipseRecoveryTests.fitted(curves, Self.floor(19.0))
        #expect(found.ellipses.count == 1)
        let refused = try EllipseRecoveryTests.fitted(curves, Self.floor(19.1))
        #expect(refused.ellipses.isEmpty)
        #expect(!refused.drawing.entities.isEmpty)
    }

    @Test("an elliptical arc of under half a turn bows by its farthest point from its chord")
    func ellipticalArc() throws {
        let (centre, a, b) = (P(300, 300), 90.0, 54.0)
        let chords = ArcShapes.ellipse(
            centre: centre, a: a, b: b, from: 30, sweep: 120, segments: 40)
        // The bow of the drawn arc, measured on points of it.
        let points = (0...1200).map { step -> P in
            let t = (30 + Double(step) / 10) * .pi / 180
            return P(centre.x + a * cos(t), centre.y + b * sin(t))
        }
        let chord = points[points.count - 1] - points[0]
        let length = (chord.x * chord.x + chord.y * chord.y).squareRoot()
        let bow = points.reduce(0.0) { largest, point in
            let d = point - points[0]
            return max(largest, abs(chord.x * d.y - chord.y * d.x) / length)
        }
        let millimetres: Double = bow * Self.millimetres
        let found = try EllipseRecoveryTests.fitted(chords, Self.floor(millimetres * 0.99))
        #expect(found.ellipses.count == 1)
        #expect(found.ellipses.first?.shape == .arc)
        let refused = try EllipseRecoveryTests.fitted(chords, Self.floor(millimetres * 1.01))
        #expect(refused.ellipses.isEmpty)
        #expect(!refused.drawing.entities.isEmpty)
    }

    @Test("the bow of a stretch of a circle is the bow of that arc")
    func circleBow() {
        let round = Ellipse(centre: P(0, 0), major: 10, minor: 10, angle: 0.3)
        for sweep in [0.2, 1.5, 3.0, 4.0, 6.0] {
            let stretch = StretchEllipse(
                ellipse: round, startParameter: 1, endParameter: 1 + sweep, isFull: false,
                sweep: -sweep, maxResidual: 0, rmsResidual: 0, improvement: 0,
                chiSquare: nil, degreesOfFreedom: 0)
            #expect(abs(stretch.sagitta - ArcRecovery.sagitta(radius: 10, sweep: sweep)) < 1e-9)
        }
    }

    // MARK: Dashes

    @Test("a dashed circle is held to the floor, and refused it stays its strokes")
    func dashedCircle() throws {
        let page = try FittedDrawingTests.page(DashedArcTests.circle)
        // A radius of 40 points is 14.11 mm.
        let found = page.fittedDrawing(Self.floor(14.0, DashedArcTests.merged))
        #expect(found.dashedArcs.count == 1)
        #expect(found.drawing.counts.circle == 1)
        let refused = page.fittedDrawing(Self.floor(14.2, DashedArcTests.merged))
        #expect(refused.dashedArcs.isEmpty)
        #expect(refused.drawing.counts.circle == 0 && refused.drawing.counts.arc == 0)
        #expect(refused.drawing.entities.count == 12)
    }

    @Test("a dashed arc bows from the start of its first dash to the end of its last")
    func dashedArc() throws {
        let page = try FittedDrawingTests.page(
            DashedArcTests.strokes(Array(repeating: 20, count: 6), gaps: [10]))
        // 170 degrees of a radius of 14.11 mm bow 12.88 mm.
        let found = page.fittedDrawing(Self.floor(12.8, DashedArcTests.merged))
        #expect(found.dashedArcs.count == 1)
        #expect(found.drawing.counts.arc == 1)
        let refused = page.fittedDrawing(Self.floor(12.95, DashedArcTests.merged))
        #expect(refused.dashedArcs.isEmpty)
        #expect(refused.drawing.counts.circle == 0 && refused.drawing.counts.arc == 0)
        #expect(!refused.drawing.entities.isEmpty)
    }

    @Test("a dashed ellipse is held to the floor by its semi-minor axis")
    func dashedEllipse() throws {
        let page = try FittedDrawingTests.page(DashedEllipseTests.ellipse)
        // A semi-minor axis of 30 points is 10.58 mm.
        let found = page.fittedDrawing(Self.floor(10.4, DashedEllipseTests.merged))
        #expect(found.dashedEllipses.count == 1)
        let refused = page.fittedDrawing(Self.floor(10.8, DashedEllipseTests.merged))
        #expect(refused.dashedEllipses.isEmpty)
        #expect(refused.drawing.counts.ellipse == 0)
        #expect(!refused.drawing.entities.isEmpty)
    }
}
