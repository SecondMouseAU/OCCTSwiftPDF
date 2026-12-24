import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// `PDF.Document.raster`: a page's pixels, and where each is on the page and on the sheet.
@Suite("Page raster")
struct PageRasterTests {
    /// A document of one page with a 2 by 2 grey image (black, white over white, black, rows from
    /// the top) placed by `placement`.
    static func document(
        imagePlacedBy placement: String, then content: String = "", rotate: Int = 0
    ) throws -> PDF.Document {
        var pdf = MiniPDF(content: "q \(placement) cm /Im0 Do Q \(content)")
        pdf.objects = [
            MiniPDF.stream(
                "/Type /XObject /Subtype /Image /Width 2 /Height 2 /ColorSpace /DeviceGray "
                    + "/BitsPerComponent 8 /Filter /ASCIIHexDecode", "00FFFF00>")
        ]
        pdf.resources = "<< /XObject << /Im0 {1} >> >>"
        pdf.rotate = rotate
        return try PDF.read(data: pdf.data())
    }

    /// The grey value of each pixel, rows from the top.
    static func pixels(_ image: CGImage) -> [[UInt8]] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.interpolationQuality = .none
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return (0..<image.height).map { row in
            Array(bytes[(row * image.width)..<((row + 1) * image.width)])
        }
    }

    static func near(_ a: CGPoint, _ b: CGPoint, _ tolerance: Double = 1e-9) -> Bool {
        abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
    }

    @Test("an image says how it was placed and how dense its pixels are")
    func placement() throws {
        let document = try Self.document(imagePlacedBy: "100 0 0 50 200 300")
        let image = try #require(document.pages.first?.images.first)
        #expect(image.transform == CGAffineTransform(a: 100, b: 0, c: 0, d: 50, tx: 200, ty: 300))
        #expect(image.bounds == CGRect(x: 200, y: 300, width: 100, height: 50))
        // 2 pixels over 100 units and 2 over 50: the denser side.
        #expect(image.pixelsPerUnit == 0.04)
    }

    @Test("an inline image has no pixel density, and no raster of its own")
    func inlineImage() throws {
        let content = "q 100 0 0 100 0 0 cm BI /W 1 /H 1 /CS /G /BPC 8 ID \u{7F} EI Q"
        let document = try PDF.read(data: MiniPDF(content: content).data())
        let image = try #require(document.pages.first?.images.first)
        #expect(image.pixelsPerUnit == nil)
        #expect(try document.raster(of: image, onPage: 1) == nil)
    }

    @Test("the raster of an upright image has that image's pixels")
    func ownPixels() throws {
        let document = try Self.document(imagePlacedBy: "100 0 0 100 200 300")
        let image = try #require(document.pages.first?.images.first)
        let raster = try #require(try document.raster(of: image, onPage: 1))
        #expect(raster.image.width == 2)
        #expect(raster.image.height == 2)
        #expect(raster.pixelsPerUnit == 0.02)
        #expect(raster.area == CGRect(x: 200, y: 300, width: 100, height: 100))
        let rows = Self.pixels(raster.image)
        #expect(rows[0][0] < 64 && rows[1][1] < 64)
        #expect(rows[0][1] > 192 && rows[1][0] > 192)
    }

    @Test("an image at its own density gains no row or column from rounding")
    func wholePixels() throws {
        // At the denser side's density the 761.76 units come to a hair over 1,058 pixels.
        var pdf = MiniPDF(content: "q 761.76 0 0 601.92 0 0 cm /Im0 Do Q")
        let body = String(repeating: "\u{7F}", count: 1_058 * 836)
        pdf.objects = [
            MiniPDF.stream(
                "/Type /XObject /Subtype /Image /Width 1058 /Height 836 /ColorSpace /DeviceGray "
                    + "/BitsPerComponent 8", body)
        ]
        pdf.resources = "<< /XObject << /Im0 {1} >> >>"
        let document = try PDF.read(data: pdf.data())
        let image = try #require(document.pages.first?.images.first)
        let raster = try #require(try document.raster(of: image, onPage: 1))
        #expect(raster.image.width == 1_058)
        #expect(raster.image.height == 836)
    }

    @Test("a pixel position goes to the page, and to millimetres on the sheet")
    func transforms() throws {
        let document = try Self.document(imagePlacedBy: "100 0 0 100 200 300")
        let page = try #require(document.pages.first)
        let raster = try #require(try document.raster(of: page.images[0], onPage: 1))
        // The top left corner of the picture is the image's upper left corner on the page.
        #expect(Self.near(CGPoint.zero.applying(raster.toPage), CGPoint(x: 200, y: 400)))
        #expect(Self.near(CGPoint(x: 2, y: 2).applying(raster.toPage), CGPoint(x: 300, y: 300)))
        let millimetres = 25.4 / 72
        #expect(
            Self.near(
                CGPoint(x: 2, y: 2).applying(raster.toPaper),
                CGPoint(x: 300 * millimetres, y: 300 * millimetres)))
    }

    @Test("on a turned page a pixel goes to the upright sheet, as an entity does")
    func turnedPage() throws {
        let line = "0 0 0 RG 200 400 m 300 400 l S"
        let document = try Self.document(
            imagePlacedBy: "100 0 0 100 200 300", then: line, rotate: 90)
        let page = try #require(document.pages.first)
        let raster = try #require(try document.raster(of: page.images[0], onPage: 1))
        // The stroke runs along the picture's top edge, from its left corner to its right.
        let entity = try #require(page.drawing().entities.first)
        guard case .line(let drawn) = entity else {
            Issue.record("the stroke is not a line")
            return
        }
        let start = CGPoint.zero.applying(raster.toPaper)
        let end = CGPoint(x: 2, y: 0).applying(raster.toPaper)
        #expect(Self.near(start, CGPoint(x: drawn.a.x, y: drawn.a.y), 1e-6))
        #expect(Self.near(end, CGPoint(x: drawn.b.x, y: drawn.b.y), 1e-6))
    }

    @Test("a whole page at a chosen density, and what is painted over the image is in it")
    func wholePage() throws {
        let document = try Self.document(
            imagePlacedBy: "612 0 0 792 0 0", then: "0 g 0 0 612 792 re f")
        let raster = try #require(try document.raster(ofPage: 1, pixelsPerUnit: 0.5))
        #expect(raster.image.width == 306)
        #expect(raster.image.height == 396)
        #expect(raster.area == CGRect(x: 0, y: 0, width: 612, height: 792))
        // The black fill over the image, not the image's white corner.
        #expect(Self.pixels(raster.image)[0][305] < 64)
    }

    @Test("no raster for a page that was not read, an empty area or too many pixels")
    func refusals() throws {
        let document = try Self.document(imagePlacedBy: "612 0 0 792 0 0")
        #expect(try document.raster(ofPage: 2, pixelsPerUnit: 1) == nil)
        #expect(try document.raster(ofPage: 1, area: .zero, pixelsPerUnit: 1) == nil)
        #expect(try document.raster(ofPage: 1, pixelsPerUnit: 0) == nil)
        // 612 by 792 units at 12 pixels each is 69.8 million pixels.
        #expect(try document.raster(ofPage: 1, pixelsPerUnit: 12) == nil)
    }

    @Test("a document read from a file that has gone cannot be rendered")
    func missingFile() throws {
        var document = try Self.document(imagePlacedBy: "612 0 0 792 0 0")
        document.data = nil
        document.url = URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString).pdf")
        #expect(throws: PDF.Error.cannotOpen) {
            try document.raster(ofPage: 1, pixelsPerUnit: 1)
        }
    }
}
