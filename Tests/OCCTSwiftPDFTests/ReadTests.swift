import CoreGraphics
import CoreText
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Reading numbered pages, and reading from `Data`.
@Suite("Read")
struct ReadTests {
    /// Four pages that differ in what they hold, with two declared layers of which one is off.
    ///
    /// Pages 1 to 3 show different words at the same place, so a run paired with the wrong page of
    /// the PDFKit document would show.
    static func fourPages() -> MiniPDF {
        var pdf = MiniPDF(content: "100 200 m 200 200 l S BT /F1 10 Tf 100 100 Td (FIRST) Tj ET")
        let image =
            "/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray "
            + "/BitsPerComponent 8"
        pdf.objects = [
            MiniPDF.helvetica,
            "<< /Type /OCG /Name (Walls) >>",
            "<< /Type /OCG /Name (Draft) >>",
            MiniPDF.stream("/Type /XObject /Subtype /Form /BBox [0 0 10 10]", "0 0 m 10 10 l S"),
            MiniPDF.stream(image, "\u{7F}"),
        ]
        pdf.resources = """
            << /Font << /F1 {1} >> /Properties << /L1 {2} /L2 {3} >> \
            /XObject << /Fm0 {4} /Im0 {5} >> >>
            """
        pdf.catalogExtra = "/OCProperties << /OCGs [{2} {3}] /D << /OFF [{3}] >> >>"
        // Page 3 shows its word a character at a time, so there are runs to join. The spacing is
        // near Helvetica's own, so that PDFKit finds each character where it was placed.
        var third = "q 200 0 0 100 50 300 cm /Im0 Do Q /OC /L1 BDC BT /F1 10 Tf "
        for (index, character) in "THIRD".enumerated() {
            third += "1 0 0 1 \(100 + 7 * index) 100 Tm (\(character)) Tj "
        }
        third += "ET EMC"
        pdf.morePages = [
            MiniPDF.MorePage(
                content: "/OC /L2 BDC 0 0 m 10 20 30 40 50 0 c S EMC /Fm0 Do "
                    + "BT /F1 10 Tf 100 100 Td (SECOND) Tj ET",
                mediaBox: "[0 0 842 595]", rotate: 90),
            MiniPDF.MorePage(content: third),
            MiniPDF.MorePage(content: ""),
        ]
        return pdf
    }

