import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A closed stroke of six chords is a hexagon and stays its chords, on any grid (issue 106).
///
/// On the paired sheets Acrobat Distiller wrote, each such stroke is the hexagon of a symbol
/// drawn round a small circle, and the circle is beside it in four curves.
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
    /// one path as the sheets have them, with a vertex at `turn` degrees, and a staircase
    /// that shows the page's grid.
    ///
    /// Each centre is off the grid by its own fraction of a step
    /// (``FewChordCircleTests/placements``). With `twice` the first vertex is written twice.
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

    @Test(
        "a regular hexagon is its six chords at every size and placement",
        arguments: [0.06, 0.24])
    func hexagons(step: Double) throws {
        // 4.0 to 20.7 grid steps is what the 1,429 of the sheets measure on Distiller's grid;
        // 40 and 120 are a symbol of 0.85 and 2.5 mm there.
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
