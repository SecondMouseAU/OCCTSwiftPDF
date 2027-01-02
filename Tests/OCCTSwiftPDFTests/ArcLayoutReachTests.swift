import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// How far a whole turn of curves may be from the reference circle the layout gives for it
/// (issue 151): two and a half device units, where the on-circle tolerance is less.
@Suite("A layout's turn within two and a half units of its circle")
struct ArcLayoutReachTests {
    typealias Quality = ArcMatchQualityTests
    typealias Along = ArcAlongTests
    typealias Sheet = ArcDeviceLayoutTests

    static let step = Sheet.step

    /// The sheet of `ArcDeviceLayoutTests` with one more symbol.
    ///
    /// Rings of 19.5 and 17.5 units for reference circles of 20.68 and 18.47, the rings'
    /// centre `offset` units to the right of the circles'. The rings are fits 6 and 7 and
    /// the circles entities 6 and 7.
    static func sheet(offset: Double) -> (fits: [PDF.ArcFit], entities: [DXF.Entity]) {
        var (fits, entities) = Sheet.sheet()
        let symbol = DXF.Point(Along.centre.x, Along.centre.y + 30)
        let drawn = DXF.Point(symbol.x + offset * step, symbol.y)
        fits += [Sheet.ring(19.5, at: drawn), Sheet.ring(17.5, at: drawn)]
        entities += [Sheet.circle(20.68, at: symbol), Sheet.circle(18.47, at: symbol)]
        return (fits, entities)
    }

    /// Whether the outer ring, `offset` units off the centre of its circle, is on it.
    static func outerOnItsOwn(offset: Double) throws -> Bool {
        let (fits, entities) = sheet(offset: offset)
        return try Sheet.compare(fits, entities).matches.contains {
            $0.fit == 6 && $0.reference == 6 && $0.followsLayout
        }
    }

