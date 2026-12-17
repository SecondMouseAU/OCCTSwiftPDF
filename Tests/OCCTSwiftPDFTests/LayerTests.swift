import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Optional content groups that the file keeps apart stay apart as layers, on PDFs written by hand.
@Suite("Layers")
struct LayerTests {
    /// A page with one optional content group per entry of `groups` (the group's `/Name` as PDF
    /// source, `nil` for none), named `/g1`, `/g2`, ... in the page's properties and listed in that
    /// order by the catalog, with those numbered in `off` turned off.
    static func pdf(_ groups: [String?], off: [Int] = [], content: String) -> MiniPDF {
        var pdf = MiniPDF(content: content)
        pdf.objects = groups.map { name in
            "<< /Type /OCG" + (name.map { " /Name (\($0))" } ?? "") + " >>"
        }
        let numbers = groups.indices.map { $0 + 1 }
        let properties = numbers.map { "/g\($0) {\($0)}" }.joined(separator: " ")
        pdf.resources = "<< /Properties << \(properties) >> >>"
        let listed = numbers.map { "{\($0)}" }.joined(separator: " ")
        let offList = off.map { "{\($0)}" }.joined(separator: " ")
        pdf.catalogExtra = "/OCProperties << /OCGs [\(listed)] /D << /OFF [\(offList)] >> >>"
        return pdf
    }

    /// A line at height `y`, in group `/g<group>`, or in no group.
    static func line(_ y: Int, in group: Int? = nil) -> String {
        let line = "0 \(y) m 100 \(y) l S"
        return group.map { "/OC /g\($0) BDC \(line) EMC" } ?? line
    }

    /// One line in each of `count` groups.
    static func lines(_ count: Int) -> String {
        (1...count).map { line($0 * 10, in: $0) }.joined(separator: "\n")
    }

    static func read(_ pdf: MiniPDF, maximumPages: Int? = nil) throws -> PDF.Document {
        try PDF.read(contentsOf: try pdf.file(), maximumPages: maximumPages)
    }

    @Test("a group named 0 is not the layer of content in no group, and only it is off")
    func groupNamedZero() throws {
        let content = [Self.line(10, in: 1), Self.line(20)].joined(separator: "\n")
        let document = try Self.read(Self.pdf(["0"], off: [1], content: content))
        #expect(document.layers == ["0_2"])
        #expect(document.layersOff == ["0_2"])
        let page = try #require(document.pages.first)
        #expect(page.paths.map(\.layer) == ["0_2", nil])
        #expect(page.layers == ["0_2"])
        let drawing = page.drawing()
        #expect(drawing.layers.map(\.name) == ["0", "0_2"])
        #expect(drawing.entities.map { PDF.describe(layerOf: $0) } == ["0_2", "0"])
    }

    @Test("with a base state of off, every group that is not turned on is off")
    func baseStateOff() throws {
        var pdf = Self.pdf(["Shown", "Hidden", "Also"], content: Self.lines(3))
        pdf.catalogExtra =
            "/OCProperties << /OCGs [{1} {2} {3}] /D << /BaseState /OFF /ON [{1}] >> >>"
        let document = try Self.read(pdf)
        #expect(document.layersOff == ["Hidden", "Also"])
    }

    @Test(
        "two groups of one name are two layers, and only the one turned off is reported off",
        arguments: [(1, "Dim"), (2, "Dim_2")])
    func sameName(off: Int, reported: String) throws {
        let document = try Self.read(Self.pdf(["Dim", "Dim"], off: [off], content: Self.lines(2)))
        #expect(document.layers == ["Dim", "Dim_2"])
        #expect(document.layersOff == [reported])
        let page = try #require(document.pages.first)
        #expect(page.paths.map(\.layer) == ["Dim", "Dim_2"])
        let drawing = page.drawing()
        #expect(drawing.layers.map(\.name) == ["0", "Dim", "Dim_2"])
        #expect(drawing.entities.map { PDF.describe(layerOf: $0) } == ["Dim", "Dim_2"])
    }

    @Test("names that no other layer has are kept as the file writes them")
    func distinctNames() throws {
        let names = ["TEXT-0.25", "A/B", " spaced ", "Defpoints", "00", "unnamed"]
        let document = try Self.read(Self.pdf(names, content: Self.lines(names.count)))
        #expect(document.layers == names)
        let page = try #require(document.pages.first)
        #expect(page.drawing().layers.map(\.name) == ["0"] + names)
    }

