import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Paths, transforms, Form XObjects and layers, on PDFs written by hand.
@Suite("Interpreter")
struct InterpreterTests {
    static func page(_ pdf: MiniPDF) throws -> PDF.Page {
        let document = try PDF.read(contentsOf: try pdf.file())
        return try #require(document.pages.first)
    }

    static func close(_ a: CGPoint, _ b: CGPoint, _ tolerance: Double = 1e-9) -> Bool {
        abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
    }

    @Test("a line is placed by the transform, and its width scaled with it")
    func lineUnderTransform() throws {
        let page = try Self.page(MiniPDF(content: "q 2 0 0 2 10 20 cm 0 0 m 100 0 l S Q"))
        let path = try #require(page.paths.first)
        #expect(path.paint == .stroke)
        #expect(Self.close(path.subpaths[0].start, CGPoint(x: 10, y: 20)))
        #expect(path.subpaths[0].segments == [.line(to: CGPoint(x: 210, y: 20))])
        #expect(abs(path.lineWidth - 2) < 1e-9)
        #expect(page.kind == .vector)
    }

    @Test("a rectangle is a closed polyline in the drawing, in millimetres")
    func rectangle() throws {
        let page = try Self.page(MiniPDF(content: "72 72 144 72 re S"))
        let drawing = page.drawing()
        #expect(drawing.entities.count == 1)
        guard case .polyline(let vertices, let closed, _, _) = drawing.entities.first else {
            Issue.record("not a polyline")
            return
        }
        #expect(closed)
        #expect(vertices.count == 4)
        // One inch is 25.4 mm.
        #expect(abs(vertices[0].point.x - 25.4) < 1e-9 && abs(vertices[0].point.y - 25.4) < 1e-9)
        #expect(abs(vertices[2].point.x - 76.2) < 1e-9 && abs(vertices[2].point.y - 50.8) < 1e-9)
        #expect(drawing.insUnits == 4)
    }

    @Test("a circle drawn as four curves becomes four splines that fit as arcs near its radius")
    func circleBecomesArcs() throws {
        // The usual four-curve circle of radius 72 (one inch) about (200, 200).
        let k = 0.5522847498 * 72
        let content = """
            272 200 m 272 \(200 + k) \(200 + k) 272 200 272 c
            \(200 - k) 272 128 \(200 + k) 128 200 c
            128 \(200 - k) \(200 - k) 128 200 128 c
            \(200 + k) 128 272 \(200 - k) 272 200 c S
            """
        let drawing = try Self.page(MiniPDF(content: content)).drawing()
        #expect(drawing.counts.spline == 4)
        for entity in drawing.entities {
            let fit = try #require(entity.fitted(tolerance: 0.01))
            #expect(fit.deviation <= 0.01)
            for piece in fit.pieces {
                let segment = piece.segment
                #expect(segment.isArc)
                let chord = segment.start.distance(to: segment.end)
                let radius = chord / (2 * sin(abs(segment.sweep) / 2))
                // SwiftDXF's fit holds each piece within the tolerance of the curve, not the
                // radius: the two arcs per quarter come out about 25.29 mm, 0.44 percent short of
                // 25.4. `fittedDrawing()` tests the whole circle instead (FittedDrawingTests).
                #expect(abs(radius - 25.4) < 0.15, "radius \(radius)")
            }
        }
    }

    @Test("a Form XObject is followed with its matrix, and named in the source")
    func formXObject() throws {
        var pdf = MiniPDF(content: "q 1 0 0 1 100 50 cm /Fm0 Do Q")
        pdf.objects = [
            MiniPDF.stream(
                "/Type /XObject /Subtype /Form /BBox [0 0 100 100] /Matrix [2 0 0 2 0 0]",
                "0 0 m 10 0 l S")
        ]
        pdf.resources = "<< /XObject << /Fm0 {1} >> >>"
        let page = try Self.page(pdf)
        let path = try #require(page.paths.first)
        #expect(Self.close(path.subpaths[0].start, CGPoint(x: 100, y: 50)))
        #expect(path.subpaths[0].segments == [.line(to: CGPoint(x: 120, y: 50))])
        #expect(path.source.forms == ["Fm0#1"])
        #expect(page.formInvocations == 1)
        #expect(page.drawing().identities.first?.via == ["Fm0#1"])
    }

