import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A vertex a path writes twice among the segments of a circle or arc (issue 61): it is one
/// sample of the fit and no segment of the run, so the run is what it is without it.
@Suite("Doubled vertices")
struct DoubledVertexTests {
    typealias P = ArcShapes.P

    static let centre = P(200, 200)

    /// The grid a 300 dpi driver rounds to, in page units, and a radius of ten steps of it.
    static let step = 0.24
    static let radius = 10 * step

    /// The path of an arc of `count` chords from 20 degrees, each vertex rounded to the grid.
    ///
    /// Every vertex is written, as the driver writes it, so one that rounds to the place of the
    /// one before is a `lineto` to where the pen is; with `once` only the first of each such
    /// run is. Returns the operators and how many vertices repeat the one before.
    static func rounded(count: Int, sweep: Double, once: Bool = false) -> (String, repeats: Int) {
        var content = ""
        var last = ""
        var repeats = 0
        for index in 0...count {
            let angle = (20 + sweep * Double(index) / Double(count)) * Double.pi / 180
            let x = ((300 + radius * cos(angle)) / step).rounded() * step
            let y = ((300 + radius * sin(angle)) / step).rounded() * step
            let place = String(format: "%.2f %.2f", x, y)
            defer { last = place }
            if place == last {
                repeats += 1
                if once { continue }
            }
            content += place + (index == 0 ? " m " : " l ")
        }
        return (content + "S", repeats)
    }

    @Test("the search fits a doubled vertex once and counts no segment for it")
    func searchedOnce() throws {
        let plain = ArcShapes.flattened(
            centre: Self.centre, radius: 20, from: 10, sweep: 120, segments: 24)
        var doubled = RepeatedPointTests.repeating(plain, at: 24)
        doubled = RepeatedPointTests.repeating(doubled, at: 9)
        doubled = RepeatedPointTests.repeating(doubled, at: 0)
        let options = PDF.ArcFitting()
        let expected = try #require(ArcRecovery.recover(plain, options).first)
        let found = ArcRecovery.recover(doubled, options)
        #expect(found.count == 1)
        let arc = try #require(found.first)
        // The run takes the three points with it, and is the 24 chords it is without them.
        #expect(arc.range == 0..<27 && expected.range == 0..<24)
        #expect(arc.lines == 24 && arc.curves == 0)
        #expect(arc.points == expected.points)
        #expect(arc.circle == expected.circle && arc.sweep == expected.sweep)
        #expect(arc.stepRatio == expected.stepRatio && arc.maxResidual == expected.maxResidual)
    }

    @Test("a run between two others takes the points after it, and those before it left over")
    func pointsBesideRuns() throws {
        // Two arcs that meet at a corner, with a point before the first, two between them and
        // one after the second: the first takes those up to the second, the second the last.
        let first = ArcShapes.flattened(
            centre: Self.centre, radius: 20, from: 0, sweep: 90, segments: 20)
        let corner = first[19].end
        let second = ArcShapes.flattened(
            centre: P(corner.x, corner.y + 20), radius: 20, from: 270, sweep: -90, segments: 20)
        var elements = RepeatedPointTests.repeating(first + second, at: 40)
        elements = RepeatedPointTests.repeating(elements, at: 20)
        elements = RepeatedPointTests.repeating(elements, at: 20)
        elements = RepeatedPointTests.repeating(elements, at: 0)
        let found = ArcRecovery.recover(elements, PDF.ArcFitting())
        #expect(found.map(\.range) == [0..<23, 23..<44])
        #expect(found.map(\.lines) == [20, 20])
    }

