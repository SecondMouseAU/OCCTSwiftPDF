import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A `lineto` to where the pen already is, inside a subpath that draws more (issue 56): the typed
/// read has no entity for it, the unrecovered read is as it was, and a stroke of no length that
/// is a subpath of its own stays in both.
///
/// Between two curves it does not end the chain or the ellipse they are part of (issue 62).
@Suite("Repeated points")
struct RepeatedPointTests {
    typealias P = ArcShapes.P

    static let centre = P(200, 200)

    /// One curve that is an arc of 30 degrees: over the 25 a run of curves needs and under the
    /// 45 a run with a chord in it needs.
    static let shortArcCurve = ArcShapes.bezierArc(
        centre: centre, radius: 72, from: 10, sweep: 30, curves: 1)

    /// `elements` with a line of no length put in before the element at `index`, or after the
    /// last.
    static func repeating(_ elements: [ArcElement], at index: Int = 0) -> [ArcElement] {
        var out = elements
        let point = index < elements.count ? elements[index].start : elements[index - 1].end
        out.insert(.line(point, point), at: index)
        return out
    }

    /// How many entities of a drawing are a `LINE` whose ends are one point.
    static func points(in drawing: DXF.Drawing) -> Int {
        drawing.entities.count {
            if case .line(let a, let b, _, _) = $0 { a == b } else { false }
        }
    }

    /// Each entity as text, without its identity: the geometry of two drawings, to compare.
    static func entities(_ drawing: DXF.Drawing) -> [String] {
        drawing.entities.map { "\($0)" }
    }

    static func kinds(_ drawing: DXF.Drawing) -> [String] {
        drawing.entities.map { entity in
            switch entity {
            case .line: "LINE"
            case .polyline: "POLYLINE"
            case .spline: "SPLINE"
            case .arc: "ARC"
            case .circle: "CIRCLE"
            case .ellipse: "ELLIPSE"
            default: "OTHER"
            }
        }
    }