    @Test("a ring 0.21 mm from its own circle has that one, not the next ring in")
    func ownCircle() throws {
        // 1.3 units off centre and 1.18 inside: 2.48 units, 0.21 mm at 300 to the inch.
        let (fits, entities) = Self.sheet(offset: 1.3)
        #expect((1.18 + 1.3) * Self.step > PDF.onCircleTolerance)
        var fitted = try Quality.fitted(fits)
        let files: [(entities: [DXF.Entity], own: [Int])] = [
            (entities, Array(0..<8)), (Array(entities.reversed()), Array((0..<8).reversed())),
        ]
        let orders = [Array(0..<8), Array((0..<8).reversed()), [6, 0, 7, 1, 5, 2, 4, 3]]
        for order in orders {
            fitted.fits = order.map { fits[$0] }
            for (entities, own) in files {
                let drawing = DXF.Drawing(entities: entities)
                let result = PDF.compareArcs(
                    fitted, with: drawing, placedBy: Quality.onPaper, within: 0.5,
                    onCircle: PDF.onCircleTolerance, deviceStep: Self.step)
                #expect(result.layout?.rule == .truncated)
                try #require(result.matches.count == 8)
                for match in result.matches {
                    let fit = order[match.fit]
                    #expect(match.reference == own[fit], "\(order) fit \(fit)")
                    #expect(match.followsLayout && match.sharing == 0, "\(order) fit \(fit)")
                }
                #expect(result.unmatchedFits.isEmpty && result.unmatchedReference.isEmpty)
                // With no step the outer ring does not have its own circle: the step gives it.
                let plain = PDF.compareArcs(fitted, with: drawing, placedBy: Quality.onPaper)
                #expect(
                    !plain.matches.contains { order[$0.fit] == 6 && $0.reference == own[6] })
                let none = PDF.compareArcs(
                    fitted, with: drawing, placedBy: Quality.onPaper, within: 0.5,
                    onCircle: PDF.onCircleTolerance, deviceStep: 0)
                #expect(Sheet.pairing(of: none) == Sheet.pairing(of: plain))
            }
        }
    }

    @Test("past two and a half units the ring is not on its circle")
    func tooFar() throws {
        // 1.3 units off centre it is; 1.4 units off it is 2.58 units from its own circle.
        #expect(try Self.outerOnItsOwn(offset: 1.3))
        let (fits, entities) = Self.sheet(offset: 1.4)
        let result = try Sheet.compare(fits, entities)
        try #require(result.layout != nil)
        #expect(!result.matches.contains { $0.fit == 6 && $0.reference == 6 })
        #expect(result.unmatchedReference.map(\.index).contains(6))
        let inner = try #require(result.matches.first { $0.fit == 7 })
        #expect(inner.reference == 7 && inner.followsLayout)
    }

    @Test("only the circle the layout gives is asked in units, and only of a turn of curves")
    func onlyTheLayouts() throws {
        #expect(try Self.outerOnItsOwn(offset: 1.3))
        // A circle of 19.9 units, 2.1 units off centre, is 2.5 units from the ring at the
        // farthest, and the layout does not give it for a ring of 19.5: no match.
        var (fits, entities) = Self.sheet(offset: 1.3)
        let centre = fits[6].center
        entities[6] = Sheet.circle(19.9, at: DXF.Point(centre.x - 2.1 * Self.step, centre.y))
        entities.remove(at: 7)
        fits.remove(at: 7)
        let result = try Sheet.compare(fits, entities)
        try #require(result.layout != nil)
        #expect(result.unmatchedFits == [6])
        #expect(result.unmatchedReference.map(\.index) == [6])
        // The outer ring as a circle of chords is not drawn in the driver's box: it is not
        // asked in units, and what it has is what it has on a sheet with no step.
        var (chorded, circles) = Self.sheet(offset: 1.3)
        chorded[6] = Quality.fit(at: chorded[6].center, radius: chorded[6].radius, chords: 24)
        let asked = try Sheet.compare(chorded, circles)
        let plain = try Sheet.compare(chorded, circles, step: 0)
        try #require(asked.layout != nil)
        #expect(!asked.matches.contains { $0.fit == 6 && $0.reference == 6 })
        #expect(
            asked.matches.first { $0.fit == 6 }?.references
                == plain.matches.first { $0.fit == 6 }?.references)
        #expect(asked.matches.first { $0.fit == 6 }?.followsLayout != true)
        // And an arc of the reference of the layout's radius is not a circle of the driver's.
        circles[6] = .arc(
            center: DXF.Point(Along.centre.x, Along.centre.y + 30), radius: 20.68 * Self.step,
            startDeg: 0, endDeg: 350, layer: "0", color: 7)
        let (rings, _) = Self.sheet(offset: 1.3)
        let onArc = try Sheet.compare(rings, circles)
        #expect(!onArc.matches.contains { $0.fit == 6 && $0.reference == 6 })
    }

    @Test("a small ring wholly outside a circle is not on it, though each point is near it")
    func outside() throws {
        #expect(try Self.outerOnItsOwn(offset: 1.3))
        // A ring of half a unit 3 units from the centre of a circle of 1.03 units, which
        // the layout gives for it: its farthest point is 2.47 units from the circle, and
        // its centre and radius are 3.53 units off together.
        var (fits, entities) = Self.sheet(offset: 1.3)
        let centre = DXF.Point(Along.centre.x + 60, Along.centre.y + 30)
        fits.append(Sheet.ring(0.5, at: DXF.Point(centre.x + 3 * Self.step, centre.y)))
        entities.append(Sheet.circle(1.03, at: centre))
        #expect((3 + 0.5 - 1.03) * Self.step > PDF.onCircleTolerance)
        #expect(3 + 0.5 - 1.03 < PDF.DeviceLayout.farthestUnits)
        let result = try Sheet.compare(fits, entities)
        let layout = try #require(result.layout)
        #expect(layout.follows(drawn: 0.5 * Self.step, reference: 1.03 * Self.step))
        #expect(result.unmatchedFits == [8])
        #expect(result.unmatchedReference.map(\.index) == [8])
        // Two units nearer it goes round the centre and is on the circle.
        fits[8] = Sheet.ring(0.5, at: DXF.Point(centre.x + 1 * Self.step, centre.y))
        let near = try Sheet.compare(fits, entities)
        #expect(near.matches.contains { $0.fit == 8 && $0.reference == 8 && $0.followsLayout })
    }

    @Test("on a finer grid two and a half units are under the tolerance and nothing is asked")
    func finerGrid() throws {
        // At 300 to the inch the units are asked. The same sheet at 1200: 2.5 units are
        // 0.053 mm.
        #expect(try Self.outerOnItsOwn(offset: 1.3))
        let fine = 25.4 / 1200
        #expect(PDF.DeviceLayout.farthestUnits * fine < PDF.onCircleTolerance)
        var fits: [PDF.ArcFit] = []
        var entities: [DXF.Entity] = []
        for (place, pair) in [(2.5, 3.69), (4.5, 5.91), (10.5, 11.82), (20.5, 21.6)].enumerated() {
            let centre = DXF.Point(Along.centre.x + 10 * Double(place), Along.centre.y)
            fits.append(Sheet.ring(pair.0, at: centre, step: fine))
            entities.append(Sheet.circle(pair.1, at: centre, step: fine))
        }
        // A ring of 19.5 units 8 units (0.17 mm) off the centre of its circle of 20.68 is
        // within the tolerance (9.18 units, 0.194 mm, at the farthest), and stays matched
        // though it is over 2.5 units away.
        let symbol = DXF.Point(Along.centre.x, Along.centre.y + 30)
        fits.append(Sheet.ring(19.5, at: DXF.Point(symbol.x + 8 * fine, symbol.y), step: fine))
        entities.append(Sheet.circle(20.68, at: symbol, step: fine))
        let result = try Sheet.compare(fits, entities, step: fine)
        try #require(result.layout != nil)
        let ring = try #require(result.matches.first { $0.fit == 4 })
        #expect(ring.reference == 4 && ring.followsLayout)
    }
}