    @Test(
        "chords with vertices that round together are the circle or arc of the vertices once",
        arguments: [(60, 360.0), (32, 200.0)])
    func roundedTogether(count: Int, sweep: Double) throws {
        // Chords a little over a grid step long on a circle of ten steps: a few vertices round
        // to the place of the one before, and the driver writes each again.
        let (content, repeats) = Self.rounded(count: count, sweep: sweep)
        #expect(repeats >= 1)
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == [sweep == 360 ? "CIRCLE" : "ARC"])
        let fit = try #require(fitted.fits.first)
        // It is the circle of the same vertices written once each, and has their chords.
        let written = Self.rounded(count: count, sweep: sweep, once: true).0
        let once = try FittedDrawingTests.page(written).fittedDrawing()
        let expected = try #require(once.fits.first)
        #expect(fit.radius == expected.radius && fit.center == expected.center)
        #expect(fit.startDeg == expected.startDeg && fit.endDeg == expected.endDeg)
        #expect(fit.maxResidual == expected.maxResidual && fit.stepRatio == expected.stepRatio)
        #expect(fit.segments == count - repeats && fit.segments == expected.segments)
        #expect(fitted.linesReplaced == count - repeats)
        // Within a grid step of the circle the vertices were rounded from.
        let millimetres = 25.4 / 72
        #expect(abs(fit.radius - Self.radius * millimetres) < Self.step * millimetres)
        #expect(fitted.drawing.identity(ofEntityAt: 0).id.hasSuffix(":0:FITTED"))
        // The unrecovered read has every vertex in its polyline, as before.
        #expect(RepeatedPointTests.kinds(page.drawing()) == ["POLYLINE"])
    }

    @Test("repeated vertices still say the driver's chords were under a grid step: no circle")
    func cutUnderAStep() throws {
        // Eighty chords a turn on a circle of ten grid steps are 0.79 of a step long as the
        // driver cut them, and a vertex in four is written twice. Nothing in such a run tells
        // a circle from a polyline, so the calibrated test is not asked, as before; the same
        // vertices written once show chords of a step and more, and are a circle by the test.
        let (content, repeats) = Self.rounded(count: 80, sweep: 360)
        #expect(repeats == 20)
        let fitted = try FittedDrawingTests.page(content).fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["POLYLINE"])
        let written = Self.rounded(count: 80, sweep: 360, once: true).0
        let once = try FittedDrawingTests.page(written).fittedDrawing()
        #expect(RepeatedPointTests.kinds(once.drawing) == ["CIRCLE"])
        #expect(once.fits.first?.decidedBy == .test && once.fits.first?.segments == 60)
    }

    @Test("a circle of two curves, the point and two curves is the circle of the four curves")
    func betweenHalves() throws {
        // Distiller writes a `lineto` to the current point between the halves of a circle. It
        // was a chord of the run: a fifth segment, a point of the fit twice, a run of curves
        // and chords.
        let circle = ArcShapes.bezierArc(centre: Self.centre, radius: 72, curves: 4)
        let content = FittedDrawingTests.operators(RepeatedPointTests.repeating(circle, at: 2))
        let fitted = try FittedDrawingTests.page(content + " S").fittedDrawing()
        let plain = try FittedDrawingTests.page(FittedDrawingTests.operators(circle) + " S")
            .fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        let fit = try #require(fitted.fits.first)
        let expected = try #require(plain.fits.first)
        #expect(fit.input == .curves && fit.segments == 4)
        #expect(fit.radius == expected.radius && fit.center == expected.center)
        #expect(fit.rmsResidual == expected.rmsResidual)
        #expect(fitted.curvesReplaced == 4 && fitted.linesReplaced == 0)
    }

    @Test("an arc of curves with a point at its end is still asked what carries it on")
    func pieceBehindPoint() throws {
        // A piece of an ellipse that a circle fits, carried on by the next piece: no arc. The
        // point written before it is taken into the run and hides neither end of it.
        let piece = CurveContinuationTests.piece
        let next = CurveContinuationTests.next
        let options = CurveContinuationTests.changing
        let circle = try #require(Circle.fitting(CurveClassifier.samples(piece).points))
        let elements = RepeatedPointTests.repeating(piece + next, at: piece.count)
        let pointed = RepeatedPointTests.repeating(elements, at: 0)
        for (list, range) in [
            (piece + next, 0..<piece.count), (elements, 0..<(piece.count + 1)),
            (pointed, 0..<(piece.count + 2)),
        ] {
            #expect(
                CurveContinuation.isPiece(
                    list, range: range, circle: circle, path: 0, subpath: 0, ends: SubpathEnds(),
                    grid: 0, options))
        }
    }
}
