// PDF+Read.swift
// OCCTSwiftPDF
//
// Reading a PDF document: each page through the interpreter, then each text run paired with the
// characters PDFKit finds in its box (TextPairing+PDFKit.swift, on every platform but tvOS), then
// runs joined into lines.

import CoreGraphics
import Foundation

#if canImport(PDFKit) && !os(tvOS)
    import PDFKit
#endif

extension PDF {
    public enum Error: Swift.Error, Equatable {
        /// The file is not a PDF CoreGraphics can open, or it is encrypted with a password.
        case cannotOpen
    }

    /// Read every page of the PDF at `url`, or the first `maximumPages`.
    ///
    /// A file encrypted with an empty user password (only its permissions restricted) is opened.
    /// Except on tvOS, where PDFKit is not used, each text run is also checked against PDFKit; on
    /// tvOS a run keeps the text this reader's own font decoding gave it.
    public static func read(contentsOf url: URL, maximumPages: Int? = nil) throws -> Document {
        try read(contentsOf: url, maximumPages: maximumPages, crossCheck: true)
    }

    /// As ``read(contentsOf:maximumPages:)``, with `crossCheck: false` leaving PDFKit out of the
    /// text, as on tvOS, so that path is also exercised on the other platforms.
    static func read(contentsOf url: URL, maximumPages: Int?, crossCheck: Bool) throws -> Document {
        guard let document = CGPDFDocument(url as CFURL) else { throw Error.cannotOpen }
        if document.isEncrypted && !document.isUnlocked && !document.unlockWithPassword("") {
            throw Error.cannotOpen
        }
        #if canImport(PDFKit) && !os(tvOS)
            let kit = crossCheck ? PDFDocument(url: url) : nil
            if let kit, kit.isLocked { _ = kit.unlock(withPassword: "") }
        #endif
        // The groups are named from the catalog before any page is read.
        let content = document.catalog.flatMap { PDFObjects.dictionary($0, "OCProperties") }
        let listed = content.map { PDFObjects.dictionaries($0, "OCGs") } ?? []
        let configuration = content.flatMap { PDFObjects.dictionary($0, "D") }
        let off = configuration.map { PDFObjects.dictionaries($0, "OFF") } ?? []
        let names = LayerNames(listed: listed)
        let layers = listed.compactMap { names.layer(of: $0) }
        let layersOff = off.compactMap { names.layer(of: $0) }
        let count = min(document.numberOfPages, maximumPages ?? .max)
        var pages: [Page] = []
        for number in 1...max(count, 1) where number <= count {
            guard let page = document.page(at: number) else { continue }
            var read = Self.read(page, number: number, layerNames: names)
            #if canImport(PDFKit) && !os(tvOS)
                if let kitPage = kit?.page(at: number - 1) {
                    TextPairing.pair(&read.texts, with: kitPage)
                }
            #endif
            read.texts = TextAssembly.lines(read.texts)
            pages.append(read)
        }
        return Document(
            url: url, pageCount: document.numberOfPages, pages: pages,
            layers: layers, layersOff: layersOff,
            producer: info(document, "Producer"), creator: info(document, "Creator"))
    }

    static func read(_ page: CGPDFPage, number: Int, layerNames: LayerNames) -> Page {
        let interpreter = PageInterpreter(pageNumber: number, layerNames: layerNames)
        interpreter.run(page)
        return Page(
            number: number, mediaBox: page.getBoxRect(.mediaBox),
            cropBox: page.getBoxRect(.cropBox),
            rotation: ((Int(page.rotationAngle) % 360) + 360) % 360, paths: interpreter.paths,
            texts: interpreter.texts, images: interpreter.images, clipPaths: interpreter.clipPaths,
            formInvocations: interpreter.formInvocations, inlineImages: interpreter.inlineImages,
            shadings: interpreter.shadings, layers: interpreter.layersSeen)
    }

    static func info(_ document: CGPDFDocument, _ key: String) -> String? {
        guard let info = document.info else { return nil }
        return PDFObjects.text(info, key)
    }
}
