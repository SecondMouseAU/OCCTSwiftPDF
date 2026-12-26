import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A whole turn of chords on a coarse grid whose chords are longer than a driver cuts a
/// circle into is a polygon and stays its chords, though its vertices are those of a circle
/// cut in equal steps (issue 108).
@Suite("Long chord turns")
struct LongChordTurnTests {
    typealias Placement = (x: Double, y: Double, turn: Double)

    /// Regular polygons as a CAD draws them, by sides and circumradius in grid steps: each
    /// has sides of more than three grid steps, from 3.1 to 16.6.
    static let polygons: [(sides: Int, radii: [Double])] = [
        (15, [8, 12, 40]), (16, [8, 12, 20, 40]), (20, [10, 15, 40]), (24, [12, 20, 40]),
        (32, [16, 20, 40]),
    ]

    /// What the closed-stroke rule makes of `vertices`, in steps of the 300 dpi grid.
    static func turn(
        _ vertices: [(Int, Int)], _ options: PDF.ArcFitting = PDF.ArcFitting()
    ) -> ClosedChordTurn? {
        let (elements, grid) = ClosedChordCircleTests.elements(vertices)
        return CurveClassifier.closedChordTurn(
            elements, sigma: grid / 12.0.squareRoot(), grid: grid, options)
    }

    static func isPolygon(_ turn: ClosedChordTurn?) -> Bool {
        if case .polygon = turn { true } else { false }
    }

    @Test("a regular polygon of 15 to 32 sides at the size a CAD draws one is no circle")
    func polygons() throws {
        var asked = 0
        for (sides, radii) in Self.polygons {
            for radius in radii {
                var cuts = 0
                var plain = 0
                var marked = 0
                for placement in FewChordCircleTests.placements {
                    let vertices = FewChordCircleTests.polygon(
                        sides: sides, radius: radius, at: placement)
                    #expect(vertices.count == sides + 1)
                    // All that is asked of the vertices takes it: they are those of a
                    // circle stepped by one angle.
                    if try ClosedChordCircleTests.cut(vertices).isRounding { cuts += 1 }
                    if Self.isPolygon(Self.turn(vertices)) { plain += 1 }
                    // The driver's first vertex does not make its chords a driver's.
                    if Self.isPolygon(Self.turn(FewChordCircleTests.marked(vertices))) {
                        marked += 1
                    }
                }
                asked += 1
                #expect(cuts == 40 && plain == 40 && marked == 40, "\(sides) \(radius)")
            }
        }
        #expect(asked == 16)
    }

    @Test("a circle in chords of a driver's length is one, however its stroke starts")
    func circles() throws {
        // Cut in steps of two grid steps of arc, as the driver of the paired sheets cuts:
        // 15 to 63 chords. Beside them the same number of chords on a circle three times
        // the size, which are a polygon's.
        var counts: Set<Int> = []
        for radius in [5.0, 6.5, 9.4, 12, 20] {
            var plain = 0
            var marked = 0
            var large = 0
            for placement in FewChordCircleTests.placements {
                let vertices = SteppedCutTests.stepped(
                    radius: radius, parts: .pi * radius, centre: (placement.x, placement.y),
                    first: placement.turn)
                let chords = vertices.count - 1
                counts.insert(chords)
                if Self.turn(vertices)?.circle != nil { plain += 1 }
                if Self.turn(FewChordCircleTests.marked(vertices))?.circle != nil { marked += 1 }
                let polygon = FewChordCircleTests.polygon(
                    sides: chords, radius: 3 * radius, at: placement)
                if Self.isPolygon(Self.turn(polygon)) { large += 1 }
            }
            #expect(plain == 40 && marked == 40 && large == 40, "\(radius) \(plain) \(marked)")
        }
        #expect((counts.min() ?? 0) >= 15 && (counts.max() ?? 0) >= 60, "\(counts.sorted())")
        let long = FewChordCircleTests.placements.count {
            Self.isPolygon(Self.turn(FewChordCircleTests.polygon(sides: 16, radius: 8.5, at: $0)))
        }
        #expect(long == 40, "\(long)")
    }

