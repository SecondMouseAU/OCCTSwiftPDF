import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Where a reference is placed when the texts the two drawings share agree on more than one
/// placement (issue 142).
@Suite("Reference placer")
struct ReferencePlacerTests {
    /// The lines of a sheet 200 mm by 120 mm, at `scale` units to the millimetre from
    /// (`dx`, `dy`): a frame, two uprights and a rail at uneven places, and a circle.
    static func geometry(scale: Double, dx: Double, dy: Double) -> [DXF.Entity] {
        func p(_ x: Double, _ y: Double) -> DXF.Point { DXF.Point(x * scale + dx, y * scale + dy) }
        func line(_ a: DXF.Point, _ b: DXF.Point) -> DXF.Entity {
            .line(a: a, b: b, layer: "0", color: 7)
        }
        return [
            line(p(0, 0), p(200, 0)), line(p(200, 0), p(200, 120)), line(p(200, 120), p(0, 120)),
            line(p(0, 120), p(0, 0)), line(p(37, 0), p(37, 120)), line(p(91, 0), p(91, 120)),
            line(p(0, 44), p(200, 44)),
            .circle(center: p(150, 85), radius: 20 * scale, layer: "0", color: 7),
        ]
    }

    /// A text of the sheet at (`x`, `y`) millimetres, likewise.
    static func text(
        _ string: String, _ x: Double, _ y: Double, scale: Double, dx: Double, dy: Double
    ) -> DXF.Entity {
        .text(
            at: DXF.Point(x * scale + dx, y * scale + dy), height: 3 * scale, rotationDeg: 0,
            string: string, layer: "0", color: 7)
    }

    /// Where the texts stand on the sheet, in two sets, each spread over it.
    static let spread: [(String, Double, Double)] = [
        ("A1", 10, 10), ("A2", 180, 15), ("A3", 20, 100), ("A4", 170, 110), ("A5", 100, 60),
        ("A6", 60, 30),
    ]
    static let block: [(String, Double, Double)] = [
        ("B1", 30, 20), ("B2", 160, 25), ("B3", 50, 95), ("B4", 140, 100), ("B5", 110, 20),
        ("B6", 80, 105),
    ]

    /// The sheet on the paper and its reference at 1:80.
    ///
    /// On the paper the texts of `block` stand `shift` millimetres to the right of where the reference has them, as a format
    /// that places a text by another point of it leaves them.
    ///
    /// With `more`, the reference has a view beside the sheet that the paper has not, as a
    /// later revision would: a quarter of its length.
    static func pair(
        spread: Int, block: Int, shift: Double, more: Bool = false
    ) -> (paper: DXF.Drawing, reference: DXF.Drawing) {
        var paper = geometry(scale: 1, dx: 20, dy: 30)
        var reference = geometry(scale: 80, dx: -5000, dy: 1200)
        if more {
            for y in [140.0, 150, 160] {
                reference.append(
                    .line(
                        a: DXF.Point(0 * 80 - 5000, y * 80 + 1200),
                        b: DXF.Point(120 * 80 - 5000, y * 80 + 1200), layer: "0", color: 7))
            }
        }
        for (string, x, y) in Self.spread.prefix(spread) {
            paper.append(text(string, x, y, scale: 1, dx: 20, dy: 30))
            reference.append(text(string, x, y, scale: 80, dx: -5000, dy: 1200))
        }
        for (string, x, y) in Self.block.prefix(block) {
            paper.append(text(string, x + shift, y, scale: 1, dx: 20, dy: 30))
            reference.append(text(string, x, y, scale: 80, dx: -5000, dy: 1200))
        }
        return (DXF.Drawing(entities: paper), DXF.Drawing(entities: reference))
    }