    @Test(
        "a point repeated before or after one curve that is an arc under 45 degrees is no entity",
        arguments: [0, 1])
    func shortArc(at index: Int) throws {
        // The chord of no length and the curve fit one circle, but a run with a chord needs 45
        // degrees: the chord is given up, the curve is an arc alone, and nothing owns the chord.
        let arc = Self.shortArcCurve
        let content = FittedDrawingTests.operators(Self.repeating(arc, at: index)) + " S"
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["ARC"])
        #expect(fitted.drawing.identity(ofEntityAt: 0).id.hasSuffix(":0:FITTED"))
        #expect(fitted.fits.count == 1 && fitted.fits.first?.entityIndex == 0)
        #expect(fitted.curvesReplaced == 1 && fitted.linesReplaced == 0)
        #expect(fitted.drawing.counts.line == 0 && fitted.drawing.counts.arc == 1)
        // The unrecovered read is as it was: the file's `l`, and the curve.
        let drawing = page.drawing()
        #expect(Self.kinds(drawing) == (index == 0 ? ["LINE", "SPLINE"] : ["SPLINE", "LINE"]))
        #expect(Self.points(in: drawing) == 1)
    }

    @Test("a point repeated before a curve that stays a spline is no entity of the typed read")
    func plainCurve() throws {
        // One curve of an ellipse is no arc, no ellipse and no chain: nothing is fitted.
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 60)
        var content = FittedDrawingTests.operators(Self.repeating([ellipse[0]])) + " "
        content += "400 400 m 450 450 l S"
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(fitted.fits.isEmpty && fitted.chains.isEmpty && fitted.ellipses.isEmpty)
        #expect(Self.kinds(fitted.drawing) == ["SPLINE", "LINE"])
        #expect(Self.points(in: fitted.drawing) == 0)
        // The point takes no number: the pieces of the path count on without it.
        #expect(fitted.drawing.identity(ofEntityAt: 0).id.hasSuffix(":0"))
        #expect(fitted.drawing.identity(ofEntityAt: 1).id.hasSuffix(":1"))
        #expect(fitted.drawing.counts.line == 1 && fitted.drawing.counts.spline == 1)
        let drawing = page.drawing()
        #expect(Self.kinds(drawing) == ["LINE", "SPLINE", "LINE"])
        #expect(Self.points(in: drawing) == 1)
    }

    @Test("a point repeated between two curves of a chain does not end it: one spline")
    func acrossChain() throws {
        let wave = ArcShapes.waveCurves(
            origin: P(100, 300), wavelength: 200, amplitude: 30, count: 4)
        let content = FittedDrawingTests.operators(Self.repeating(wave, at: 2)) + " S"
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["SPLINE"])
        #expect(fitted.chains.map(\.entityIndex) == [0])
        #expect(fitted.chains.map(\.curves) == [4])
        #expect(fitted.curvesReplaced == 0 && fitted.linesReplaced == 0)
        // It is the spline of the four curves with no point among them.
        let plain = try FittedDrawingTests.page(FittedDrawingTests.operators(wave) + " S")
            .fittedDrawing()
        #expect(plain.chains.map(\.curves) == [4])
        #expect(Self.entities(fitted.drawing) == Self.entities(plain.drawing))
        #expect(fitted.chains.first?.controlPoints == plain.chains.first?.controlPoints)
        #expect(fitted.drawing.identity(ofEntityAt: 0).id.hasSuffix(":0:FITTED"))
        // The unrecovered read has the point as a line of no length between the curves.
        #expect(Self.kinds(page.drawing()) == ["SPLINE", "SPLINE", "LINE", "SPLINE", "SPLINE"])
    }

    @Test("points repeated along a chain, and before and after it, leave it one spline")
    func severalAcrossChain() throws {
        let wave = ArcShapes.waveCurves(
            origin: P(100, 300), wavelength: 200, amplitude: 30, count: 4)
        var elements = Self.repeating(wave, at: 4)
        for index in [3, 2, 2, 1, 0] { elements = Self.repeating(elements, at: index) }
        let content = FittedDrawingTests.operators(elements) + " S"
        let fitted = try FittedDrawingTests.page(content).fittedDrawing()
        // The points at the ends are no part of the chain, and no entities either (issue 56).
        #expect(Self.kinds(fitted.drawing) == ["SPLINE"])
        #expect(fitted.chains.map(\.curves) == [4])
        let plain = try FittedDrawingTests.page(FittedDrawingTests.operators(wave) + " S")
            .fittedDrawing()
        #expect(Self.entities(fitted.drawing) == Self.entities(plain.drawing))
    }

    @Test("a corner at a repeated point still ends the chain: two splines")
    func cornerAtPoint() throws {
        // Two waves that meet at a right angle, with the point between them.
        let first = ArcShapes.waveCurves(
            origin: P(100, 300), wavelength: 200, amplitude: 30, count: 2)
        let end = first[1].end
        var second: [ArcElement] = []
        for element in ArcShapes.waveCurves(
            origin: P(0, 0), wavelength: 200, amplitude: 30, count: 2)
        {
            guard case .curve(let a, let b, let c, let d) = element else { continue }
            func turned(_ p: P) -> P { P(end.x - p.y, end.y + p.x) }
            second.append(.curve(turned(a), turned(b), turned(c), turned(d)))
        }
        let content = FittedDrawingTests.operators(Self.repeating(first + second, at: 2)) + " S"
        let fitted = try FittedDrawingTests.page(content).fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["SPLINE", "SPLINE"])
        #expect(fitted.chains.map(\.curves) == [2, 2])
        #expect(Self.points(in: fitted.drawing) == 0)
    }

    @Test("a point repeated between the halves of an ellipse does not end it: one ellipse")
    func acrossEllipse() throws {
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 60)
        let content = FittedDrawingTests.operators(Self.repeating(ellipse, at: 2)) + " S"
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["ELLIPSE"])
        #expect(fitted.ellipses.map(\.entityIndex) == [0])
        #expect(Self.points(in: fitted.drawing) == 0)
        // It is the whole ellipse of the four curves with no point among them.
        let plain = try FittedDrawingTests.page(FittedDrawingTests.operators(ellipse) + " S")
            .fittedDrawing()
        let fit = try #require(fitted.ellipses.first)
        let expected = try #require(plain.ellipses.first)
        #expect(fit.shape == .ellipse && fit.input == .curves && fit.segments == 4)
        #expect(fit.center == expected.center && fit.majorAxis == expected.majorAxis)
        #expect(fit.semiMajor == expected.semiMajor && fit.semiMinor == expected.semiMinor)
        #expect(Self.entities(fitted.drawing) == Self.entities(plain.drawing))
        #expect(fitted.curvesReplaced == 4 && fitted.linesReplaced == 0)
        let millimetres = 25.4 / 72
        #expect(abs(fit.semiMajor - 90 * millimetres) < 0.01)
        #expect(abs(fit.semiMinor - 60 * millimetres) < 0.01)
        // The unrecovered read has the point as a line of no length between the curves.
        #expect(Self.points(in: page.drawing()) == 1)
    }

    @Test("two curves of one ellipse with a point between them are one spline, and no arc")
    func acrossPieces() throws {
        // One of the two is an arc alone; the other carries it on, through the point.
        let piece = CurveContinuationTests.piece
        let next = CurveContinuationTests.next
        var options = PDF.ArcFitting()
        options.curveContinuation = .changing
        let content = FittedDrawingTests.operators(Self.repeating(piece + next, at: 1)) + " S"
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(options)
        #expect(Self.kinds(fitted.drawing) == ["SPLINE"])
        #expect(fitted.fits.isEmpty && fitted.chains.map(\.curves) == [2])
    }

    @Test("a point repeated where one stroke ends and the next carries its curve on hides neither")
    func acrossStrokes() throws {
        // Two strokes of one ellipse: the first is an arc alone, and is none where the second
        // is seen to carry it on. A point after the first and one before the second change nothing.
        let piece = CurveContinuationTests.piece
        let next = CurveContinuationTests.next
        var options = PDF.ArcFitting()
        options.curveContinuation = .changing
        func read(_ first: [ArcElement], _ second: [ArcElement]) throws -> [String] {
            let content =
                FittedDrawingTests.operators(first) + " S " + FittedDrawingTests.operators(second)
                + " S"
            return Self.kinds(try FittedDrawingTests.page(content).fittedDrawing(options).drawing)
        }
        let plain = try read(piece, next)
        #expect(!plain.contains("ARC"))
        #expect(try read(Self.repeating(piece, at: piece.count), next) == plain)
        #expect(try read(piece, Self.repeating(next)) == plain)
    }

    /// A circle of `count` chords with its vertices on a grid of 0.24 units, as Acrobat PDFWriter
    /// writes one at 300 to the inch, the first vertex written twice if `doubled` and the last if `last`.
    static func gridCircle(count: Int = 40, doubled: Bool, last: Bool = false) -> String {
        let step = 0.24
        var content = ""
        for index in 0...count {
            let angle = Double(index % count) / Double(count) * 2 * Double.pi
            let x = ((300 + 2.4 * cos(angle)) / step).rounded() * step
            let y = ((300 + 2.4 * sin(angle)) / step).rounded() * step
            content += String(format: "%.2f %.2f %@ ", x, y, index == 0 ? "m" : "l")
            if index == 0 && doubled { content += String(format: "%.2f %.2f l ", x, y) }
            if index == count && last { content += String(format: "%.2f %.2f l ", x, y) }
        }
        return content + "S"
    }

    @Test("the first vertex of a flattened circle, written twice, is no entity beside the circle")
    func chordCircle() throws {
        // The doubled vertex is a point of the circle once and no chord of it (issue 61), and
        // the circle takes it.
        let page = try FittedDrawingTests.page(Self.gridCircle(doubled: true))
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["CIRCLE"])
        #expect(fitted.linesReplaced == 40)
        #expect(fitted.drawing.identity(ofEntityAt: 0).id.hasSuffix(":0:FITTED"))
        // Without the doubled vertex the same circle is found, with the same fit.
        let plain = try FittedDrawingTests.page(Self.gridCircle(doubled: false)).fittedDrawing()
        #expect(Self.kinds(plain.drawing) == ["CIRCLE"])
        #expect(plain.fits.first?.radius == fitted.fits.first?.radius)
        #expect(fitted.fits.first?.segments == 40)
        // The unrecovered read has the doubled vertex in its polyline, and no entity for it.
        #expect(Self.kinds(page.drawing()) == ["POLYLINE"])
        // The last vertex written twice too, as PDFWriter does: one circle still.
        let both = try FittedDrawingTests.page(Self.gridCircle(doubled: true, last: true))
            .fittedDrawing()
        #expect(Self.kinds(both.drawing) == ["CIRCLE"])
        // A doubled vertex is in the fit once and is no segment (issue 61): the same circle.
        #expect(both.fits.first?.radius == plain.fits.first?.radius)
        #expect(both.fits.first?.center == plain.fits.first?.center)
        #expect(both.fits.first?.segments == 40 && both.linesReplaced == 40)
    }

    @Test("a stroke of no length that is a subpath of its own stays, beside an arc or a curve")
    func drawnPointKept() throws {
        // The point the file draws (`m` and `l` to one place) on the end of an arc, in the
        // arc's own path and in a path of its own, and one on the end of a plain curve.
        let arc = Self.shortArcCurve
        let end = arc[0].end
        let point = String(format: "%.6f %.6f m %.6f %.6f l", end.x, end.y, end.x, end.y)
        var content = FittedDrawingTests.operators(arc) + " " + point + " S "
        content += FittedDrawingTests.operators(arc) + " S " + point + " S "
        let ellipse = ArcShapes.ellipseCurves(centre: P(400, 400), a: 90, b: 60)
        let last = ellipse[0].end
        content += FittedDrawingTests.operators([ellipse[0]])
        content += String(format: " %.6f %.6f m %.6f %.6f l S", last.x, last.y, last.x, last.y)
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["ARC", "LINE", "ARC", "LINE", "SPLINE", "LINE"])
        #expect(Self.points(in: fitted.drawing) == 3)
        #expect(Self.points(in: page.drawing()) == 3)
        // A point drawn twice over (`m`, `l`, `l`) is a subpath of no length too.
        let twice = try FittedDrawingTests.page(
            FittedDrawingTests.operators(arc) + " 50 50 m 50 50 l 50 50 l S")
        #expect(Self.kinds(twice.fittedDrawing().drawing) == ["ARC", "POLYLINE"])
        // With the dash recovery on they are entities still. That it reads them is shown by
        // `DashedPointTests`, whose points are subpaths of their own as these are.
        var options = PDF.ArcFitting()
        options.dashedLines = PDF.DashRecovery(mode: .marked)
        #expect(Self.points(in: page.fittedDrawing(options).drawing) == 3)
    }

    @Test("a subpath of no length stays whole: closed, a rectangle of no size, a curve to itself")
    func noLengthKept() throws {
        // Each subpath is one place on the paper, so none of it is a point repeated beside
        // something drawn, and the typed read has what the unrecovered read has.
        for content in [
            "100 100 m 100 100 l h S", "100 100 0 0 re S",
            "100 100 m 100 100 l 100 100 100 100 100 100 c S",
        ] {
            let page = try FittedDrawingTests.page(content)
            let plain = FittedDrawingTests.described(page.drawing())
            #expect(!plain.isEmpty)
            #expect(FittedDrawingTests.described(page.fittedDrawing().drawing) == plain)
        }
    }

    @Test("a vertex repeated in a polyline with no fitted neighbour stays in the polyline")
    func polylineUnchanged() throws {
        let page = try FittedDrawingTests.page("100 100 m 100 100 l 150 120 l 150 120 l S")
        let fitted = page.fittedDrawing()
        #expect(
            FittedDrawingTests.described(fitted.drawing)
                == FittedDrawingTests.described(page.drawing()))
        #expect(Self.kinds(fitted.drawing) == ["POLYLINE"])
    }
}
