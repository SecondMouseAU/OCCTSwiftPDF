import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A `lineto` to where the pen already is, inside a subpath that draws more (issue 56): the typed
/// read has no entity for it, the unrecovered read is as it was, and a stroke of no length that
/// is a subpath of its own stays in both.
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

    @Test("a point repeated between two chains of curves is no entity between the two splines")
    func betweenChains() throws {
        // A line ends a chain of curves, so each half is a spline of its own.
        let wave = ArcShapes.waveCurves(
            origin: P(100, 300), wavelength: 200, amplitude: 30, count: 4)
        let content = FittedDrawingTests.operators(Self.repeating(wave, at: 2)) + " S"
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["SPLINE", "SPLINE"])
        #expect(fitted.chains.map(\.entityIndex) == [0, 1])
        #expect(fitted.chains.map(\.curves) == [2, 2])
        #expect(Self.kinds(page.drawing()) == ["SPLINE", "SPLINE", "LINE", "SPLINE", "SPLINE"])
    }

    @Test("a point repeated between the halves of an ellipse is no entity between them")
    func betweenEllipses() throws {
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 60)
        let content = FittedDrawingTests.operators(Self.repeating(ellipse, at: 2)) + " S"
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["ELLIPSE", "ELLIPSE"])
        #expect(fitted.ellipses.map(\.entityIndex) == [0, 1])
        #expect(Self.points(in: fitted.drawing) == 0)
        // The unrecovered read has the point as a line of no length between the curves.
        #expect(Self.points(in: page.drawing()) == 1)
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
        // The first eight segments from the doubled vertex are seven chords with that vertex
        // counted twice: their circle is under the ten grid steps the grid's tolerance asks
        // for, the search goes on from the next segment, and the circle starts there.
        let page = try FittedDrawingTests.page(Self.gridCircle(doubled: true))
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted.drawing) == ["CIRCLE"])
        #expect(fitted.linesReplaced == 40)
        #expect(fitted.drawing.identity(ofEntityAt: 0).id.hasSuffix(":0:FITTED"))
        // Without the doubled vertex the same circle is found, with the same fit.
        let plain = try FittedDrawingTests.page(Self.gridCircle(doubled: false)).fittedDrawing()
        #expect(Self.kinds(plain.drawing) == ["CIRCLE"])
        #expect(plain.fits.first?.radius == fitted.fits.first?.radius)
        // The unrecovered read has the doubled vertex in its polyline, and no entity for it.
        #expect(Self.kinds(page.drawing()) == ["POLYLINE"])
        // The last vertex written twice too, as PDFWriter does: one circle still.
        let both = try FittedDrawingTests.page(Self.gridCircle(doubled: true, last: true))
        // Its radius is not asserted: the fit counts a doubled vertex twice (issue 61).
        #expect(Self.kinds(both.fittedDrawing().drawing) == ["CIRCLE"])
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