    @Test("marked content for an optional content group puts its paths on that layer")
    func layers() throws {
        var pdf = MiniPDF(
            content: "/OC /oc1 BDC 0 0 m 10 10 l S EMC /Span BMC 0 0 m 5 0 l S EMC")
        pdf.objects = ["<< /Type /OCG /Name (Dimensions) >>"]
        pdf.resources = "<< /Properties << /oc1 {1} >> >>"
        pdf.catalogExtra = "/OCProperties << /OCGs [{1}] /D << /ON [{1}] >> >>"
        let document = try PDF.read(contentsOf: try pdf.file())
        #expect(document.layers == ["Dimensions"])
        let page = try #require(document.pages.first)
        #expect(page.paths.map(\.layer) == ["Dimensions", nil])
        #expect(page.layers == ["Dimensions"])
        let drawing = page.drawing()
        #expect(drawing.layers.map(\.name) == ["0", "Dimensions"])
    }

    @Test("a path used only to clip is counted and not drawn")
    func clipOnly() throws {
        let page = try Self.page(MiniPDF(content: "0 0 100 100 re W n 0 0 m 10 0 l S"))
        #expect(page.paths.count == 1)
        #expect(page.clipPaths == 1)
    }

    @Test("an image over the page makes it raster; a small one leaves it vector")
    func classification() throws {
        let image = MiniPDF.stream(
            "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray "
                + "/BitsPerComponent 8", "\u{7F}")
        var scan = MiniPDF(content: "q 612 0 0 792 0 0 cm /Im0 Do Q")
        scan.objects = [image]
        scan.resources = "<< /XObject << /Im0 {1} >> >>"
        let scanned = try Self.page(scan)
        #expect(scanned.kind == .raster)
        #expect(abs(scanned.imageCoverage - 1) < 1e-9)

        var logo = MiniPDF(content: "q 100 0 0 50 500 700 cm /Im0 Do Q 0 0 m 300 300 l S")
        logo.objects = [image]
        logo.resources = "<< /XObject << /Im0 {1} >> >>"
        #expect(try Self.page(logo).kind == .vector)
    }

    /// A page with one 1 by 1 image placed by `placement` (a `cm` matrix) and `content` after it,
    /// with Helvetica as `/F1`, on the 612 by 792 sheet `MiniPDF` writes.
    static func page(
        imagePlacedBy placement: String, then content: String = ""
    ) throws -> PDF.Page {
        var pdf = MiniPDF(content: "q \(placement) cm /Im0 Do Q \(content)")
        pdf.objects = [
            MiniPDF.stream(
                "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray "
                    + "/BitsPerComponent 8", "\u{7F}")
        ]
        pdf.resources = "<< /XObject << /Im0 {1} >> /Font << /F1 \(MiniPDF.helvetica) >> >>"
        return try Self.page(pdf)
    }

    static let fullPage = "612 0 0 792 0 0"

    @Test("a scanned page draws nothing and counts its image")
    func scanIsNotRead() throws {
        let scanned = try Self.page(imagePlacedBy: Self.fullPage)
        let drawing = scanned.drawing()
        #expect(scanned.kind == .raster)
        #expect(drawing.entities.isEmpty)
        #expect(drawing.skipped["IMAGE"] == 1)
    }

    @Test("a scan's text layer, and vector content under 200 segments, are read")
    func scanKeepsWhatIsNotItsImage() throws {
        let layer = try Self.page(
            imagePlacedBy: Self.fullPage, then: "BT /F1 10 Tf 3 Tr 100 100 Td (hello) Tj ET")
        #expect(layer.kind == .raster)
        #expect(layer.drawing().counts.text == 1)
        #expect(layer.texts.map(\.text) == ["hello"])
        #expect(layer.drawing().skipped["IMAGE"] == 1)

        let lines = (0..<199).map { "0 \($0) m 10 \($0) l" }.joined(separator: " ")
        let traced = try Self.page(imagePlacedBy: Self.fullPage, then: "\(lines) S")
        #expect(traced.kind == .raster)
        #expect(traced.drawing().counts.line == 199)
    }

    @Test("200 segments over a full-page image: mixed when they are stroked, raster when filled")
    func mixedPage() throws {
        let lines = (0..<200).map { "0 \($0) m 10 \($0) l" }.joined(separator: " ")
        let stroked = try Self.page(imagePlacedBy: Self.fullPage, then: "\(lines) S")
        #expect(stroked.kind == .mixed)
        #expect(stroked.drawing().counts.line == 200)
        #expect(stroked.drawing().skipped["IMAGE"] == 1)

        // 50 filled rectangles of 4 segments each: 200 segments, but a fill is not drawn.
        let boxes = (0..<50).map { "\($0 * 10) 0 5 5 re f" }.joined(separator: " ")
        let filled = try Self.page(imagePlacedBy: Self.fullPage, then: boxes)
        #expect(filled.kind == .raster)
        #expect(filled.drawing().entities.isEmpty)
        #expect(filled.drawing().skipped["FILL"] == 50)
    }