    @Test("the read leaves such a polygon one polyline: no circle, arc or spline of its sides")
    func read() throws {
        // Sixteen sides of 12 steps have chords the rounding takes over the largest step,
        // so the search finds runs short of the turn; twenty of 40 it finds whole; and
        // forty-eight of 60 are smooth enough for a spline of chords.
        for (sides, radius) in [(16, 12.0), (16, 40), (20, 40), (24, 60), (48, 60)] {
            var polylines = 0
            for placement in FewChordCircleTests.placements {
                let vertices = FewChordCircleTests.polygon(
                    sides: sides, radius: radius, at: placement)
                for stroke in [vertices, FewChordCircleTests.marked(vertices)] {
                    let fitted = try ClosedChordCircleTests.page(stroke).fittedDrawing()
                    #expect(fitted.fits.isEmpty && fitted.chains.isEmpty, "\(sides) \(radius)")
                    #expect(fitted.linesReplaced == 0)
                    if RepeatedPointTests.kinds(fitted.drawing) == ["POLYLINE"] { polylines += 1 }
                }
            }
            #expect(polylines == 80, "\(sides) \(radius) \(polylines)")
        }
    }

    @Test("an arc the tolerances made of a polygon's sides is given up with the rest")
    func toleranceArc() throws {
        // Twenty sides of 20 steps on the grid of 600 to the inch, at a place where eight
        // of the rounded corners are within the tolerance of chords (0.003 mm, 0.07 of a
        // step) of one circle: the tolerances take them as an arc before the stroke is asked
        // whole.
        let vertices = FewChordCircleTests.polygon(
            sides: 20, radius: 20, at: FewChordCircleTests.placements[20])
        var content = ""
        for (index, vertex) in vertices.enumerated() {
            content += String(
                format: "%.2f %.2f %@ ", 300 + Double(vertex.0) * LeastChordsTests.step / 2,
                300 + Double(vertex.1) * LeastChordsTests.step / 2, index == 0 ? "m" : "l")
        }
        let page = try FittedDrawingTests.page(content + "S")
        var off = PDF.ArcFitting()
        off.chainCircles = false
        let before = page.fittedDrawing(off)
        #expect(before.fits.count == 1 && before.fits.first?.shape == .arc)
        #expect(before.fits.first?.decidedBy == .gates)
        let fitted = page.fittedDrawing()
        #expect(fitted.fits.isEmpty && fitted.linesReplaced == 0)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["POLYLINE"])
    }

