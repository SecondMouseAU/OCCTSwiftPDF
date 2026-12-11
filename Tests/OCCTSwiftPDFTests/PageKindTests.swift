import Foundation
import Testing

@testable import OCCTSwiftPDF

/// `PDF.Page.kind` on pages whose painted content is, or is not, something `drawing()` draws.
@Suite("Page kind")
struct PageKindTests {
    /// `count` white rectangles painted by `paint`, 4 segments each, as under a bitmap in strips.
    static func boxes(_ count: Int, _ paint: String = "f") -> String {
        "1 g " + (0..<count).map { "10 \($0 * 10) 500 10 re \(paint)" }.joined(separator: " ")
    }

    static func page(_ placement: String, _ content: String) throws -> PDF.Page {
        try InterpreterTests.page(imagePlacedBy: placement, then: content)
    }

    /// 0.4 of the 612 by 792 sheet.
    static let band = "612 0 0 316.8 0 0"

    @Test(
        "a full-page image and 200 or more filled-only segments are raster",
        arguments: ["f", "F", "f*"], [50, 71])
    func fillsOnly(paint: String, count: Int) throws {
        let page = try Self.page(InterpreterTests.fullPage, Self.boxes(count, paint))
        #expect(page.segmentCount == count * 4)
        #expect(page.drawing().entities.isEmpty)
        #expect(page.drawing().skipped["FILL"] == count)
        #expect(page.kind == .raster)
    }

    @Test("a stroked page border is not drawn, so fills and a border are raster")
    func fillsAndBorder() throws {
        for paint in ["S", "s", "B"] {
            let page = try Self.page(
                InterpreterTests.fullPage, "\(Self.boxes(49)) 0 0 612 792 re \(paint)")
            #expect(page.segmentCount == 200, "\(paint)")
            #expect(page.drawing().entities.isEmpty, "\(paint)")
            #expect(page.drawing().skipped["PAGE BORDER"] == 1, "\(paint)")
            #expect(page.kind == .raster, "\(paint)")
        }
    }

    /// One thing `drawing()` draws: each is to keep a page with an image from being raster.
    static let drawn = [
        "0 0 0 RG 10 700 m 500 700 l S",
        "10 700 m 100 750 200 650 300 700 c S",
        "10 700 50 50 re B",
        "10 700 50 50 re b*",
        "0 g BT /F1 10 Tf 100 700 Td (R 25) Tj ET",
        "BT /F1 10 Tf 3 Tr 100 700 Td (R 25) Tj ET",
    ]

    @Test(
        "anything drawn over a full-page image among many fills leaves the page mixed",
        arguments: drawn)
    func drawnOverScan(content: String) throws {
        let page = try Self.page(InterpreterTests.fullPage, "\(Self.boxes(50)) \(content)")
        #expect(page.drawing().entities.count == 1)
        #expect(page.kind == .mixed)
    }

    @Test("with an image over a quarter to under a half, what is drawn decides raster or mixed")
    func betweenQuarterAndHalf() throws {
        let filled = try Self.page(Self.band, Self.boxes(3))
        #expect(abs(filled.imageCoverage - 0.4) < 1e-9)
        #expect(filled.kind == .raster)
        for content in Self.drawn {
            let page = try Self.page(Self.band, content)
            #expect(page.drawing().entities.count == 1, "\(content)")
            #expect(page.kind == .mixed, "\(content)")
        }
    }

    @Test("text with no characters is not drawn, so it leaves a scan raster")
    func textWithoutCharacters() throws {
        // A CID font with no way from its codes to characters, read without PDFKit.
        var pdf = MiniPDF(
            content: "q 612 0 0 792 0 0 cm /Im0 Do Q \(Self.boxes(50)) "
                + "BT /F2 10 Tf 100 700 Td <002200230024> Tj ET")
        pdf.objects = [
            MiniPDF.stream(
                "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray "
                    + "/BitsPerComponent 8", "\u{7F}"),
            "<< /Type /Font /Subtype /Type0 /BaseFont /X /Encoding /Identity-H "
                + "/DescendantFonts [{3}] >>",
            "<< /Type /Font /Subtype /CIDFontType0 /BaseFont /X "
                + "/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> >>",
        ]
        pdf.resources = "<< /XObject << /Im0 {1} >> /Font << /F2 {2} >> >>"
        let document = try PDF.read(
            contentsOf: try pdf.file(), maximumPages: nil, crossCheck: false)
        let page = try #require(document.pages.first)
        #expect(page.texts.count == 1)
        #expect(page.drawing().skipped["TEXT"] == 1)
        #expect(page.drawing().entities.isEmpty)
        #expect(page.kind == .raster)
    }

    @Test("under a quarter of the page, fills alone are still vector")
    func smallImageAndFills() throws {
        let page = try Self.page("612 0 0 150 0 0", Self.boxes(50))
        #expect(page.drawing().entities.isEmpty)
        #expect(page.kind == .vector)
    }
}
