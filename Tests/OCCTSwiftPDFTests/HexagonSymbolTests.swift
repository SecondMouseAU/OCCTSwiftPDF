import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// On the sheets Acrobat Distiller wrote, a closed stroke of six chords is the hexagon of a
/// symbol drawn round a small circle, and it stays its chords (issue 106).
///
/// The circle is beside it in four curves. On Acrobat PDFWriter's coarse grid there are
/// circles of six chords too (issue 107), which are not read either. Four things each keep
/// a hexagon from the closed-stroke rule today: six chords are under its floor
/// (`CurveClassifier.fewestCoarseChords`, and `minimumLineSegments` at its default); seven
/// points show no grid (`CoordinateGrid` asks eight), so the stroke is on none of the grids
/// the rule applies to; a side of more than `gridMaximumChord` grid steps is no chord a
/// driver cuts; and the first vertex is written once. ``floor()`` fails where the first
/// alone goes, ``page()`` where the first two go together, and
/// ``hexagons(step:)`` only where all the rule asks of a stroke goes.
@Suite("Hexagon symbol")
struct HexagonSymbolTests {
    /// The symbol of `ec05.pdf` `p1:op10445`: a circle of four curves with a segment of no
    /// length between the halves, then the hexagon round it, closed by its sixth chord.
    static let symbol = """
        0.18 w
        634.32 323.008 m
        634.08 323.008 633.96 322.828 633.96 322.588 c
        633.96 322.348 634.08 322.228 634.32 322.228 c
        634.32 322.228 l
        634.56 322.228 634.74 322.348 634.74 322.588 c
        634.74 322.828 634.56 323.008 634.32 323.008 c
        634.86 322.528 m
        634.5 322.168 l
        634.02 322.288 l
        633.9 322.768 l
        634.26 323.128 l
        634.74 323.008 l
        634.86 322.528 l
        S
        """

    /// A page of 40 regular hexagons of circumradius `radius` grid steps, each a subpath of
    /// one path as the sheets have them, with a vertex at `turn` degrees, and a staircase.
    ///
    /// Each centre is off the grid by its own fraction of a step
    /// (``FewChordCircleTests/placements``). With `twice` the first vertex is written twice.
    /// The staircase is a subpath of nine points, the one that shows a grid: it sets the
    /// noise the page's other subpaths are read with, and gives a hexagon no grid of its
    /// own.
    static func page(radius: Double, turn: Double, step: Double, twice: Bool) throws -> PDF.Page {
        var content = "0.18 w\n"
        func write(_ x: Int, _ y: Int, _ operation: String) {
            content += String(
                format: "%.2f %.2f %@\n", Double(x) * step, Double(y) * step, operation)
        }
        for (index, placement) in FewChordCircleTests.placements.enumerated() {
            let centre = (
                x: 400 + Double(index % 8) * 300 + placement.x,
                y: 400 + Double(index / 8) * 300 + placement.y
            )
            var vertices = SteppedCutTests.stepped(
                radius: radius, parts: 6, centre: centre, first: turn * .pi / 180)
            if twice { vertices.insert(vertices[0], at: 0) }
            for (position, vertex) in vertices.enumerated() {
                write(vertex.0, vertex.1, position == 0 ? "m" : "l")
            }
        }
        for stair in 0..<9 {
            write(100 + 50 * ((stair + 1) / 2), 100 + stair / 2, stair == 0 ? "m" : "l")
        }
        var pdf = MiniPDF(content: content + "S")
        pdf.mediaBox = "[0 0 842 1191]"
        return try #require(try PDF.read(contentsOf: try pdf.file()).pages.first)
    }

