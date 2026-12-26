import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Two fits that `PDF.compareArcs` gave one stretch of one reference, where the reference has
/// another arc or circle for one of them that no fit has (issue 127), on fits and references
/// written by hand.
@Suite("Arcs parted from a shared reference")
struct ArcPartingTests {
    typealias Quality = ArcMatchQualityTests
    typealias Along = ArcAlongTests

    /// A fit of 2 mm about the reference's centre, so that its own angles are those seen from
    /// there.
    static func fit(from start: Double, to end: Double) -> PDF.ArcFit {
        Quality.fit(at: Along.centre, radius: 2, from: start, to: end)
    }

    static func compare(_ fits: [PDF.ArcFit], _ entities: [DXF.Entity]) throws -> PDF.ArcComparison
    {
        PDF.compareArcs(
            try Quality.fitted(fits), with: DXF.Drawing(entities: entities),
            placedBy: Quality.onPaper)
    }

    /// The reference of each fit, in the order of the fits.
    static func references(_ result: PDF.ArcComparison) -> [Int] {
        result.matches.sorted { $0.fit < $1.fit }.map(\.reference)
    }

    /// An arc of 150 degrees, and a quarter of it drawn again under it.
    static let whole = fit(from: 330, to: 120)
    static let piece = fit(from: 0, to: 90)
    /// The reference of the first, which has all of the second too, and an arc of 80 degrees
    /// under it whose ends are 0.17 mm from the second's, where the long arc's are 1.04 mm.
    static let long = Along.arc(2, from: 330, to: 120)
    static let short = Along.arc(2, from: 5, to: 85)

    @Test("of two fits on one arc, the one that another arc is free for is given it")
    func parted() throws {
        // Alone, the piece has the long arc: it lies along it for 0.35 mm more.
        let alone = try Self.compare([Self.piece], [Self.long, Self.short])
        #expect(Self.references(alone) == [0])
        // The orders of the fits and of the reference's file.
        for fits in [[Self.whole, Self.piece], [Self.piece, Self.whole]] {
            for (entities, places) in [
                ([Self.long, Self.short], [0, 1]), ([Self.short, Self.long], [1, 0]),
            ] {
                let result = try Self.compare(fits, entities)
                try #require(result.matches.count == 2)
                let expected = fits.map { $0.sweepDeg > 100 ? places[0] : places[1] }
                #expect(Self.references(result) == expected)
                #expect(result.matches.allSatisfy { $0.sharing == 0 })
                #expect(result.unmatchedReference.isEmpty && result.unmatchedFits.isEmpty)
                let ends = result.matches.compactMap(\.endpointError).max() ?? 1
                #expect(ends < 0.18, "\(ends)")
            }
        }
    }

    @Test("two fits on one arc stay there where the reference has nothing else for either")
    func nothingElse() throws {
        for fits in [[Self.whole, Self.piece], [Self.piece, Self.whole]] {
            // No other arc.
            let one = try Self.compare(fits, [Self.long])
            #expect(Self.references(one) == [0, 0])
            #expect(one.matches.map(\.sharing) == [1, 1] && one.unmatchedFits.isEmpty)
            // The other arc has a fit of its own.
            let own = Self.fit(from: 5, to: 85)
            for (entities, places) in [
                ([Self.long, Self.short], [0, 1]), ([Self.short, Self.long], [1, 0]),
            ] {
                let taken = try Self.compare(fits + [own], entities)
                try #require(taken.matches.count == 3)
                #expect(Self.references(taken) == [places[0], places[0], places[1]])
                #expect(taken.unmatchedFits.isEmpty)
            }
        }
    }

    @Test(
        "a fit is not parted to an arc whose ends are farther from its own by more than the tolerance"
    )
    func notWorse() throws {
        // The piece on an arc from 357 to 93 degrees, 0.105 mm from its ends, with the whole
        // of that arc drawn over it; the arc that is free is 8 degrees short at each end,
        // 0.28 mm: 0.17 worse, over the tolerance. One 4.2 degrees short is 0.147 mm, 0.042
        // worse, and is taken.
        let under = Along.arc(2, from: 357, to: 93)
        let over = Self.fit(from: 357, to: 93)
        for (short, moves) in [(8.0, false), (4.2, true)] {
            let free = Along.arc(2, from: short, to: 90 - short)
            for (entities, places) in [([under, free], [0, 1]), ([free, under], [1, 0])] {
                let result = try Self.compare([over, Self.piece], entities)
                try #require(result.matches.count == 2)
                #expect(Self.references(result) == [places[0], places[moves ? 1 : 0]], "\(short)")
                #expect(result.matches.map(\.sharing) == (moves ? [0, 0] : [1, 1]), "\(short)")
            }
        }
        #expect(PDF.partingTolerance > 0.042 && PDF.partingTolerance < 0.17)
    }

    @Test("a stroke drawn twice where the reference has it once keeps both fits on the one arc")
    func drawnTwice() throws {
        for entities in [[Self.long, Self.short], [Self.short, Self.long]] {
            let long = entities[0].isArc(from: 330) ? 0 : 1
            // The whole arc twice: the short arc under it stays without a fit.
            let twice = try Self.compare([Self.whole, Self.whole], entities)
            #expect(Self.references(twice) == [long, long])
            #expect(twice.matches.map(\.sharing) == [1, 1])
            #expect(twice.unmatchedReference.map(\.index) == [1 - long])
        }
    }

    @Test("of two fitted circles on one circle, the one another circle is free for is given it")
    func circles() throws {
        // Circles of 1.000 and 1.012 mm about one centre; the reference has 1.000 and 1.030.
        // Each is nearest the first, and the second is 0.012 mm off it and 0.018 off the
        // other: 0.006 worse, where no end says more.
        let inner = Quality.fit(at: Along.centre, radius: 1)
        let outer = Quality.fit(at: Along.centre, radius: 1.012)
        func circle(_ radius: Double) -> DXF.Entity {
            .circle(center: Along.centre, radius: radius, layer: "0", color: 7)
        }
        let alone = try Self.compare([outer], [circle(1), circle(1.03)])
        #expect(Self.references(alone) == [0])
        for fits in [[inner, outer], [outer, inner]] {
            for (entities, places) in [
                ([circle(1), circle(1.03)], [0, 1]), ([circle(1.03), circle(1)], [1, 0]),
            ] {
                let result = try Self.compare(fits, entities)
                try #require(result.matches.count == 2)
                #expect(
                    Self.references(result) == fits.map { $0.radius == 1 ? places[0] : places[1] })
                #expect(result.matches.allSatisfy { $0.sharing == 0 })
                #expect(result.unmatchedReference.isEmpty)
            }
            // The same circle twice in the reference is no other circle: both stay, and share.
            let copies = try Self.compare(fits, [circle(1), circle(1)])
            #expect(Self.references(copies) == [0, 0])
            #expect(copies.matches.map(\.sharing) == [1, 1])
        }
    }
}

extension DXF.Entity {
    /// Whether this is an `ARC` that starts at `start` degrees.
    fileprivate func isArc(from start: Double) -> Bool {
        if case .arc(_, _, let first, _, _, _) = self { return first == start }
        return false
    }
}
