// PageRaster.swift
// OCCTSwiftPDF
//
// A part of a page as pixels, with where each pixel is on the page and on the sheet: what a caller
// that traces or recognises a scanned drawing itself needs to put its results in the coordinates
// `drawing()` uses. Nothing here reads the pixels.

import CoreGraphics
import Foundation

extension PDF {
    /// A part of a page as pixels, and where each pixel is.
    ///
    /// A pixel position is counted from the top left corner of the image, x to the right and y
    /// down, so the centre of the first pixel is (0.5, 0.5).
    public struct PageRaster: Sendable {
        /// The pixels: 8-bit grey, white where the page paints nothing.
        public var image: CGImage
        /// The part of the page they cover, in page coordinates.
        public var area: CGRect
        /// Pixels for each page unit.
        public var pixelsPerUnit: Double
        /// The transform from a pixel position to millimetres on the upright sheet, as
        /// ``PDF/Page/drawing()`` has them.
        public var toPaper: CGAffineTransform

        /// The transform from a pixel position to page coordinates.
        public var toPage: CGAffineTransform {
            CGAffineTransform(
                a: 1 / pixelsPerUnit, b: 0, c: 0, d: -1 / pixelsPerUnit, tx: area.minX,
                ty: area.maxY)
        }
    }
}

extension PDF.Image {
    /// The rectangle round the image's corners, in page coordinates.
    public var bounds: CGRect {
        corners.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    /// The image's own pixels for each page unit, along whichever of its sides has more.
    ///
    /// `nil` for an image whose size in pixels was not read (an inline image) or that is placed
    /// with no size.
    public var pixelsPerUnit: Double? {
        guard pixelWidth > 0, pixelHeight > 0, corners.count == 4 else { return nil }
        func length(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(b.x - a.x, b.y - a.y) }
        let width = length(corners[0], corners[1])
        let height = length(corners[0], corners[3])
        guard width > 0, height > 0 else { return nil }
        return max(Double(pixelWidth) / width, Double(pixelHeight) / height)
    }
}

extension PDF.Document {
    /// A part of a page as pixels.
    ///
    /// The page is rendered by CoreGraphics, so the pixels are what the page shows there: its
    /// images and whatever is painted over or under them. The document is opened again as
    /// ``recoveringShapeText(options:)`` opens it: a file must still be at ``url``.
    ///
    /// - Parameters:
    ///   - number: The page's number, from 1.
    ///   - area: The part wanted, in page coordinates; the crop box where `nil`.
    ///   - pixelsPerUnit: Pixels for each page unit (1/72 inch): 300 dpi is 300 / 72.
    /// - Returns: `nil` where the document has no such page among ``pages``, the area is empty
    ///   or the picture would be more than 48 million pixels.
    /// - Throws: ``PDF/Error/cannotOpen`` where the file cannot be opened again.
    public func raster(ofPage number: Int, area: CGRect? = nil, pixelsPerUnit: Double) throws
        -> PDF.PageRaster?
    {
        guard let page = pages.first(where: { $0.number == number }), pixelsPerUnit > 0,
            pixelsPerUnit.isFinite
        else { return nil }
        var wanted = (area ?? page.cropBox).standardized
        guard !wanted.isNull, !wanted.isInfinite, wanted.width > 0, wanted.height > 0 else {
            return nil
        }
        // The renderer rounds a side up to whole pixels. A side that is a whole number of them
        // but for rounding error (an image at its own density) must not gain a row or a column.
        func whole(_ length: Double) -> Double {
            let pixels = length * pixelsPerUnit
            let nearest = pixels.rounded()
            guard nearest >= 1, abs(pixels - nearest) < 1e-6 else { return length }
            return (nearest - 1e-7) / pixelsPerUnit
        }
        wanted.size = CGSize(width: whole(wanted.width), height: whole(wanted.height))
        guard
            let source = try openForRendering().page(at: number),
            let tile = ShapeTextRenderer.render(source, area: wanted, scale: pixelsPerUnit)
        else { return nil }
        var raster = PDF.PageRaster(
            image: tile.image, area: tile.rect, pixelsPerUnit: pixelsPerUnit, toPaper: .identity)
        raster.toPaper = raster.toPage.concatenating(page.toPaper)
        return raster
    }

    /// The part of a page an image covers, as pixels at the image's own density.
    ///
    /// For an image placed upright this has a pixel for each of the image's own. See
    /// ``raster(ofPage:area:pixelsPerUnit:)`` for what is rendered and what is thrown.
    ///
    /// - Returns: `nil` as that method does, and for an image with no ``PDF/Image/pixelsPerUnit``.
    public func raster(of image: PDF.Image, onPage number: Int) throws -> PDF.PageRaster? {
        guard let density = image.pixelsPerUnit else { return nil }
        return try raster(ofPage: number, area: image.bounds, pixelsPerUnit: density)
    }

    /// The document opened by CoreGraphics to be rendered: from its bytes where it was read
    /// from bytes, else from its file.
    func openForRendering() throws -> CGPDFDocument {
        let input = data.map(PDF.Input.data) ?? .file(url)
        guard let file = input.openCoreGraphics() else { throw PDF.Error.cannotOpen }
        if file.isEncrypted && !file.isUnlocked && !file.unlockWithPassword("") {
            throw PDF.Error.cannotOpen
        }
        return file
    }
}