    @Test("the placement fewer texts agree with is taken where it covers both drawings")
    func fewerAnchorsRight() throws {
        // Six texts stand 6 mm to the right on the paper and agree on a placement that far
        // off; five others agree on the right one.
        let sheets = Self.pair(spread: 5, block: 6, shift: 6)
        let result = try #require(PDF.compare(sheets.paper, with: sheets.reference))
        #expect(result.anchors == 11)
        #expect(result.placementsTried >= 2 && result.placementTaken == 1)
        #expect(result.anchorsUsed == 5)
        #expect(abs(result.scale - 1.0 / 80) < 1e-9, "\(result.scale)")
        #expect(abs(result.rotationDeg) < 1e-6)
        // The reference's (-5000, 1200) is the paper's (20, 30).
        #expect(abs(result.translation.x - 82.5) < 1e-6, "\(result.translation.x)")
        #expect(abs(result.translation.y - 15) < 1e-6)
        #expect(result.referenceCovered > 0.999 && result.pdfCovered > 0.999)
        // The placement the six agree on is the one that was tried first, and it leaves
        // the uprights and the circle of each drawing off the other's.
        let placer = PDF.ReferencePlacer(
            pairs: Self.anchors(sheets), drawing: sheets.paper, reference: sheets.reference,
            tolerance: 0.2)
        let tried = placer.tried()
        try #require(tried.count == result.placementsTried)
        #expect(tried[0].anchorsUsed == 6)
        #expect(abs(tried[0].fit.tx - 88.5) < 0.05, "\(tried[0].fit.tx)")
        #expect(tried[0].cover.share.pdf < 0.7 && tried[0].cover.share.reference < 0.7)
    }

    /// The texts that occur once in each of the two drawings, as `PDF.compare` pairs them.
    static func anchors(
        _ sheets: (paper: DXF.Drawing, reference: DXF.Drawing)
    ) -> [(from: DXF.Point2, to: DXF.Point2)] {
        var paper: [String: DXF.Point2] = [:]
        for text in PDF.texts(sheets.paper) { paper[text.key] = text.at }
        var out: [(from: DXF.Point2, to: DXF.Point2)] = []
        for text in PDF.texts(sheets.reference).sorted(by: { $0.key < $1.key }) {
            if let at = paper[text.key] { out.append((text.at, at)) }
        }
        return out
    }

    @Test("the placement most texts agree with stays where it covers as much")
    func mostAnchorsRight() throws {
        // Six texts agree on the right placement and five others on one 6 mm off. The
        // reference has a view the paper lacks, so the right placement leaves a quarter of
        // it uncovered and the other is tried; it covers less.
        let sheets = Self.pair(spread: 6, block: 5, shift: 6, more: true)
        let result = try #require(PDF.compare(sheets.paper, with: sheets.reference))
        #expect(result.placementsTried >= 2 && result.placementTaken == 0)
        #expect(result.anchorsUsed == 6)
        #expect(abs(result.translation.x - 82.5) < 1e-6 && abs(result.scale - 1.0 / 80) < 1e-9)
        #expect(result.pdfCovered > 0.999)
        #expect(result.referenceCovered > 0.7 && result.referenceCovered < 0.8)
    }

    @Test("where the first placement covers all but a twentieth, no other is tried")
    func nothingToGain() throws {
        // The same two sets of texts on two drawings that are the same: the placement of
        // the six leaves under a tenth of the two together, which no other can add.
        let sheets = Self.pair(spread: 6, block: 5, shift: 6)
        let result = try #require(PDF.compare(sheets.paper, with: sheets.reference))
        #expect(result.placementsTried == 1 && result.placementTaken == 0)
        #expect(result.referenceCovered > 0.999 && result.pdfCovered > 0.999)
        let agreements = PDF.Similarity.agreements(Self.anchors(sheets), within: 2)
        #expect(agreements.count >= 2 && agreements[1].inliers.count == 5)
    }

    @Test("texts that all agree give one placement to try")
    func oneAgreement() throws {
        let sheets = Self.pair(spread: 6, block: 6, shift: 0)
        let result = try #require(PDF.compare(sheets.paper, with: sheets.reference))
        #expect(result.anchors == 12 && result.anchorsUsed == 12)
        #expect(result.placementsTried == 1 && result.placementTaken == 0)
    }

    /// A placement under which `covered` of each drawing's `count` lines are on the other's.
    static func placed(_ covered: Int, of count: Int) -> PDF.PlacedReference {
        func lines(_ rows: [Int]) -> DXF.Drawing {
            DXF.Drawing(
                entities: rows.map {
                    .line(
                        a: DXF.Point(0, Double($0) * 5), b: DXF.Point(100, Double($0) * 5),
                        layer: "0", color: 7)
                })
        }
        // The reference has the first `covered` of the paper's lines and lines of its own.
        let unit = PDF.Similarity(scale: 1, rotation: 0, tx: 0, ty: 0)
        let cover = PDF.CoverDistances(
            pdf: PDF.segments(lines(Array(0..<count)), transform: nil),
            reference: lines(Array(0..<covered) + Array(1_000..<(1_000 + count - covered))),
            placedBy: unit, tolerance: 0.2)
        return PDF.PlacedReference(
            fit: unit, start: unit, anchorsUsed: 2, anchorResidual: 0, geometryResidual: 0,
            cover: cover)
    }

