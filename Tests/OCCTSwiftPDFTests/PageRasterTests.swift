import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// `PDF.Document.raster`: a page's pixels, and where each is on the page and on the sheet.
@Suite("Page raster")
struct PageRasterTests {
    /// A document of one page with a 4 by 4 grey image, its top left quarter black and the rest
    /// white (so a turn or a mirror shows), placed by `placement`.
    static func document(
        imagePlacedBy placement: String, then content: String = "", rotate: Int = 0,
        mediaBox: String = "[0 0 612 792]", pixels: (width: Int, height: Int)? = nil
    ) throws -> PDF.Document {
        let image =
            pixels.map { size in
                MiniPDF.stream(
                    "/Type /XObject /Subtype /Image /Width \(size.width) /Height \(size.height) "
                        + "/ColorSpace /DeviceGray /BitsPerComponent 1 /Filter /ASCIIHexDecode",
                    ">")
            }
            ?? MiniPDF.stream(
                "/Type /XObject /Subtype /Image /Width 4 /Height 4 /ColorSpace /DeviceGray "
                    + "/BitsPerComponent 8 /Filter /ASCIIHexDecode",
                "0000FFFF0000FFFFFFFFFFFFFFFFFFFF>")
        var pdf = MiniPDF(content: "q \(placement) cm /Im0 Do Q \(content)")
        pdf.objects = [image]
        pdf.resources = "<< /XObject << /Im0 {1} >> >>"
        pdf.rotate = rotate
        pdf.mediaBox = mediaBox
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

    /// Whether each quarter of a 4 by 4 picture is dark, or `nil` for one that is mixed.
    ///
    /// In the order top left, top right, lower left, lower right.
    static func darkQuarter(_ image: CGImage) -> [Bool?] {
        let rows = pixels(image)
        guard rows.count == 4, rows.allSatisfy({ $0.count == 4 }) else { return [] }
        return [(0, 0), (0, 2), (2, 0), (2, 2)].map { row, column in
            let values = [0, 1].flatMap { dy in [0, 1].map { dx in rows[row + dy][column + dx] } }
            if values.allSatisfy({ $0 < 64 }) { return true }
            return values.allSatisfy { $0 > 192 } ? false : nil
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
        // 4 pixels over 100 units and 4 over 50: the denser side.
        #expect(image.pixelsPerUnit == 0.08)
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
        #expect(raster.image.width == 4)
        #expect(raster.image.height == 4)
        #expect(raster.area == CGRect(x: 200, y: 300, width: 100, height: 100))
        #expect(Self.darkQuarter(raster.image) == [true, false, false, false])
    }

    @Test("an image turned by a quarter keeps its own pixels, turned")
    func quarterTurn() throws {
        // The unit square's x axis goes up the page and its y axis to the left.
        let document = try Self.document(imagePlacedBy: "0 100 -50 0 250 300")
        let image = try #require(document.pages.first?.images.first)
        let raster = try #require(try document.raster(of: image, onPage: 1))
        #expect(raster.area == CGRect(x: 200, y: 300, width: 50, height: 100))
        #expect(raster.image.width == 4 && raster.image.height == 4)
        // The image's top left is at the unit square's (0, 1): the page's lower left of the box.
        #expect(Self.darkQuarter(raster.image) == [false, false, true, false])
    }

    @Test("an image at an angle is covered in square pixels at its denser side's density")
    func atAnAngle() throws {
        let document = try Self.document(imagePlacedBy: "60 80 -80 60 300 300")
        let image = try #require(document.pages.first?.images.first)
        let raster = try #require(try document.raster(of: image, onPage: 1))
        // 4 pixels over 100 units; the box round the corners is 140 by 140.
        #expect(raster.image.width == 6 && raster.image.height == 6)
        #expect(raster.area == CGRect(x: 220, y: 300, width: 150, height: 150))
    }

    @Test("a scan whose pixels are not quite square on the page keeps its own count each way")
    func scanOnA4() throws {
        // 2480 by 3508 on 595.28 by 841.89: 4.16610 pixels a unit across, 4.16682 up.
        let document = try Self.document(
            imagePlacedBy: "595.28 0 0 841.89 0 0", pixels: (2_480, 3_508))
        let image = try #require(document.pages.first?.images.first)
        let raster = try #require(try document.raster(of: image, onPage: 1))
        #expect(raster.image.width == 2_480)
        #expect(raster.image.height == 3_508)
        let corner = CGPoint(x: 2_480, y: 0).applying(raster.toPage)
        #expect(Self.near(corner, CGPoint(x: 595.28, y: 841.89), 1e-9))
    }

    @Test("a crop box away from the origin: the sheet's origin is its lower left corner")
    func cropBoxOffset() throws {
        let document = try Self.document(
            imagePlacedBy: "100 0 0 100 200 300", mediaBox: "[100 50 712 842]")
        let page = try #require(document.pages.first)
        let raster = try #require(try document.raster(of: page.images[0], onPage: 1))
        let millimetres = 25.4 / 72
        #expect(
            Self.near(
                CGPoint(x: 0, y: 4).applying(raster.toPaper),
                CGPoint(x: 100 * millimetres, y: 250 * millimetres)))
        let whole = try #require(try document.raster(ofPage: 1, pixelsPerUnit: 1))
        #expect(whole.area == CGRect(x: 100, y: 50, width: 612, height: 792))
    }

    @Test("a side that is whole pixels but for rounding error gains no row or column")
    func wholePixels() throws {
        // At the denser side's density the 761.76 units come to a hair over 1,058 pixels.
        var pdf = MiniPDF(content: "0 0 10 10 re f")
        pdf.resources = "<< >>"
        let document = try PDF.read(data: pdf.data())
        // The same sides as an area at that density: the path an image at an angle takes.
        let area = CGRect(x: 0, y: 0, width: 761.76, height: 601.92)
        let density = max(1_058 / 761.76, 836 / 601.92)
        #expect(761.76 * density > 1_058)
        let raster = try #require(
            try document.raster(ofPage: 1, area: area, pixelsPerUnit: density))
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
        #expect(Self.near(CGPoint(x: 4, y: 4).applying(raster.toPage), CGPoint(x: 300, y: 300)))
        let millimetres = 25.4 / 72
        #expect(
            Self.near(
                CGPoint(x: 4, y: 4).applying(raster.toPaper),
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
        let end = CGPoint(x: 4, y: 0).applying(raster.toPaper)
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
        let sliver = CGRect(x: 0, y: 0, width: 1e-9, height: 100)
        #expect(try document.raster(ofPage: 1, area: sliver, pixelsPerUnit: 1) == nil)
        // 612 by 792 units at 12 pixels each is 69.8 million pixels.
        #expect(try document.raster(ofPage: 1, pixelsPerUnit: 12) == nil)
        for density in [1e18, 1e300, .infinity, .nan, -1] {
            #expect(try document.raster(ofPage: 1, pixelsPerUnit: density) == nil)
        }
    }

    @Test("an image placed with next to no height, or of absurd size, gives no raster")
    func absurdImages() throws {
        let flat = try Self.document(imagePlacedBy: "100 0 0 0.00000000001 0 0")
        let squashed = try #require(flat.pages.first?.images.first)
        #expect(try flat.raster(of: squashed, onPage: 1) == nil)

        let huge = try Self.document(
            imagePlacedBy: "612 0 0 792 0 0", pixels: (2_000_000_000, 2_000_000_000))
        let image = try #require(huge.pages.first?.images.first)
        #expect(try huge.raster(of: image, onPage: 1) == nil)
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
