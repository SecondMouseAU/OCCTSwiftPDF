import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The device step of a page as `PDF.Page.deviceStep` gives it to a caller, on pages written
/// by hand.
@Suite("Device step of a page")
struct PageDeviceStepTests {
    /// The first page of a PDF with the content stream `content`.
    static func page(_ content: String) throws -> PDF.Page {
        try #require(try PDF.read(contentsOf: try MiniPDF(content: content).file()).pages.first)
    }

    /// A page of 40 strokes of two segments whose pen positions are `step` points apart
    /// across and `rise` up, from `origin`.
    static func page(step: Double, rise: Double, origin: Double) throws -> PDF.Page {
        var content = ""
        for stroke in 0..<40 {
            let x: Double = origin + step * Double(stroke * 7)
            let y: Double = origin + rise * Double(stroke * stroke % 11)
            content += String(
                format: "%.4f %.4f m %.4f %.4f l %.4f %.4f l S\n", x, y, x + step * 3, y + rise,
                x + step * 5, y + rise * 4)
        }
        return try page(content)
    }

    @Test("a page whose pen positions lie on a grid has its step in millimetres on the paper")
    func onAGrid() throws {
        // 0.24 point is a unit at 300 to the inch, and 0.12 at 600.
        for (points, perInch) in [(0.24, 300.0), (0.12, 600.0)] {
            let page = try Self.page(step: points, rise: points, origin: 100.08)
            #expect(abs(page.deviceStep - 25.4 / perInch) < 1e-9, "\(page.deviceStep)")
        }
    }

    @Test("a page whose pen positions lie on no grid has none")
    func onNoGrid() throws {
        // Positions 0.137 point apart across and 0.101 up share no step over a thousandth.
        #expect(try Self.page(step: 0.137, rise: 0.101, origin: 100.001).deviceStep == 0)
        // Nor does an empty page, or one with too few positions to show a grid.
        #expect(try Self.page("").deviceStep == 0)
        #expect(try Self.page("100.08 100.08 m 100.32 100.56 l S").deviceStep == 0)
    }
}
