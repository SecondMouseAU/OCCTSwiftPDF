import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The share of each of two drawings of one sheet that the other has, for a reference that is
/// already placed (issue 149).
@Suite("Covered share")
struct CoveredShareTests {
    /// A horizontal line of `length` millimetres from (`x`, `y`).
    static func line(_ x: Double, _ y: Double, length: Double) -> DXF.Entity {
        .line(a: DXF.Point(x, y), b: DXF.Point(x + length, y), layer: "0", color: 7)
    }

    /// The reference's own coordinates of a point on the paper under `placement`.
    static func reference(of paper: DXF.Point, by placement: PDF.Placement) -> DXF.Point {
        let turn: Double = placement.rotationDeg * Double.pi / 180
        let dx: Double = (paper.x - placement.translationX) / placement.scale
        let dy: Double = (paper.y - placement.translationY) / placement.scale
        return DXF.Point(dx * cos(turn) + dy * sin(turn), -dx * sin(turn) + dy * cos(turn))
    }

    static let identity = PDF.Placement(scale: 1, rotationDeg: 0, translationX: 0, translationY: 0)

    @Test("what one drawing has and the other lacks lowers the share of the one that has it")
    func bothWays() {
        // The PDF has three lines of 100 mm, the reference two of them and one of 50 mm that
        // the PDF has not: two thirds of the PDF and four fifths of the reference are covered.
        let pdf = DXF.Drawing(entities: [
            Self.line(0, 0, length: 100), Self.line(0, 10, length: 100),
            Self.line(0, 20, length: 100),
        ])
        let reference = DXF.Drawing(entities: [
            Self.line(0, 0, length: 100), Self.line(0, 10, length: 100),
            Self.line(0, 40, length: 50),
        ])
        let share = PDF.coveredShare(of: pdf, with: reference, placedBy: Self.identity)
        #expect(share.pdfSamples == 1_200 && share.referenceSamples == 1_000)
        #expect(abs(share.pdf - 2.0 / 3) < 1e-12, "\(share.pdf)")
        #expect(abs(share.reference - 0.8) < 1e-12, "\(share.reference)")
        #expect(share.tolerance == 0.2)
    }

    @Test("the reference is asked where the placement puts it, turned, scaled and moved")
    func placed() {
        let placement = PDF.Placement(
            scale: 0.0125, rotationDeg: 90, translationX: 40, translationY: -15)
        let pdf = DXF.Drawing(entities: [
            Self.line(10, 10, length: 80), Self.line(10, 30, length: 80),
        ])
        func placedLine(_ y: Double) -> DXF.Entity {
            .line(
                a: Self.reference(of: DXF.Point(10, y), by: placement),
                b: Self.reference(of: DXF.Point(90, y), by: placement), layer: "0", color: 7)
        }
        let reference = DXF.Drawing(entities: [placedLine(10), placedLine(30)])
        let share = PDF.coveredShare(of: pdf, with: reference, placedBy: placement)
        #expect(share.pdf == 1 && share.reference == 1)
        // Unplaced, the reference is nowhere near the PDF's lines.
        let unplaced = PDF.coveredShare(of: pdf, with: reference, placedBy: Self.identity)
        #expect(unplaced.pdf == 0 && unplaced.reference == 0)
        #expect(unplaced.pdfSamples == share.pdfSamples)
    }

    @Test("a line is covered within the tolerance and not past it")
    func tolerance() {
        let pdf = DXF.Drawing(entities: [Self.line(0, 0, length: 100)])
        let near = DXF.Drawing(entities: [Self.line(0, 0.15, length: 100)])
        #expect(PDF.coveredShare(of: pdf, with: near, placedBy: Self.identity).pdf == 1)
        let wide = PDF.coveredShare(of: pdf, with: near, placedBy: Self.identity, tolerance: 0.1)
        #expect(wide.pdf == 0 && wide.reference == 0 && wide.tolerance == 0.1)
    }

    @Test("the shares are those of the comparison that made the placement")
    func asCompared() throws {
        var paper = ComparisonTests.sheet(scale: 1, dx: 20, dy: 30)
        paper.entities.removeAll { if case .circle = $0 { true } else { false } }
        paper.entities.append(Self.line(20, 120, length: 60))
        let fullSize = ComparisonTests.sheet(scale: 80, dx: -5000, dy: 1200)
        let compared = try #require(PDF.compare(paper, with: fullSize))
        // The circle is in the reference alone and the line in the PDF alone.
        #expect(compared.referenceCovered < 0.85 && compared.pdfCovered < 0.85)
        let share = PDF.coveredShare(of: paper, with: fullSize, placedBy: compared.placement)
        #expect(share.pdfSamples == compared.pdfSamples)
        #expect(share.referenceSamples == compared.referenceSamples)
        #expect(abs(share.pdf - compared.pdfCovered) < 1e-9)
        #expect(abs(share.reference - compared.referenceCovered) < 1e-9)
    }

    @Test("a drawing with no length has no share, and nothing is divided by nothing")
    func noLength() {
        let texts = DXF.Drawing(entities: [
            .text(
                at: DXF.Point(0, 0), height: 3, rotationDeg: 0, string: "A", layer: "0", color: 7)
        ])
        let lines = DXF.Drawing(entities: [Self.line(0, 0, length: 10)])
        let share = PDF.coveredShare(of: texts, with: lines, placedBy: Self.identity)
        #expect(share.pdf == 0 && share.pdfSamples == 0)
        #expect(share.reference == 0 && share.referenceSamples == 40)
    }
}
