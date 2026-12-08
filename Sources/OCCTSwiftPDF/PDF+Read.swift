// PDF+Read.swift
// OCCTSwiftPDF
//
// Reading a PDF document, from a file or from bytes (PDF+Input.swift): each page asked for goes
// through the interpreter, then each text run is paired with the characters PDFKit finds in its box
// (TextPairing+PDFKit.swift, on every platform but tvOS), then runs are joined into lines.

import CoreGraphics
import Foundation

#if canImport(PDFKit) && !os(tvOS)
    import PDFKit
#endif

extension PDF {
    public enum Error: Swift.Error, Equatable {
        /// The file or data is not a PDF CoreGraphics can open, or it is encrypted with a password.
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

    /// Read the pages numbered in `pages` (from 1) of the PDF at `url`, and interpret no others.
    ///
    /// Each is the ``PDF/Page`` that a read of the whole document gives for its number, and
    /// ``PDF/Document/pages`` holds them in page order. A number the document has no page for is
    /// passed over, so compare with ``PDF/Document/pageCount``. The page count, layers, layers off,
    /// producer and creator are the document's whatever is asked for, and an empty set reads them
    /// alone. Otherwise as ``read(contentsOf:maximumPages:)``.
    ///
    /// ```swift
    /// let document = try PDF.read(contentsOf: url, pages: [3])
    /// let drawing = document.pages.first?.drawing()  // nil if there is no page 3
    /// ```
    public static func read(contentsOf url: URL, pages: Set<Int>) throws -> Document {
        try read(.file(url), .only(pages), crossCheck: true)
    }

    /// Read every page of the PDF in `data`, or the first `maximumPages`.
    ///
    /// The bytes in `data` are what is interpreted and what PDFKit is asked about, and no file is
    /// opened for them, so a hash of `data` is a hash of what was read. (A memory-mapped `Data` can
    /// show later writes made to its file in place: where the two must agree, read the file without
    /// mapping it.) The document is the one ``read(contentsOf:maximumPages:)`` gives for a file of
    /// these bytes, except that its ``PDF/Document/url`` is ``PDF/Document/inMemoryURL``.
    ///
    /// ```swift
    /// let data = try Data(contentsOf: url)
    /// let document = try PDF.read(data: data)  // hash `data` to record what was read
    /// ```
    public static func read(data: Data, maximumPages: Int? = nil) throws -> Document {
        try read(.data(data), .first(maximumPages), crossCheck: true)
    }

    /// Read the pages numbered in `pages` (from 1) of the PDF in `data`, and interpret no others.
    ///
    /// The bytes are used as ``read(data:maximumPages:)`` uses them, and the pages chosen as
    /// ``read(contentsOf:pages:)`` chooses them.
    ///
    /// ```swift
    /// let document = try PDF.read(data: data, pages: [3])
    /// ```
    public static func read(data: Data, pages: Set<Int>) throws -> Document {
        try read(.data(data), .only(pages), crossCheck: true)
    }

    /// As ``read(contentsOf:maximumPages:)``, with `crossCheck: false` leaving PDFKit out of the
    /// text, as on tvOS, so that path is also exercised on the other platforms.
    static func read(contentsOf url: URL, maximumPages: Int?, crossCheck: Bool) throws -> Document {
        try read(.file(url), .first(maximumPages), crossCheck: crossCheck)
    }

    /// The read every other one goes through: `input` opened, and the pages `selection` names put
    /// through every stage.
    ///
    /// `interpret` is how a page reaches the interpreter from here, and a test gives its own to see
    /// which pages did.
    static func read(
        _ input: Input, _ selection: PageSelection, crossCheck: Bool,
        interpret: (CGPDFPage, Int) -> Page = { PDF.read($0, number: $1) }
    ) throws -> Document {
        guard let document = input.openCoreGraphics() else { throw Error.cannotOpen }
        if document.isEncrypted && !document.isUnlocked && !document.unlockWithPassword("") {
            throw Error.cannotOpen
        }
        #if canImport(PDFKit) && !os(tvOS)
            let kit = crossCheck ? input.openPDFKit() : nil
            if let kit, kit.isLocked { _ = kit.unlock(withPassword: "") }
        #endif
        var pages: [Page] = []
        for number in selection.numbers(of: document.numberOfPages) {
            guard let page = document.page(at: number) else { continue }
            var read = interpret(page, number)
            #if canImport(PDFKit) && !os(tvOS)
                if let kitPage = kit?.page(at: number - 1) {
                    TextPairing.pair(&read.texts, with: kitPage)
                }
            #endif
            read.texts = TextAssembly.lines(read.texts)
            pages.append(read)
        }
        return Document(
            url: input.url, pageCount: document.numberOfPages, pages: pages,
            layers: declaredLayers(document), layersOff: layersOff(document),
            producer: info(document, "Producer"), creator: info(document, "Creator"))
    }

    static func read(_ page: CGPDFPage, number: Int) -> Page {
        let interpreter = PageInterpreter(pageNumber: number)
        interpreter.run(page)
        return Page(
            number: number, mediaBox: page.getBoxRect(.mediaBox),
            cropBox: page.getBoxRect(.cropBox),
            rotation: ((Int(page.rotationAngle) % 360) + 360) % 360, paths: interpreter.paths,
            texts: interpreter.texts, images: interpreter.images, clipPaths: interpreter.clipPaths,
            formInvocations: interpreter.formInvocations, inlineImages: interpreter.inlineImages,
            shadings: interpreter.shadings, layers: interpreter.layersSeen)
    }

    /// The names of the optional content groups in the catalog's `OCProperties`.
    static func declaredLayers(_ document: CGPDFDocument) -> [String] {
        guard let catalog = document.catalog,
            let properties = PDFObjects.dictionary(catalog, "OCProperties"),
            let groups = PDFObjects.array(properties, "OCGs")
        else { return [] }
        return (0..<CGPDFArrayGetCount(groups)).compactMap { index in
            var group: CGPDFDictionaryRef?
            guard CGPDFArrayGetDictionary(groups, index, &group), let group else { return nil }
            return PDFObjects.text(group, "Name")
        }
    }

    /// The names of the layers the default configuration (`/D`) lists in `/OFF`.
    static func layersOff(_ document: CGPDFDocument) -> [String] {
        guard let catalog = document.catalog,
            let properties = PDFObjects.dictionary(catalog, "OCProperties"),
            let configuration = PDFObjects.dictionary(properties, "D"),
            let off = PDFObjects.array(configuration, "OFF")
        else { return [] }
        return (0..<CGPDFArrayGetCount(off)).compactMap { index in
            var group: CGPDFDictionaryRef?
            guard CGPDFArrayGetDictionary(off, index, &group), let group else { return nil }
            return PDFObjects.text(group, "Name")
        }
    }

    static func info(_ document: CGPDFDocument, _ key: String) -> String? {
        guard let info = document.info else { return nil }
        return PDFObjects.text(info, key)
    }
}
