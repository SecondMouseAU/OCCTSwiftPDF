// PDF+Input.swift
// OCCTSwiftPDF
//
// What a read is asked for: where the PDF comes from (a file, or bytes in memory) and which of its
// pages, and how each of the two frameworks that read it, CoreGraphics and PDFKit, opens it.

import CoreGraphics
import Foundation
import PDFKit

extension PDF {
    /// The PDF to read.
    enum Input {
        case file(URL)
        case data(Data)

        /// The bytes, where this input is bytes and not a file.
        var data: Data? {
            switch self {
            case .file: nil
            case .data(let data): data
            }
        }

        /// What ``PDF/Document/url`` is for a document read from this input.
        var url: URL {
            switch self {
            case .file(let url): url
            case .data: Document.inMemoryURL
            }
        }

        func openCoreGraphics() -> CGPDFDocument? {
            switch self {
            case .file(let url): CGPDFDocument(url as CFURL)
            case .data(let data):
                CGDataProvider(data: data as CFData).flatMap { CGPDFDocument($0) }
            }
        }

        func openPDFKit() -> PDFDocument? {
            switch self {
            case .file(let url): PDFDocument(url: url)
            case .data(let data): PDFDocument(data: data)
            }
        }
    }

    /// Which pages of a document to read.
    enum PageSelection {
        /// The first so many, or all of them for `nil`.
        case first(Int?)
        /// The pages with these numbers, from 1.
        case only(Set<Int>)

        /// The numbers of the pages to read from a document of `count` pages, in page order.
        ///
        /// The first pages are counted off one at a time and never held as a list: the count is
        /// the file's own word, and a damaged file can state an enormous one.
        func numbers(of count: Int) -> AnySequence<Int> {
            switch self {
            case .first(let maximum):
                AnySequence(stride(from: 1, through: min(count, maximum ?? count), by: 1))
            case .only(let wanted):
                AnySequence(wanted.filter { $0 >= 1 && $0 <= count }.sorted())
            }
        }
    }
}

extension PDF.Document {
    /// The ``url`` of a document read from `Data`, which was read from no file.
    ///
    /// It is not a file URL and nothing can be loaded from it. A caller that knows where its bytes
    /// came from can assign ``url`` afterwards.
    public static let inMemoryURL = URL(string: "occtswiftpdf:in-memory")!
}
