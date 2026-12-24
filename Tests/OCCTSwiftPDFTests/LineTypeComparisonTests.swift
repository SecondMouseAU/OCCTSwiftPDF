import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// The comparison of a page's line types with a reference's, by coordinates.
@Suite("Line type comparison")
struct LineTypeComparisonTests {
    /// A reference at 1:2 (two units to a millimetre on the paper): a solid line on a layer that
    /// is solid, a line on a layer that is dashed and says nothing itself, and a line that names
    /// a chain line type over its layer's solid one.
    static func reference() -> DXF.Drawing {
        func identity(_ name: String) -> DXF.Identity { DXF.Identity(locator: name) }
        var drawing = DXF.Drawing(
            entities: [
                .line(a: DXF.Point(0, 0), b: DXF.Point(200, 0), layer: "VISIBLE", color: 7),
                .line(a: DXF.Point(0, 40), b: DXF.Point(200, 40), layer: "HIDDEN", color: 7),
                .line(a: DXF.Point(0, 80), b: DXF.Point(200, 80), layer: "VISIBLE", color: 7),
            ],
            layers: [
                DXF.Layer(name: "VISIBLE", identity: identity("L1")),
                DXF.Layer(name: "HIDDEN", identity: identity("L2"), lineTypeName: "DASHED"),
            ],
            lineTypes: [
                DXF.LineType(name: "CONTINUOUS", identity: identity("T1")),
                DXF.LineType(
                    name: "DASHED", identity: identity("T2"), pattern: [6, -4], patternLength: 10),
                DXF.LineType(
                    name: "CENTER", identity: identity("T3"), pattern: [16, -4, 4, -4],
                    patternLength: 28),
            ])
        drawing.entityLineTypes = [nil, "BYLAYER", "center"]
        return drawing
    }

    static let placement = PDF.Placement(
        scale: 0.5, rotationDeg: 0, translationX: 10, translationY: 10)

    /// A page's drawing from lines in millimetres on the paper, each with its line type.
    static func drawing(_ lines: [(y: Double, from: Double, to: Double, dash: [Double])])
        -> DXF.Drawing
    {
        var table = LineTypeTable()
        let names = lines.map { table.name(ofDash: $0.dash) }
        var drawing = DXF.Drawing(
            entities: lines.map {
                .line(a: DXF.Point($0.from, $0.y), b: DXF.Point($0.to, $0.y), layer: "0", color: 7)
            }, lineTypes: table.records(for: names))
        drawing.entityLineTypes = names
        return drawing
    }

    @Test("solid on solid and dashed on dashed agree, with BYLAYER resolved through the layer")
    func agreement() {
        let page = Self.drawing([
            (10, 10, 110, []), (30, 10, 110, [3, 2]), (50, 10, 110, [8, 2, 2, 2]),
        ])
        let comparison = PDF.compareLineTypes(
            page, with: Self.reference(), placedBy: Self.placement)
        #expect(comparison.matches.count == 3 && comparison.disagreeing.isEmpty)
        #expect(comparison.unmatched == 0 && comparison.ambiguous == 0)
        #expect(comparison.matches.map(\.reference) == [0, 1, 2])
        #expect(comparison.matches.map(\.referenceLineType) == ["CONTINUOUS", "DASHED", "CENTER"])
        #expect(comparison.matches.map(\.samePatternShape) == [false, true, true])
        #expect(comparison.matches.allSatisfy { abs($0.length - 100) < 1e-9 && $0.covered == 1 })
    }

    @Test("a dash drawn as a solid stroke disagrees with the dashed line it lies on")
    func solidDash() {
        let page = Self.drawing([
            (30, 20, 23, []), (30, 25, 28, []), (10, 20, 60, [3, 2]), (10, 60, 108, [3, 2, 1, 2]),
        ])
        let comparison = PDF.compareLineTypes(
            page, with: Self.reference(), placedBy: Self.placement)
        #expect(comparison.matches.count == 4 && comparison.agreeing.isEmpty)
        #expect(comparison.matches.map(\.isDashed) == [false, false, true, true])
        #expect(comparison.matches.map(\.referenceIsDashed) == [true, true, false, false])
    }

    @Test("away from the reference is unmatched, and under a solid and a dashed line is ambiguous")
    func neither() {
        var reference = Self.reference()
        let types = reference.entityLineTypes
        // A solid line drawn over the dashed one.
        reference.entities.append(
            .line(a: DXF.Point(0, 40), b: DXF.Point(200, 40), layer: "VISIBLE", color: 7))
        reference.entityLineTypes = types + [nil]
        let page = Self.drawing([(30, 10, 110, [3, 2]), (70, 10, 110, []), (10, 60, 200, [])])
        let comparison = PDF.compareLineTypes(page, with: reference, placedBy: Self.placement)
        #expect(comparison.matches.isEmpty)
        #expect(comparison.ambiguous == 1 && abs(comparison.ambiguousLength - 100) < 1e-9)
        // The second lies on nothing, and the third on the reference for under half its length.
        #expect(comparison.unmatched == 2 && abs(comparison.unmatchedLength - 240) < 1e-9)
        #expect(PDF.strokeLengths(of: page) == [100, 100, 140])
    }

    @Test("a reference line type with no record is unknown, not solid")
    func unknownReference() {
        var reference = Self.reference()
        reference.entityLineTypes = [nil, "PHANTOM", "center"]
        // A layer that is on no table resolves to Continuous, which is solid with no record.
        reference.layers.removeAll { $0.name == "VISIBLE" }
        reference.lineTypes.removeAll { $0.name == "CONTINUOUS" }
        let page = Self.drawing([(10, 10, 110, []), (30, 10, 110, [3, 2])])
        let comparison = PDF.compareLineTypes(page, with: reference, placedBy: Self.placement)
        #expect(comparison.matches.map(\.entity) == [0])
        #expect(comparison.matches.first?.agrees == true)
        #expect(comparison.unknownReference == 1)
        #expect(abs(comparison.unknownReferenceLength - 100) < 1e-9)
        #expect(comparison.unmatched == 0 && comparison.ambiguous == 0 && comparison.partial == 0)
    }

    @Test("an entity along two line types, neither along enough of it, is partial")
    func partial() {
        var reference = Self.reference()
        // The dashed line now stops half way, and a chain line carries on from there.
        reference.entities = [
            .line(a: DXF.Point(0, 40), b: DXF.Point(100, 40), layer: "HIDDEN", color: 7),
            .line(a: DXF.Point(100, 40), b: DXF.Point(200, 40), layer: "VISIBLE", color: 7),
            .line(a: DXF.Point(0, 0), b: DXF.Point(100, 0), layer: "VISIBLE", color: 7),
            .line(a: DXF.Point(100, 0), b: DXF.Point(200, 0), layer: "VISIBLE", color: 7),
        ]
        reference.entityLineTypes = [nil, "CENTER", nil, nil]
        let page = Self.drawing([(30, 10, 110, [3, 2]), (10, 10, 110, [])])
        let comparison = PDF.compareLineTypes(page, with: reference, placedBy: Self.placement)
        // Two pieces of one line type are one line type: the solid line matches.
        #expect(comparison.matches.map(\.entity) == [1])
        #expect(comparison.matches.first?.covered == 1)
        #expect(comparison.partial == 1 && abs(comparison.partialLength - 100) < 1e-9)
        #expect(comparison.unmatched == 0)
    }
}