    @Test("the symbol of the sheets is one circle of curves and a hexagon of chords")
    func sheet() throws {
        var pdf = MiniPDF(content: Self.symbol)
        pdf.mediaBox = "[0 0 842 1191]"
        let page = try #require(try PDF.read(contentsOf: try pdf.file()).pages.first)
        let fitted = page.fittedDrawing()
        #expect(fitted.fits.count == 1)
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle && fit.input == .curves && fit.segments == 4)
        // The reference has this circle at 0.156 mm, and six lines of 0.180 mm round it.
        #expect(abs(fit.radius - 0.140) < 0.002, "\(fit.radius)")
        #expect(fitted.linesReplaced == 0)
        let kinds = RepeatedPointTests.kinds(fitted.drawing)
        #expect(kinds.filter { $0 == "CIRCLE" }.count == 1)
        #expect(kinds.filter { $0 == "POLYLINE" }.count == 1)
        // The hexagon's corners lie round the same centre, a sixth to two fifths farther out
        // on this grid: the circle fitted to them is not the one that was drawn.
        var corners: [DXF.Point] = []
        for entity in fitted.drawing.entities {
            if case .polyline(let vertices, _, _, _) = entity { corners = vertices.map(\.point) }
        }
        #expect(corners.count == 7)
        let distances = corners.map {
            (($0.x - fit.center.x) * ($0.x - fit.center.x)
                + ($0.y - fit.center.y) * ($0.y - fit.center.y)).squareRoot()
        }
        #expect((distances.min() ?? 0) > 1.1 * fit.radius, "\(distances)")
        #expect((distances.max() ?? 1) < 1.45 * fit.radius, "\(distances)")
    }

    /// A regular hexagon of `radius` grid steps on the grid of 300 to the inch, the first
    /// vertex written twice: sides of a driver's length where `radius` is 1.5 to 3.
    static func marked(
        radius: Double, at placement: (x: Double, y: Double, turn: Double)
    ) -> [(Int, Int)] {
        FewChordCircleTests.marked(
            FewChordCircleTests.polygon(sides: 6, radius: radius, at: placement))
    }

    /// Whether the closed-stroke rule takes `vertices`, on the grid of 300 to the inch, for
    /// a caller that allows arcs of six chords.
    static func taken(_ vertices: [(Int, Int)]) -> Bool {
        let (elements, grid) = ClosedChordCircleTests.elements(vertices)
        var options = PDF.ArcFitting()
        options.minimumLineSegments = 6
        return CurveClassifier.closedChordCircle(
            elements, sigma: grid / 12.0.squareRoot(), grid: grid, options) != nil
    }

    @Test("the floor of seven chords alone refuses a hexagon in a driver's chords")
    func floor() throws {
        // Everything else is given: the grid is one the rule applies to and is handed to
        // it, the sides are 1.6 to 2.9 grid steps, the first vertex is written twice, and
        // the caller allows six chords. Fails with `fewestCoarseChords` at six.
        var asked = 0
        for radius in [1.6, 2.0, 2.4, 2.9] {
            for placement in FewChordCircleTests.placements {
                let vertices = Self.marked(radius: radius, at: placement)
                guard Set(vertices.map { [$0.0, $0.1] }).count == 6 else { continue }
                asked += 1
                #expect(!Self.taken(vertices), "\(radius) \(placement)")
            }
        }
        #expect(asked > 120, "\(asked)")
        // The same call takes a turn of seven chords that the driver cut.
        #expect(Self.taken(FewChordCircleTests.seven))
    }

    @Test("a page of hexagons in a driver's chords has no fit for a caller that allows six")
    func page() throws {
        // What `floor()` asks, through the page: here the floor and the eight points a
        // grid is read from each refuse the stroke, and the test fails with both gone.
        var options = PDF.ArcFitting()
        options.minimumLineSegments = 6
        for radius in [1.6, 2.0, 2.4, 2.9] {
            let fitted = try Self.page(radius: radius, turn: 10, step: 0.24, twice: true)
                .fittedDrawing(options)
            #expect(fitted.fits.isEmpty, "\(radius) \(fitted.fits.count)")
            #expect(fitted.linesReplaced == 0)
            let kinds = RepeatedPointTests.kinds(fitted.drawing)
            #expect(kinds.count == 41 && kinds.allSatisfy { $0 == "POLYLINE" }, "\(kinds)")
        }
    }

    @Test(
        "a regular hexagon of the sheets' sizes is its six chords at every placement",
        arguments: [0.06, 0.24])
    func hexagons(step: Double) throws {
        // 4.0 to 20.7 grid steps is what the 1,429 of the sheets measure on Distiller's grid;
        // 40 and 120 are a symbol of 0.85 and 2.5 mm there. Their sides are over what a
        // driver cuts, so this pins what the pages read as and bites only with every
        // question of the rule gone: the floor, the grid, the length of the chords and the
        // first vertex.
        var pages = 0
        for radius in [4.0, 6.5, 10, 20.7, 40, 120] {
            for turn in [0.0, 15, 30] {
                for twice in [false, true] {
                    let fitted = try Self.page(
                        radius: radius, turn: turn, step: step, twice: twice
                    ).fittedDrawing()
                    #expect(fitted.fits.isEmpty, "\(radius) \(turn) \(twice)")
                    #expect(fitted.ellipses.isEmpty && fitted.linesReplaced == 0)
                    let kinds = RepeatedPointTests.kinds(fitted.drawing)
                    #expect(kinds.count == 41 && kinds.allSatisfy { $0 == "POLYLINE" }, "\(kinds)")
                    pages += 1
                }
            }
        }
        #expect(pages == 36)
    }
}