    @Test("a whole turn the search finds in such chords is no circle either")
    func search() throws {
        // Twenty sides of 40 grid steps: every chord is under the largest step, so the
        // search fits the turn, and its vertices are those of a circle cut in equal steps.
        var whole = 0
        for placement in FewChordCircleTests.placements {
            let vertices = FewChordCircleTests.polygon(sides: 20, radius: 40, at: placement)
            let (elements, grid) = ClosedChordCircleTests.elements(vertices)
            let runs = CurveClassifier.chordRuns(
                elements, range: 0..<elements.count, sigma: grid / 12.0.squareRoot(), grid: grid,
                PDF.ArcFitting()
            ).filter(\.arc.isCircle)
            if !runs.isEmpty { whole += 1 }
            for run in runs {
                // The search takes it, its vertices being a cut's, and the plan gives it up.
                #expect(run.circle != nil && CurveClassifier.isCut(run.arc, grid: grid))
                #expect(CurveClassifier.isLongTurn(run.arc, grid: grid, PDF.ArcFitting()))
                var wide = PDF.ArcFitting()
                wide.gridMaximumChord = 20
                #expect(!CurveClassifier.isLongTurn(run.arc, grid: grid, wide))
            }
        }
        #expect(whole == 40, "\(whole)")
        // Drawn on from a straight lead the stroke does not close, the closed-stroke rule is
        // not asked, and the search finds the turn: the polygon is its chords, and a circle
        // in chords of two steps is a circle.
        let placement = FewChordCircleTests.placements[1]
        let polygon = FewChordCircleTests.polygon(sides: 20, radius: 40, at: placement)
        let read = try ClosedChordCircleTests.page(Self.led(polygon)).fittedDrawing()
        #expect(read.fits.isEmpty && RepeatedPointTests.kinds(read.drawing) == ["POLYLINE"])
        let circle = FewChordCircleTests.polygon(sides: 25, radius: 8, at: placement)
        let fit = try #require(
            try ClosedChordCircleTests.page(Self.led(circle)).fittedDrawing().fits.first)
        #expect(fit.shape == .circle && fit.segments == 25 && fit.decidedBy == .test)
    }

    /// `vertices` drawn on from a straight lead, so that the stroke does not close.
    static func led(_ vertices: [(Int, Int)]) -> [(Int, Int)] {
        let first = vertices[0]
        return [(first.0 + 30, first.1), (first.0 + 15, first.1)] + vertices
    }

    @Test("a led polygon of enough sides for a spline of chords is no spline either")
    func ledSpline() throws {
        // Forty-eight sides of 60 grid steps, 7.9 steps a side, are over the fewest vertices
        // of a spline of chords and smooth enough for one. The closed-stroke rule is not
        // asked of a stroke that does not close: the search finds the turn, and what it
        // refuses is kept from the splines as a closed polygon is.
        var wide = PDF.ArcFitting()
        wide.gridMaximumChord = 20
        var polylines = 0
        var circles = 0
        for placement in FewChordCircleTests.placements {
            let polygon = FewChordCircleTests.polygon(sides: 48, radius: 60, at: placement)
            let page = try ClosedChordCircleTests.page(Self.led(polygon))
            let read = page.fittedDrawing()
            let kinds = RepeatedPointTests.kinds(read.drawing)
            #expect(!kinds.contains("SPLINE") && !kinds.contains("CIRCLE"), "\(placement)")
            if RepeatedPointTests.kinds(page.fittedDrawing(wide).drawing).contains("CIRCLE") {
                circles += 1
            }
            if read.fits.isEmpty && kinds == ["POLYLINE"] { polylines += 1 }
        }
        // With the bound raised the turn is a circle, so the read does reach it. Where the
        // tolerances take an arc of a few sides first the search does not see the turn
        // whole, which is at one placement here and is not what this asks.
        #expect(circles == 40 && polylines >= 35, "\(circles) \(polylines)")
    }

    @Test("a circle the tolerances made of a polygon's corners on a coarse grid is given up")
    func toleranceCircle() throws {
        // Twenty sides of 20 steps on the grid of 600 to the inch, centred on a point of
        // the grid: every rounded corner is within the tolerance of chords of one circle,
        // and the tolerances read the whole as a circle before any rule here is asked.
        let vertices = FewChordCircleTests.polygon(
            sides: 20, radius: 20, at: FewChordCircleTests.placements[0])
        var content = ""
        for (index, vertex) in vertices.enumerated() {
            content += String(
                format: "%.2f %.2f %@ ", 300 + Double(vertex.0) * LeastChordsTests.step / 2,
                300 + Double(vertex.1) * LeastChordsTests.step / 2, index == 0 ? "m" : "l")
        }
        let page = try FittedDrawingTests.page(content + "S")
        var off = PDF.ArcFitting()
        off.chainCircles = false
        let before = page.fittedDrawing(off)
        #expect(before.fits.count == 1 && before.fits.first?.shape == .circle)
        #expect(before.fits.first?.decidedBy == .gates)
        let fitted = page.fittedDrawing()
        #expect(fitted.fits.isEmpty && fitted.linesReplaced == 0)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["POLYLINE"])
        // In a driver's chords the tolerances' circle stands: with the bound raised it is
        // no polygon's.
        var wide = PDF.ArcFitting()
        wide.gridMaximumChord = 20
        #expect(RepeatedPointTests.kinds(page.fittedDrawing(wide).drawing) == ["CIRCLE"])
    }

    @Test("the longest chord is the options': with it raised the polygon is its circle again")
    func option() throws {
        var wide = PDF.ArcFitting()
        wide.gridMaximumChord = 20
        var polygons = 0
        var circles = 0
        for placement in FewChordCircleTests.placements {
            // Sides of 15.6 grid steps.
            let vertices = FewChordCircleTests.polygon(sides: 16, radius: 40, at: placement)
            if Self.isPolygon(Self.turn(vertices)) { polygons += 1 }
            if Self.turn(vertices, wide)?.circle != nil { circles += 1 }
        }
        #expect(polygons == 40 && circles == 40, "\(polygons) \(circles)")
        let vertices = FewChordCircleTests.polygon(
            sides: 16, radius: 40, at: FewChordCircleTests.placements[3])
        let page = try ClosedChordCircleTests.page(vertices)
        #expect(RepeatedPointTests.kinds(page.fittedDrawing().drawing) == ["POLYLINE"])
        let fitted = page.fittedDrawing(wide)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        #expect(fitted.fits.first?.shape == .circle && fitted.fits.first?.segments == 16)
    }
}