    @Test(
        "a number never takes another group's name, and a numbered name is one a DXF can hold",
        arguments: [
            (["X", "X", "X_2"], ["X", "X_3", "X_2"]),
            (["X_2", "X", "X"], ["X_2", "X", "X_3"]),
            (["0", "0_2", "0"], ["0_3", "0_2", "0_4"]),
            // A DXF compares names without regard to case or the spaces around them.
            (["Dim", "dim", "Dim "], ["Dim", "dim_2", "Dim_3"]),
            // Nor can it hold a line break or a control character, here at a name's end.
            (["0\\r", "Dim", "Dim\\n", "\\001Dim"], ["0_2", "Dim", "Dim_2", "Dim_3"]),
            (["A/B", "A/B"], ["A/B", "A_B_2"]),
            (["unnamed", "", " "], ["unnamed", "unnamed_2", "unnamed_3"]),
        ])
    func numbering(written: [String], expected: [String]) throws {
        let document = try Self.read(Self.pdf(written, content: Self.lines(written.count)))
        #expect(document.layers == expected)
        let page = try #require(document.pages.first)
        #expect(page.paths.map(\.layer) == expected)
    }

    @Test("every character a DXF layer name cannot hold is replaced in a numbered name")
    func forbiddenCharacters() throws {
        let written = "a<b>c\\\\d:e;f?g*h|i,j=k`l\"m\\nn"
        let document = try Self.read(Self.pdf([written, written], content: Self.lines(2)))
        #expect(document.layers.last == "a_b_c_d_e_f_g_h_i_j_k_l_m_n_2")
    }

    @Test("a numbered name is no longer than a DXF symbol name may be")
    func longName() throws {
        let written = String(repeating: "x", count: 300)
        let document = try Self.read(Self.pdf([written, written], content: Self.lines(2)))
        #expect(document.layers == [written, String(repeating: "x", count: 253) + "_2"])
    }

    @Test("a group with no name, or an empty one, is a layer of its own and not layer 0")
    func noName() throws {
        let content = [Self.lines(2), Self.line(30)].joined(separator: "\n")
        let document = try Self.read(Self.pdf([nil, ""], off: [1], content: content))
        #expect(document.layers == ["unnamed", "unnamed_2"])
        #expect(document.layersOff == ["unnamed"])
        let page = try #require(document.pages.first)
        #expect(page.paths.map(\.layer) == ["unnamed", "unnamed_2", nil])
        #expect(page.drawing().layers.map(\.name) == ["0", "unnamed", "unnamed_2"])
    }