    @Test("a lone image is never drawn; from a quarter of the page it makes the page raster")
    func loneBitmapKinds() throws {
        // The sheet is 612 by 792, so an image 612 wide and `height` high covers height / 792.
        let cases: [(height: Int, share: Double, kind: PDF.Kind)] = [
            (150, 150.0 / 792, .empty), (197, 197.0 / 792, .empty),
            (198, 0.25, .raster), (395, 395.0 / 792, .raster),
            (396, 0.5, .raster), (792, 1, .raster),
        ]
        for item in cases {
            let page = try Self.page(imagePlacedBy: "612 0 0 \(item.height) 0 0")
            #expect(abs(page.imageCoverage - item.share) < 1e-12, "height \(item.height)")
            #expect(page.kind == item.kind, "height \(item.height)")
            #expect(page.drawing().entities.isEmpty, "height \(item.height)")
            #expect(page.drawing().skipped["IMAGE"] == 1, "height \(item.height)")
        }
    }

    @Test("kind counts a page border and every placement of an image, though neither is drawn")
    func kindCountsWhatIsNotDrawn() throws {
        // 196 lines and a border of 4 segments: 200 painted, 196 drawn.
        let lines = (0..<196).map { "10 \($0 + 10) m 20 \($0 + 10) l" }.joined(separator: " ")
        let framed = try Self.page(
            imagePlacedBy: Self.fullPage, then: "\(lines) S 0 0 612 792 re S")
        #expect(framed.kind == .mixed)
        #expect(framed.drawing().counts.line == 196)
        #expect(framed.drawing().skipped["PAGE BORDER"] == 1)

        // The same image placed twice over the same strip: 0.2 of the page, counted as 0.4.
        let strip = "612 0 0 158 0 0"
        let twice = try Self.page(imagePlacedBy: strip, then: "q \(strip) cm /Im0 Do Q")
        #expect(abs(twice.imageCoverage - 316.0 / 792) < 1e-12)
        #expect(twice.kind == .raster)
        #expect(twice.drawing().skipped["IMAGE"] == 2)

        // Under a quarter of the page, a page with only text is vector, and one with nothing on
        // it, not even an image, is empty.
        let captioned = try Self.page(
            imagePlacedBy: "612 0 0 150 0 0", then: "BT /F1 10 Tf 100 100 Td (A) Tj ET")
        #expect(captioned.kind == .vector)
        #expect(try Self.page(MiniPDF(content: "")).kind == .empty)
    }

    @Test("a page turned by /Rotate is drawn upright")
    func rotatedPage() throws {
        var pdf = MiniPDF(content: "0 0 m 72 0 l S")
        pdf.rotate = 90
        let page = try Self.page(pdf)
        let drawing = page.drawing()
        guard case .line(let a, let b, _, _) = drawing.entities.first else {
            Issue.record("not a line")
            return
        }
        // Turned a quarter clockwise, the page's bottom edge is its left edge, running down.
        #expect(abs(a.x) < 1e-9 && abs(a.y - 612 * 25.4 / 72) < 1e-9)
        #expect(abs(b.x) < 1e-9 && abs(b.y - (612 - 72) * 25.4 / 72) < 1e-9)
    }

    @Test("colours are read for gray, RGB and CMYK, and carried into the drawing")
    func colours() throws {
        let page = try Self.page(
            MiniPDF(
                content: """
                    0.2 0.4 0.6 RG 0 0 m 10 0 l S
                    0.5 G 0 5 m 10 5 l S
                    0 1 1 0 K 0 10 m 10 10 l S
                    0.25 g 0 0 5 5 re f
                    """))
        func same(_ a: PDF.Colour, _ r: Double, _ g: Double, _ b: Double) -> Bool {
            abs(a.red - r) < 1e-9 && abs(a.green - g) < 1e-9 && abs(a.blue - b) < 1e-9
        }
        #expect(same(page.paths[0].strokeColour, 0.2, 0.4, 0.6))
        #expect(same(page.paths[1].strokeColour, 0.5, 0.5, 0.5))
        #expect(same(page.paths[2].strokeColour, 1, 0, 0))
        #expect(same(page.paths[3].fillColour, 0.25, 0.25, 0.25))
        guard case .line(_, _, _, let red) = page.drawing().entities[2] else {
            Issue.record("not a line")
            return
        }
        #expect(red == 1)
    }

