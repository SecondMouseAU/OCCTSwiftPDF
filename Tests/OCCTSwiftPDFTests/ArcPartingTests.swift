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

    /// The reference of each of `fits` in `result`, which compared them in the order `order`
    /// (the fit at `order[i]` was given at `i`).
    static func references(_ result: PDF.ArcComparison, of order: [Int]) -> [Int: Int] {
        Dictionary(result.matches.map { (order[$0.fit], $0.reference) }) { first, _ in first }
    }

    /// Every order of `0..<count`.
    static func orders(_ count: Int) -> [[Int]] {
        guard count > 1 else { return [Array(0..<count)] }
        return orders(count - 1).flatMap { shorter in
            (0..<count).map { place in
                Array(shorter[..<place]) + [count - 1] + Array(shorter[place...])
            }
        }
    }

    static func circle(_ radius: Double) -> DXF.Entity {
        .circle(center: Along.centre, radius: radius, layer: "0", color: 7)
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
        let circle = Self.circle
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

    @Test("an arc that a parted fit leaves, and no other fit has, is without a fit")
    func leftWithout() throws {
        // A half turn that covers two quarter arcs of the reference laid end to end, and a
        // quarter turn on the first of them: the two share it. The reference has the half
        // turn too, 0.01 mm outside, and the half turn is given it. The second quarter arc
        // then has no fit.
        let half = Self.fit(from: 0, to: 180)
        let quarter = Self.fit(from: 0, to: 90)
        let entities = [
            Along.arc(2, from: 0, to: 90), Along.arc(2, from: 90, to: 180),
            Along.arc(2.01, from: 0, to: 180),
        ]
        let alone = try Self.compare([half], entities)
        #expect(alone.matches.map(\.references) == [[0, 1]])
        for fits in [[half, quarter], [quarter, half]] {
            for order in Self.orders(3) {
                let result = try Self.compare(fits, order.map { entities[$0] })
                try #require(result.matches.count == 2)
                let place = { (entity: Int) in order.firstIndex(of: entity) ?? -1 }
                #expect(
                    Self.references(result) == fits.map { place($0.sweepDeg > 100 ? 2 : 0) })
                #expect(result.unmatchedReference.map(\.index) == [place(1)], "\(order)")
                #expect(result.matches.allSatisfy { $0.sharing == 0 })
            }
        }
    }

    @Test("a copy of a circle that has a fit is not free for another fit")
    func copyOfATakenCircle() throws {
        // The circles of 1.000 and 1.012 mm of `circles`, where the reference draws its
        // circle of 1.03 mm twice and a fit of 1.03 mm has it: the second copy is that
        // circle again, and a fit given it would lie on the fit that has the first.
        let fits = [1.0, 1.012, 1.03].map { Quality.fit(at: Along.centre, radius: $0) }
        let entities = [Self.circle(1.03), Self.circle(1), Self.circle(1.03)]
        for order in Self.orders(3) {
            for drawn in Self.orders(3) {
                let result = try Self.compare(order.map { fits[$0] }, drawn.map { entities[$0] })
                try #require(result.matches.count == 3)
                let found = Self.references(result, of: order)
                #expect(found[0] == drawn.firstIndex(of: 1) && found[1] == found[0])
                #expect(found[2].map { drawn[$0] != 1 } == true)
                let sharing = Dictionary(
                    uniqueKeysWithValues: result.matches.map { (order[$0.fit], $0.sharing) })
                #expect(sharing == [0: 1, 1: 1, 2: 0], "\(order) \(drawn)")
            }
        }
    }

    @Test("two different fits on the two copies of an arc the reference draws twice share it")
    func onTwoCopies() throws {
        // The reference draws a quarter arc twice, the second time a thousandth of a degree
        // short at each end. A fit of the whole quarter corresponds best to the first, and
        // one that starts 10 degrees in and ends where the second ends to the second: they
        // are on two entities, and on one arc.
        let entities = [Along.arc(2, from: 0, to: 90), Along.arc(2, from: 0.001, to: 89.999)]
        let spans = [(0.0, 90.0), (0.001, 89.999)].map { PDF.ArcSpan(from: $0.0, to: $0.1) }
        #expect(PDF.copies(of: spans.map { (DXF.Point2(60, 80), 2, $0) }) == [2, 2])
        let fits = [Self.fit(from: 0, to: 90), Self.fit(from: 10, to: 89.999)]
        for order in Self.orders(2) {
            for drawn in Self.orders(2) {
                let result = try Self.compare(order.map { fits[$0] }, drawn.map { entities[$0] })
                try #require(result.matches.count == 2)
                let found = Self.references(result, of: order)
                #expect(found[0].map { drawn[$0] } == 0 && found[1].map { drawn[$0] } == 1)
                #expect(result.matches.map(\.sharing) == [1, 1], "\(order) \(drawn)")
            }
        }
    }

    @Test("a stroke drawn twice is not parted from its copy: both are given the free arc")
    func copiesTogether() throws {
        // The quarter drawn twice under the whole arc. Each copy shares the long arc with
        // the whole, and the short arc is free for both: they are given it together, and
        // share it as one stroke drawn twice does.
        for fits in [
            [Self.whole, Self.piece, Self.piece], [Self.piece, Self.whole, Self.piece],
            [Self.piece, Self.piece, Self.whole],
        ] {
            for (entities, places) in [
                ([Self.long, Self.short], [0, 1]), ([Self.short, Self.long], [1, 0]),
            ] {
                let result = try Self.compare(fits, entities)
                try #require(result.matches.count == 3)
                #expect(
                    Self.references(result) == fits.map { places[$0.sweepDeg > 100 ? 0 : 1] })
                let sharing = result.matches.sorted { $0.fit < $1.fit }.map(\.sharing)
                #expect(sharing == fits.map { $0.sweepDeg > 100 ? 0 : 1 })
                #expect(result.unmatchedReference.isEmpty)
            }
        }
    }

    @Test("of two pairs with one free circle between them, the fit that gets least worse has it")
    func leastWorseFirst() throws {
        // Circles of 1.000 and 1.012 mm on the reference's circle of 1.00 mm, and of 1.06
        // and 1.05 mm on its circle of 1.06 mm. Its circle of 1.03 mm is free: the fit of
        // 1.012 mm is 0.006 mm worse on it and the fit of 1.05 mm 0.010 mm, whichever pair
        // comes first among the fits and whichever circle in the file.
        let fits = [1.0, 1.012, 1.06, 1.05].map { Quality.fit(at: Along.centre, radius: $0) }
        let entities = [Self.circle(1), Self.circle(1.06), Self.circle(1.03)]
        for order in Self.orders(4) {
            for drawn in Self.orders(3) {
                let result = try Self.compare(order.map { fits[$0] }, drawn.map { entities[$0] })
                try #require(result.matches.count == 4)
                let found = Self.references(result, of: order).mapValues { drawn[$0] }
                #expect(found == [0: 0, 1: 2, 2: 1, 3: 1], "\(order) \(drawn)")
                let sharing = Dictionary(
                    uniqueKeysWithValues: result.matches.map { (order[$0.fit], $0.sharing) })
                #expect(sharing == [0: 0, 1: 0, 2: 1, 3: 1], "\(order) \(drawn)")
            }
        }
    }

    @Test("of two fits that get as much worse on one free circle, the same one has it in any order")
    func alike() throws {
        // Two quarter arcs of the reference opposite one another, each with a fit of its
        // own and a fit 0.012 mm outside it; a circle 0.03 mm outside is free, and is as
        // good for each of the two outer fits.
        let fits = [(0.0, 1.0), (0, 1.012), (180, 1), (180, 1.012)].map {
            Quality.fit(at: Along.centre, radius: $0.1, from: $0.0, to: $0.0 + 90)
        }
        let entities = [
            Along.arc(1, from: 0, to: 90), Along.arc(1, from: 180, to: 270), Self.circle(1.03),
        ]
        var seen = Set<[Int]>()
        for order in Self.orders(4) {
            for drawn in Self.orders(3) {
                let result = try Self.compare(order.map { fits[$0] }, drawn.map { entities[$0] })
                try #require(result.matches.count == 4)
                let found = Self.references(result, of: order).mapValues { drawn[$0] }
                #expect(found[0] == 0 && found[2] == 1)
                seen.insert((0..<4).map { found[$0] ?? -1 })
            }
        }
        // One of the two outer fits has the circle, and the same one every time.
        #expect(seen.count == 1, "\(seen)")
        #expect(seen.first.map { ($0[1] == 2) != ($0[3] == 2) } == true, "\(seen)")
    }
}

extension DXF.Entity {
    /// Whether this is an `ARC` that starts at `start` degrees.
    fileprivate func isArc(from start: Double) -> Bool {
        if case .arc(_, _, let first, _, _, _) = self { return first == start }
        return false
    }
}