    /// Three pages CoreGraphics writes, with embedded fonts and a creator, encrypted when a
    /// password is given.
    static func appleWritten(
        userPassword: String? = nil, ownerPassword: String? = nil
    ) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("OCCTSwiftPDFTests-\(UUID().uuidString).pdf")
        var info: [CFString: Any] = [kCGPDFContextCreator: "ReadTests"]
        info[kCGPDFContextUserPassword] = userPassword
        info[kCGPDFContextOwnerPassword] = ownerPassword
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, info as CFDictionary))
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        for text in ["M26 x 5.0mm", "R12", "10,439"] {
            context.beginPDFPage(nil)
            let line = CTLineCreateWithAttributedString(
                NSAttributedString(
                    string: text, attributes: [.init(kCTFontAttributeName as String): font]))
            context.textPosition = CGPoint(x: 72, y: 100)
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    /// Everything a value holds, as text, so that two are compared field by field, whatever fields
    /// they have.
    static func everything<Value>(_ value: Value) -> String {
        var out = ""
        dump(value, to: &out)
        return out
    }

    /// A document without its pages and where it was read from: what it says about the file as a
    /// whole.
    static func facts(_ document: PDF.Document) -> String {
        var copy = document
        copy.pages = []
        return apartFromSource(copy)
    }

    /// A document without where it was read from: its URL, and the bytes kept for a read of
    /// `Data`.
    static func apartFromSource(_ document: PDF.Document) -> String {
        var copy = document
        copy.url = PDF.Document.inMemoryURL
        copy.data = nil
        return everything(copy)
    }

    // MARK: numbered pages

    @Test("a page read alone is the page that a read of the whole document gives")
    func pageAlone() throws {
        let url = try Self.fourPages().file()
        let data = try Data(contentsOf: url)
        let whole = try PDF.read(contentsOf: url)
        #expect(whole.pages.map(\.number) == [1, 2, 3, 4])
        #expect(whole.layers == ["Walls", "Draft"])
        #expect(whole.layersOff == ["Draft"])
        // The comparison below can see a difference.
        #expect(Self.everything(whole.pages[0]) != Self.everything(whole.pages[1]))
        // Each page has something of its own for a read of it alone to get wrong: PDFKit's text
        // for that page and no other, and on page 3 a line joined from five runs.
        let paired = whole.pages.prefix(3).map { $0.texts.first?.pdfKitText?.first }
        #expect(paired == ["F", "S", "T"])
        #expect(whole.pages[2].texts.map(\.text) == ["THIRD"])

        for page in whole.pages {
            let reads = [
                try PDF.read(contentsOf: url, pages: [page.number]),
                try PDF.read(data: data, pages: [page.number]),
            ]
            for alone in reads {
                #expect(alone.pages.map(Self.everything) == [Self.everything(page)])
                #expect(Self.facts(alone) == Self.facts(whole))
            }
        }
    }

    @Test("a page of a file with embedded fonts is the same read alone")
    func pageAloneWithEmbeddedFonts() throws {
        let url = try Self.appleWritten()
        let whole = try PDF.read(contentsOf: url)
        #expect(whole.creator == "ReadTests")
        #expect(whole.producer != nil)
        #expect(
            whole.pages.map { $0.texts.first?.pdfKitText } == ["M26x5.0mm", "R12", "10,439"])
        for page in whole.pages {
            let alone = try PDF.read(contentsOf: url, pages: [page.number])
            #expect(alone.pages.map(Self.everything) == [Self.everything(page)])
            #expect(Self.facts(alone) == Self.facts(whole))
        }
    }

    @Test("several pages come in page order, and a number with no page is passed over")
    func severalPages() throws {
        let url = try Self.fourPages().file()
        let whole = try PDF.read(contentsOf: url)
        let some = try PDF.read(contentsOf: url, pages: [4, 99, 2, 0, -1, 5])
        #expect(some.pages.map(\.number) == [2, 4])
        #expect(
            some.pages.map(Self.everything)
                == [whole.pages[1], whole.pages[3]].map(Self.everything))
        #expect(some.pageCount == 4)
        let none = try PDF.read(contentsOf: url, pages: [])
        #expect(none.pages.isEmpty)
        #expect(Self.facts(none) == Self.facts(whole))
    }

    /// The numbers of the pages a read hands to the interpreter.
    static func interpreted(_ input: PDF.Input, _ selection: PDF.PageSelection) throws -> [Int] {
        var numbers: [Int] = []
        _ = try PDF.read(input, selection, crossCheck: true) { page, number, layerNames in
            numbers.append(number)
            return PDF.read(page, number: number, layerNames: layerNames)
        }
        return numbers
    }

    @Test("no page but those asked for is interpreted")
    func onlyThoseAreInterpreted() throws {
        let url = try Self.fourPages().file()
        let data = try Data(contentsOf: url)
        for input in [PDF.Input.file(url), .data(data)] {
            #expect(try Self.interpreted(input, .only([3])) == [3])
            #expect(try Self.interpreted(input, .only([4, 2])) == [2, 4])
            #expect(try Self.interpreted(input, .only([0, 9])) == [])
            #expect(try Self.interpreted(input, .only([])) == [])
            #expect(try Self.interpreted(input, .first(2)) == [1, 2])
        }
    }

    @Test("maximumPages still reads from page 1, and no pages for zero or less")
    func firstPages() throws {
        let url = try Self.fourPages().file()
        let data = try Data(contentsOf: url)
        let expected: [(Int?, [Int])] = [
            (nil, [1, 2, 3, 4]), (-1, []), (0, []), (2, [1, 2]), (99, [1, 2, 3, 4]),
        ]
        for (maximum, numbers) in expected {
            let fromFile = try PDF.read(contentsOf: url, maximumPages: maximum)
            let fromData = try PDF.read(data: data, maximumPages: maximum)
            #expect(fromFile.pages.map(\.number) == numbers)
            #expect(fromFile.pageCount == 4)
            #expect(Self.apartFromSource(fromData) == Self.apartFromSource(fromFile))
        }
    }

    // MARK: from Data

    @Test("a file's Data reads as the file does, apart from the URL")
    func dataAsFile() throws {
        let encrypted = try Self.appleWritten(ownerPassword: "owner")
        // The fixture is what it says: encrypted, and open to the empty password.
        #expect(CGPDFDocument(encrypted as CFURL)?.isEncrypted == true)
        let files = [try Self.fourPages().file(), try Self.appleWritten(), encrypted]
        for url in files {
            let fromFile = try PDF.read(contentsOf: url)
            let fromData = try PDF.read(data: try Data(contentsOf: url))
            #expect(!fromFile.pages.isEmpty)
            #expect(fromFile.url == url)
            #expect(fromData.url == PDF.Document.inMemoryURL)
            // The bytes are kept for a read of `Data`, and only for that.
            #expect(fromData.data == (try Data(contentsOf: url)) && fromFile.data == nil)
            #expect(Self.apartFromSource(fromData) == Self.apartFromSource(fromFile))
            // Not only alike: PDFKit did read the data.
            #expect(fromData.pages.first?.texts.first?.pdfKitText != nil)
        }
        #expect(!PDF.Document.inMemoryURL.isFileURL)
    }

    @Test("without PDFKit too")
    func dataWithoutPDFKit() throws {
        let url = try Self.fourPages().file()
        let data = try Data(contentsOf: url)
        let fromFile = try PDF.read(.file(url), .first(nil), crossCheck: false)
        let fromData = try PDF.read(.data(data), .first(nil), crossCheck: false)
        #expect(fromData.pages.allSatisfy { $0.texts.allSatisfy { $0.pdfKitText == nil } })
        #expect(Self.apartFromSource(fromData) == Self.apartFromSource(fromFile))
        for page in fromData.pages {
            let alone = try PDF.read(.data(data), .only([page.number]), crossCheck: false)
            #expect(alone.pages.map(Self.everything) == [Self.everything(page)])
        }
    }

    @Test("a slice of a longer Data is read as the bytes in the slice")
    func slice() throws {
        // A whole PDF of one page on each side, so a read of more than the slice shows.
        let other = MiniPDF(content: "0 0 m 1 1 l S").data()
        let data = Self.fourPages().data()
        let longer = other + data + other
        let slice = longer.dropFirst(other.count).dropLast(other.count)
        #expect(slice.startIndex != 0)
        #expect(try PDF.read(data: longer).pageCount != 4)
        #expect(
            Self.apartFromSource(try PDF.read(data: slice))
                == Self.apartFromSource(try PDF.read(data: data)))
    }

    @Test("the first pages are counted off, not listed, whatever count a file states")
    func enormousPageCount() {
        let numbers = PDF.PageSelection.first(nil).numbers(of: .max)
        #expect(Array(numbers.prefix(3)) == [1, 2, 3])
    }

    @Test("data that is no PDF, or is locked with a password, cannot be opened")
    func cannotOpen() throws {
        let locked = try Data(
            contentsOf: try Self.appleWritten(userPassword: "user", ownerPassword: "owner"))
        for data in [Data(), Data("not a PDF".utf8), locked] {
            #expect(throws: PDF.Error.cannotOpen) { try PDF.read(data: data) }
            #expect(throws: PDF.Error.cannotOpen) { try PDF.read(data: data, pages: [1]) }
        }
    }
}
