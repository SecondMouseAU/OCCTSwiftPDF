import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A grid whose offset along one axis falls on half a thousandth of a point is written with two
/// remainders a thousandth apart, and is still the page's grid (issue 147).
@Suite("Page grid with a rounded offset")
struct PageGridOffsetTests {
    /// Strokes of `el39.pdf` (Acrobat Distiller) as the file has them, one line each: every
    /// position is on steps of 0.06 point, the x on whole steps and the y 0.0505 point off, so
    /// that the three decimals leave 0.051 on some (186.051) and 0.050 on others (511.790).
    static let strokes: [String] = [
        "277.2 186.051 m 265.68 186.051 l S", "277.2 186.051 m 265.68 188.511 l S",
        "277.2 188.511 m 265.68 188.511 l S", "265.02 181.911 m 265.02 180.291 l S",
        "264.6 179.871 m 263.7 179.871 l S", "265.98 195.231 m 265.98 188.511 l S",
        "265.98 186.051 m 265.98 182.931 l S", "288.72 186.051 m 277.2 186.051 l S",
        "288.72 186.051 m 288.72 188.511 l S", "269.82 177.231 m 265.14 177.231 l S",
        "277.14 185.211 m 277.14 184.671 l S", "273.6 185.211 m 273.6 184.671 l S",
        "364.98 511.79 m 364.98 514.01 l S", "411.24 511.79 m 411.24 516.411 l S",
        "418.32 511.79 m 411.24 511.79 l S", "418.32 511.79 m 418.32 516.411 l S",
        "418.32 511.79 m 363.84 511.79 l S", "364.98 561.11 m 364.98 563.331 l S",
        "418.32 521.93 m 418.32 523.671 l S", "419.7 521.93 m 418.32 521.93 l S",
        "418.32 551.451 m 418.32 553.19 l S", "305.34 508.31 m 305.34 508.971 l S",
        "306.54 509.451 m 306.54 508.31 l S", "293.58 519.23 m 293.58 622.31 l S",
        "287.04 520.37 m 241.92 520.37 l S", "227.94 622.31 m 227.94 726.711 l S",
    ]

    /// The subpath of `el39.pdf` that starts `270.96 185.211 m`: a lens of two arcs in four
    /// curves, 0.2 mm across, that ends one step from its start.
    ///
    /// The reference has an `ARC` of 180 degrees and one of 121 there; it is no circle.
    static let lens = """
        270.96 185.211 m
        270.78 185.211 270.72 185.091 270.72 184.971 c
        270.72 184.791 270.84 184.671 270.96 184.671 c
        271.08 184.671 271.2 184.791 271.2 184.971 c
        271.2 185.091 271.08 185.151 271.02 185.211 c
        S
        """

    /// The subpath of `el23.pdf` that starts `407.16 397.611 m`: an open arc of four curves
    /// whose ends are two steps apart, where the reference has an `ARC` of 318.5 degrees.
    static let openArc = """
        407.16 397.611 m
        407.34 397.611 407.46 397.731 407.46 397.911 c
        407.46 398.031 407.28 398.211 407.16 398.211 c
        406.98 398.211 406.86 398.031 406.86 397.911 c
        406.86 397.731 406.92 397.611 407.04 397.611 c
        S
        """

    static func page(_ strokes: [String], _ more: String = "") throws -> PDF.Page {
        try FittedDrawingTests.page(
            "0.24 w 1 J 1 j\n" + strokes.joined(separator: "\n") + "\n" + more)
    }

    static func step(_ page: PDF.Page) -> Double {
        PageGrid.step(of: page.paths, scale: 25.4 / 72)
    }

    @Test("Two remainders a thousandth apart along one axis are one grid")
    func roundedOffset() throws {
        #expect(abs(Self.step(try Self.page(Self.strokes)) - 0.06) < 1e-9)
        // The same with the axes changed over: the rounding may be along either.
        let turned = Self.strokes.map { stroke -> String in
            let parts = stroke.split(separator: " ")
            return "\(parts[1]) \(parts[0]) m \(parts[4]) \(parts[3]) l S"
        }
        #expect(abs(Self.step(try Self.page(turned)) - 0.06) < 1e-9)
    }

    @Test("A third remainder, or two that are not a thousandth apart, is no grid")
    func strayRemainder() throws {
        #expect(abs(Self.step(try Self.page(Self.strokes)) - 0.06) < 1e-9)
        // 186.053 beside 186.051 and 511.790: three remainders of the step.
        let third = try Self.page(Self.strokes + ["300 186.053 m 300.6 186.053 l S"])
        #expect(Self.step(third) == 0)
        // The strokes that have 0.050 moved 0.002 down: remainders 0.051 and 0.048.
        let apart = Self.strokes.map { $0.replacingOccurrences(of: "511.79 ", with: "511.788 ") }
        #expect(apart != Self.strokes)
        #expect(Self.step(try Self.page(apart)) == 0)
    }

    @Test("The rounding along both axes at once is no grid")
    func bothAxes() throws {
        #expect(abs(Self.step(try Self.page(Self.strokes)) - 0.06) < 1e-9)
        // One x a thousandth off as well: no axis is left whose divisor is a step.
        let both = try Self.page(Self.strokes + ["300.001 186.051 m 300.601 186.051 l S"])
        #expect(Self.step(both) == 0)
    }

    @Test("A page written at full precision has no grid, whatever one axis shows")
    func fullPrecision() throws {
        #expect(abs(Self.step(try Self.page(Self.strokes)) - 0.06) < 1e-9)
        // The y of each stroke moved by its own share of a point, six decimals kept.
        let moved = Self.strokes.enumerated().map { index, stroke -> String in
            let parts = stroke.split(separator: " ").map(String.init)
            let by = Double(index + 1) * 0.003817
            func y(_ text: String) -> String { String(format: "%.6f", (Double(text) ?? 0) + by) }
            return "\(parts[0]) \(y(parts[1])) m \(parts[3]) \(y(parts[4])) l S"
        }
        #expect(Self.step(try Self.page(moved)) == 0)
    }

    @Test("A lens and an open arc that end a step or two from their start stay open")
    func realOpenings() throws {
        let page = try Self.page(Self.strokes, Self.lens + "\n" + Self.openArc)
        #expect(abs(Self.step(page) - 0.06) < 1e-9)
        let fitted = page.fittedDrawing()
        #expect(!fitted.fits.isEmpty)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc })
        #expect(GridGapCircleTests.kinds(fitted).circles == 0)
    }

    @Test(
        "el39.pdf and el23.pdf show their grid, and the lens and the open arc are no circles",
        .enabled(
            if: CorpusTests.exists("tecs-pairs/el39.pdf")
                && CorpusTests.exists("tecs-pairs/el23.pdf")))
    func distillerSheets() throws {
        for (name, x, y) in [("el39", 65.2442, 114.3157), ("el23", 140.3683, 66.2690)] {
            let document = try PDF.read(
                contentsOf: CorpusTests.file("tecs-pairs/\(name).pdf"), maximumPages: 1)
            let page = try #require(document.pages.first)
            #expect(abs(Self.step(page) - 0.06) < 1e-9)
            let near = page.fittedDrawing().fits.filter {
                hypot($0.center.x - x, $0.center.y - y) < 0.05
            }
            #expect(!near.isEmpty)
            #expect(near.allSatisfy { $0.shape == .arc })
        }
    }
}
