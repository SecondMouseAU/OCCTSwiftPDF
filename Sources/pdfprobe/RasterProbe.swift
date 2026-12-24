// RasterProbe.swift
// pdfprobe
//
// `pdfprobe raster`: a page's pixels written as a PNG, with the transform from a pixel position to
// millimetres on the sheet, for a tracer or a text recogniser outside the library. macOS only, as
// the rest of the tool is.

#if os(macOS)
    import CoreGraphics
    import Foundation
    import ImageIO
    import OCCTSwiftPDF
    import UniformTypeIdentifiers

    enum RasterProbe {
        static let usage =
            "usage: pdfprobe raster [--page N] [--dpi D] <pdf> <png>   "
            + "(without --dpi: the page's largest image, at its own density)"

        // `raster [--page N] [--dpi D] <pdf> <png>`
        static func run(_ arguments: [String]) {
            var number = 1
            var dpi: Double?
            var paths: [String] = []
            var index = 0
            while index < arguments.count {
                let value = index + 1 < arguments.count ? arguments[index + 1] : nil
                switch arguments[index] {
                case "--page":
                    guard let page = value.flatMap(Int.init), page > 0 else { fail(usage) }
                    number = page
                    index += 1
                case "--dpi":
                    guard let density = value.flatMap(Double.init), density > 0 else { fail(usage) }
                    dpi = density
                    index += 1
                default: paths.append(arguments[index])
                }
                index += 1
            }
            guard paths.count == 2 else { fail(usage) }
            let url = URL(fileURLWithPath: paths[0])
            guard let document = try? PDF.read(contentsOf: url, pages: [number]),
                let page = document.pages.first
            else { fail("\(url.lastPathComponent)\tcannot open page \(number)") }
            let raster: PDF.PageRaster?
            if let dpi {
                raster = try? document.raster(ofPage: number, pixelsPerUnit: dpi / 72)
            } else if let image = page.images.max(by: { $0.area < $1.area }) {
                raster = try? document.raster(of: image, onPage: number)
            } else {
                fail("\(url.lastPathComponent)\tpage \(number) has no image: give --dpi")
            }
            guard let raster else {
                fail("\(url.lastPathComponent)\tpage \(number) cannot be rendered at that size")
            }
            let out = URL(fileURLWithPath: paths[1])
            guard
                let destination = CGImageDestinationCreateWithURL(
                    out as CFURL, UTType.png.identifier as CFString, 1, nil)
            else { fail("cannot write \(out.path)") }
            CGImageDestinationAddImage(destination, raster.image, nil)
            guard CGImageDestinationFinalize(destination) else { fail("cannot write \(out.path)") }
            let t = raster.toPaper
            print(
                "\(url.lastPathComponent)\tpage \(number)\t\(page.kind.rawValue)\t"
                    + "\(raster.image.width) x \(raster.image.height) px\t"
                    + String(format: "%.4f px/mm", raster.pixelsPerUnit * 72 / 25.4))
            print(
                String(
                    format: "to paper (mm): x = %.6f px + %.6f py + %.4f; "
                        + "y = %.6f px + %.6f py + %.4f", t.a, t.c, t.tx, t.b, t.d, t.ty))
        }

        static func fail(_ message: String) -> Never {
            print(message)
            exit(2)
        }
    }
#endif