    @Test("a group has one name on every page, whichever pages are read, from a file or its bytes")
    func stableNames() throws {
        // The second page uses only the second group of the name, and the group named 0.
        var pdf = Self.pdf(["Dim", "Dim", "0"], off: [2], content: Self.lines(3))
        pdf.morePages = [
            .init(content: [Self.line(10, in: 3), Self.line(20, in: 2)].joined(separator: "\n"))
        ]
        let first = try Self.read(pdf)
        let again = try Self.read(pdf)
        let short = try Self.read(pdf, maximumPages: 1)
        let secondAlone = [
            try PDF.read(contentsOf: try pdf.file(), pages: [2]),
            try PDF.read(data: pdf.data(), pages: [2]),
        ]
        let others = [
            try PDF.read(data: pdf.data()), try PDF.read(data: pdf.data(), pages: []),
        ]
        #expect(
            first.pages.map { $0.paths.map(\.layer) } == [
                ["Dim", "Dim_2", "0_2"], ["0_2", "Dim_2"],
            ])
        #expect(
            again.pages.map { $0.paths.map(\.layer) } == first.pages.map { $0.paths.map(\.layer) })
        for document in secondAlone {
            #expect(document.pages.map { $0.paths.map(\.layer) } == [["0_2", "Dim_2"]])
        }
        for document in [first, again, short] + secondAlone + others {
            #expect(document.layers == ["Dim", "Dim_2", "0_2"])
            #expect(document.layersOff == ["Dim_2"])
        }
    }

    @Test("a membership dictionary and a form's own group give the layer of that very group")
    func membershipAndForm() throws {
        var pdf = Self.pdf(["Dim", "Dim"], content: "/OC /m BDC 0 0 m 1 0 l S EMC /Fm Do /Fm2 Do")
        pdf.objects += [
            "<< /Type /OCMD /OCGs [{2}] >>",
            MiniPDF.stream(
                "/Type /XObject /Subtype /Form /BBox [0 0 9 9] /OC {2}", "0 1 m 1 1 l S"),
            // A form that names a group through resources of its own.
            MiniPDF.stream(
                "/Type /XObject /Subtype /Form /BBox [0 0 9 9] "
                    + "/Resources << /Properties << /p {2} >> >>",
                "/OC /p BDC 0 2 m 1 2 l S EMC"),
        ]
        pdf.resources = "<< /Properties << /m {3} >> /XObject << /Fm {4} /Fm2 {5} >> >>"
        let page = try #require(try Self.read(pdf).pages.first)
        #expect(page.paths.map(\.layer) == ["Dim_2", "Dim_2", "Dim_2"])
    }

    @Test("a dictionary the catalog does not list as a group goes by its name")
    func unlisted() throws {
        // The first and last dictionaries are written in the content stream; `/u1` to `/u3` are
        // objects not in `/OCGs`.
        var pdf = Self.pdf(
            ["Dim", "Dim"],
            content: [
                "/OC << /Type /OCG /Name (Dim) >> BDC 0 1 m 1 1 l S EMC",
                "/OC /u1 BDC 0 2 m 1 2 l S EMC",
                "/OC /u2 BDC 0 3 m 1 3 l S EMC",
                "/OC /u3 BDC 0 4 m 1 4 l S EMC",
                "/OC << /Type /OCG /Name (0) >> BDC 0 5 m 1 5 l S EMC",
            ].joined(separator: "\n"))
        pdf.objects += [
            "<< /Type /OCG /Name (Dim) >>", "<< /Type /OCG /Name (Other) >>",
            "<< /Type /OCG >>",
        ]
        pdf.resources = "<< /Properties << /u1 {3} /u2 {4} /u3 {5} >> >>"
        let document = try Self.read(pdf)
        #expect(document.layers == ["Dim", "Dim_2"])
        let page = try #require(document.pages.first)
        #expect(page.paths.map(\.layer) == ["Dim", "Dim", "Other", nil, "0_unlisted"])
    }

    /// One line on each of the groups written into the content stream under `names`.
    private static func inline(_ names: [String]) -> String {
        names.enumerated().map { y, name in
            "/OC << /Type /OCG /Name (\(name)) >> BDC 0 \(y) m 1 \(y) l S EMC"
        }.joined(separator: "\n")
    }

    @Test("a name only unlisted dictionaries have does not depend on what was read before it")
    func unlistedAcrossPages() throws {
        // Page 2 is named as it is when read alone: `DIM` is not marked for page 1's `dim`, and
        // `0 ` gets the layer page 1's `0` got.
        var pdf = MiniPDF(content: Self.inline(["dim", "0"]))
        pdf.morePages = [.init(content: Self.inline(["DIM", "0 "]))]
        let document = try Self.read(pdf)
        #expect(
            document.pages.map { $0.paths.map(\.layer) }
                == [["dim", "0_unlisted"], ["DIM", "0_unlisted"]])
        let alone = try PDF.read(data: pdf.data(), pages: [2])
        #expect(alone.pages.map { $0.paths.map(\.layer) } == [["DIM", "0_unlisted"]])
    }

    @Test("different names that only unlisted dictionaries have are different layers")
    func unlistedDistinct() throws {
        // The declared groups take `Dim` and `0_unlisted`, so `DIM` and `0` cannot stay or be
        // marked plainly.
        let names = ["DIM", "0", "0_unlisted_2", "0_2", "unnamed", "", "Walls"]
        let document = try Self.read(
            Self.pdf(["Dim", "0_unlisted"], content: Self.inline(names)))
        #expect(
            document.pages.first?.paths.map(\.layer) == [
                "DIM_unlisted", "0_unlisted_2", "0_unlisted_2_unlisted", "0_2", "unnamed",
                "_unlisted", "Walls",
            ])
        // A declared group with no name takes `unnamed`, from a blank name and from `unnamed`.
        let blank = try Self.read(Self.pdf([nil], content: Self.inline([" ", "unnamed"])))
        #expect(blank.pages.first?.paths.map(\.layer) == ["_unlisted", "unnamed_unlisted"])
    }
}
