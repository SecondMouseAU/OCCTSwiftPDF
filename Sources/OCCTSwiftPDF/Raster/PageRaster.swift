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
        /// The transform from a pixel position to millimetres on the upright sheet, as
        /// ``PDF/Page/drawing()`` has them.
        public var toPaper: CGAffineTransform

        /// The transform from a pixel position to page coordinates.
        public var toPage: CGAffineTransform {
            CGAffineTransform(
                a: area.width / Double(image.width), b: 0, c: 0,
                d: -area.height / Double(image.height), tx: area.minX, ty: area.maxY)
        }

        /// The most pixels in a raster.
        public static let maximumPixels = ShapeTextRenderer.maximumTilePixels

        /// The shortest side of an area that is rendered, in page units: under it the area is
        /// taken as empty.
        public static let minimumSide = 1e-6

        /// `area` of `page` drawn into `width` by `height` pixels, or `nil` where no bitmap of
        /// that size can be made.
        static func render(_ page: CGPDFPage, area: CGRect, width: Int, height: Int) -> CGImage? {
            guard let context = ShapeTextRenderer.whiteContext(width: width, height: height) else {
                return nil
            }
            // The page's own user space, which is the space the interpreter reads: no crop box
            // offset and no /Rotate.
            context.scaleBy(x: Double(width) / area.width, y: Double(height) / area.height)
            context.translateBy(x: -area.minX, y: -area.minY)
            // Drawing loads the page's fonts, which can stop from several threads at once.
            FontServiceGate.exclusively { context.drawPDFPage(page) }
            return context.makeImage()
        }

        /// The number of pixels a side of `length` page units takes at `pixelsPerUnit`: rounded
        /// up, but a side that is a whole number of them but for rounding error gains none.
        ///
        /// `nil` where that is under one pixel or no size a bitmap can have.
        static func pixels(_ length: Double, at pixelsPerUnit: Double) -> Int? {
            let exact = length * pixelsPerUnit
            guard exact.isFinite, exact > 0, exact <= Double(maximumPixels) else { return nil }
            let nearest = exact.rounded()
            return Int(nearest >= 1 && abs(exact - nearest) < 1e-6 ? nearest : exact.rounded(.up))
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
        let density = max(Double(pixelWidth) / width, Double(pixelHeight) / height)
        return density.isFinite ? density : nil
    }

    /// The image's size in pixels as it lies on the page, where its sides lie along the page's
    /// axes (placed upright, mirrored or turned by a quarter): `nil` for any other placement.
    var uprightPixels: (width: Int, height: Int)? {
        guard pixelWidth > 0, pixelHeight > 0, corners.count == 4 else { return nil }
        let across = CGPoint(x: corners[1].x - corners[0].x, y: corners[1].y - corners[0].y)
        let up = CGPoint(x: corners[3].x - corners[0].x, y: corners[3].y - corners[0].y)
        let slack = 1e-9 * max(abs(across.x), abs(across.y), abs(up.x), abs(up.y))
        if abs(across.y) <= slack, abs(up.x) <= slack, across.x != 0, up.y != 0 {
            return (pixelWidth, pixelHeight)
        }
        if abs(across.x) <= slack, abs(up.y) <= slack, across.y != 0, up.x != 0 {
            return (pixelHeight, pixelWidth)
        }
        return nil
    }
}

extension PDF.Document {
    /// A part of a page as pixels.
    ///
    /// The page is rendered by CoreGraphics, so the pixels are what its content stream paints:
    /// its images and whatever is painted over or under them. The document is opened again as
    /// ``recoveringShapeText(options:)`` opens it: a file must still be at ``url``.
    ///
    /// - Parameters:
    ///   - number: The page's number, from 1.
    ///   - area: The part wanted, in page coordinates; the crop box where `nil`.
    ///   - pixelsPerUnit: Pixels for each page unit (1/72 inch): 300 dpi is 300 / 72.
    /// - Returns: `nil` where the document has no such page among ``pages``, a side of the area
    ///   is under ``PDF/PageRaster/minimumSide`` or the picture would be more than
    ///   ``PDF/PageRaster/maximumPixels``.
    /// - Throws: ``PDF/Error/cannotOpen`` where the file cannot be opened again.
    public func raster(ofPage number: Int, area: CGRect? = nil, pixelsPerUnit: Double) throws
        -> PDF.PageRaster?
    {
        guard let page = pages.first(where: { $0.number == number }) else { return nil }
        let wanted = (area ?? page.cropBox).standardized
        let least = PDF.PageRaster.minimumSide
        guard !wanted.isNull, !wanted.isInfinite, wanted.width >= least, wanted.height >= least,
            let width = PDF.PageRaster.pixels(wanted.width, at: pixelsPerUnit),
            let height = PDF.PageRaster.pixels(wanted.height, at: pixelsPerUnit)
        else { return nil }
        // The side that was rounded up to a whole pixel is that much longer.
        let covered = CGRect(
            x: wanted.minX, y: wanted.minY, width: Double(width) / pixelsPerUnit,
            height: Double(height) / pixelsPerUnit)
        return try raster(of: page, area: covered, width: width, height: height)
    }

    /// The part of a page an image covers, as pixels at the image's own density.
    ///
    /// For an image whose sides lie along the page's (upright, mirrored or turned by a quarter)
    /// the picture has that image's own count of pixels each way. For one placed at any other
    /// angle it covers ``PDF/Image/bounds`` in square pixels at ``PDF/Image/pixelsPerUnit``. See
    /// ``raster(ofPage:area:pixelsPerUnit:)`` for what is rendered and what is thrown.
    ///
    /// - Returns: `nil` as that method does, and for an image with no
    ///   ``PDF/Image/pixelsPerUnit``.
    public func raster(of image: PDF.Image, onPage number: Int) throws -> PDF.PageRaster? {
        guard let density = image.pixelsPerUnit else { return nil }
        guard let own = image.uprightPixels else {
            return try raster(ofPage: number, area: image.bounds, pixelsPerUnit: density)
        }
        guard let page = pages.first(where: { $0.number == number }) else { return nil }
        return try raster(of: page, area: image.bounds, width: own.width, height: own.height)
    }

    private func raster(of page: PDF.Page, area: CGRect, width: Int, height: Int) throws
        -> PDF.PageRaster?
    {
        let least = PDF.PageRaster.minimumSide
        guard area.width >= least, area.height >= least, area.width.isFinite,
            area.height.isFinite, width > 0, height > 0,
            width <= PDF.PageRaster.maximumPixels / height,
            let source = try openForRendering().page(at: page.number),
            let image = PDF.PageRaster.render(source, area: area, width: width, height: height)
        else { return nil }
        var raster = PDF.PageRaster(image: image, area: area, toPaper: .identity)
        raster.toPaper = raster.toPage.concatenating(page.toPaper)
        return raster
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