    @Test("each piece of one painted path has its own identity")
    func pieceIdentities() throws {
        let page = try Self.page(MiniPDF(content: "0 0 m 10 0 l 0 5 m 10 5 l S"))
        let ids = page.drawing().identities.map(\.locator)
        #expect(ids.count == 2)
        #expect(Set(ids).count == 2)
        #expect(ids.allSatisfy { $0.hasPrefix("p1:op") })
    }

    @Test("an unbalanced Form XObject does not leak its state or layer onto the page")
    func unbalancedForm() throws {
        var pdf = MiniPDF(content: "/Fm0 Do 0 0 m 10 0 l S")
        pdf.objects = [
            MiniPDF.stream(
                "/Type /XObject /Subtype /Form /BBox [0 0 100 100]",
                "Q Q 5 0 0 5 0 0 cm /OC /oc1 BDC 0 0 m 1 0 l S"),
            "<< /Type /OCG /Name (Inside) >>",
        ]
        pdf.resources = "<< /XObject << /Fm0 {1} >> /Properties << /oc1 {2} >> >>"
        let page = try Self.page(pdf)
        #expect(page.paths.count == 2)
        #expect(page.paths[0].layer == "Inside")
        let after = page.paths[1]
        #expect(after.layer == nil)
        #expect(after.subpaths[0].segments == [.line(to: CGPoint(x: 10, y: 0))])
    }

    @Test("an inline image counts towards the page's image coverage")
    func inlineImage() throws {
        let page = try Self.page(
            MiniPDF(content: "q 612 0 0 792 0 0 cm BI /W 1 /H 1 /CS /G /BPC 8 ID \u{7F} EI Q"))
        #expect(page.inlineImages == 1)
        #expect(page.kind == .raster)
    }

    @Test("a form's extra Q and EMC do not pop the page's saved state or layer")
    func formCannotPopPage() throws {
        var pdf = MiniPDF(
            content: "/OC /oc1 BDC q 2 0 0 2 0 0 cm /Fm0 Do Q 0 0 m 10 0 l S EMC")
        pdf.objects = [
            MiniPDF.stream("/Type /XObject /Subtype /Form /BBox [0 0 100 100]", "Q EMC EMC"),
            "<< /Type /OCG /Name (Page) >>",
        ]
        pdf.resources = "<< /XObject << /Fm0 {1} >> /Properties << /oc1 {2} >> >>"
        let path = try #require(try Self.page(pdf).paths.first)
        #expect(path.subpaths[0].segments == [.line(to: CGPoint(x: 10, y: 0))])
        #expect(path.layer == "Page")
    }

    @Test("colours follow the space set by cs and CS: device, ICC-based and separation")
    func colourSpaces() throws {
        var pdf = MiniPDF(
            content: """
                /DeviceRGB CS 1 0 0 SC 0 0 m 10 0 l S
                /Ink cs 1 sc 0 0 5 5 re f
                /Icc CS 0 0 1 SC 0 5 m 10 5 l S
                """)
        pdf.objects = [
            "[/Separation /Black /DeviceGray {2}]",
            "<< /FunctionType 2 /Domain [0 1] /C0 [1] /C1 [0] /N 1 >>",
            "[/ICCBased {4}]",
            MiniPDF.stream("/N 3", "x"),
        ]
        pdf.resources = "<< /ColorSpace << /Ink {1} /Icc {3} >> >>"
        let page = try Self.page(pdf)
        func same(_ a: PDF.Colour, _ r: Double, _ g: Double, _ b: Double) -> Bool {
            abs(a.red - r) < 1e-9 && abs(a.green - g) < 1e-9 && abs(a.blue - b) < 1e-9
        }
        #expect(same(page.paths[0].strokeColour, 1, 0, 0))
        // A full tint of ink is black, not white.
        #expect(same(page.paths[1].fillColour, 0, 0, 0))
        #expect(same(page.paths[2].strokeColour, 0, 0, 1))
    }

    @Test("a frame on the page's own edge is left out of the drawing; an inset border is kept")
    func pageBorder() throws {
        let page = try Self.page(MiniPDF(content: "0 0 612 792 re S 20 20 572 752 re S"))
        let drawing = page.drawing()
        #expect(drawing.skipped["PAGE BORDER"] == 1)
        #expect(drawing.counts.polyline == 1)
    }
}