    @Test("another placement is taken only where it covers a tenth of a drawing more")
    func gain() {
        let half = Self.placed(5, of: 10)
        #expect(abs(half.cover.share.pdf - 0.5) < 1e-12)
        #expect(abs(half.cover.share.reference - 0.5) < 1e-12)
        let more = Self.placed(6, of: 10)
        let most = Self.placed(9, of: 10)
        let less = Self.placed(4, of: 10)
        #expect(PDF.ReferencePlacer.chosen(among: []) == nil)
        #expect(PDF.ReferencePlacer.chosen(among: [half]) == 0)
        // 0.2 more of the two together: taken. Of several, the one that covers most is.
        #expect(PDF.ReferencePlacer.chosen(among: [half, more]) == 1)
        #expect(PDF.ReferencePlacer.chosen(among: [half, more, most]) == 2)
        #expect(PDF.ReferencePlacer.chosen(among: [half, most, more]) == 1)
        // Less, or as much, is not; nor is the first given up for one that covers less.
        #expect(PDF.ReferencePlacer.chosen(among: [half, less]) == 0)
        #expect(PDF.ReferencePlacer.chosen(among: [half, half]) == 0)
        #expect(PDF.ReferencePlacer.chosen(among: [most, more, half]) == 0)
        // 0.02 more of the two together is under the tenth asked.
        let coarse = Self.placed(50, of: 100)
        let fine = Self.placed(51, of: 100)
        #expect(fine.covered - coarse.covered > 0.019 && fine.covered - coarse.covered < 0.021)
        #expect(PDF.ReferencePlacer.chosen(among: [coarse, fine]) == 0)
    }

    @Test("the agreements are in the order of their anchors, the first being the robust fit's")
    func agreements() throws {
        let sheets = Self.pair(spread: 5, block: 6, shift: 6)
        let pairs = Self.anchors(sheets)
        try #require(pairs.count == 11)
        let found = PDF.Similarity.agreements(pairs, within: 2)
        try #require(found.count >= 2)
        #expect(found[0].inliers.count == 6 && found[1].inliers.count == 5)
        #expect(Set(found[0].inliers).isDisjoint(with: found[1].inliers))
        for (a, b) in zip(found, found.dropFirst()) {
            #expect(a.inliers.count >= b.inliers.count)
        }
        // No two are of the same anchors.
        #expect(Set(found.map(\.inliers)).count == found.count)
        let robust = try #require(PDF.Similarity.robustFit(pairs, within: 2))
        #expect(found[0].fit.scale == robust.scale && found[0].fit.rotation == robust.rotation)
        #expect(found[0].fit.tx == robust.tx && found[0].fit.ty == robust.ty)
        // The same list each time, and with the anchors in the other order the same sets.
        let again = PDF.Similarity.agreements(pairs, within: 2)
        #expect(again.map(\.inliers) == found.map(\.inliers))
        let turned = PDF.Similarity.agreements(pairs.reversed(), within: 2)
        let last = pairs.count - 1
        #expect(
            Set(turned.map { Set($0.inliers.map { last - $0 }) })
                == Set(found.map { Set($0.inliers) }))
    }

    @Test("a similarity is undone, and two are apart by what they do to the corners of a box")
    func corners() {
        let one = PDF.Similarity(scale: 0.0125, rotation: 0.3, tx: 40, ty: -15)
        let point = DXF.Point2(123.5, -77.25)
        let back = one.unapply(one.apply(point))
        #expect(abs(back.x - point.x) < 1e-9 && abs(back.y - point.y) < 1e-9)
        let low = DXF.Point2(0, 0)
        let high = DXF.Point2(200, 100)
        #expect(one.farthest(from: one, overBoxFrom: low, to: high) < 1e-9)
        var moved = one
        moved.tx += 3
        moved.ty -= 4
        #expect(abs(one.farthest(from: moved, overBoxFrom: low, to: high) - 5) < 1e-9)
    }
}
