import Foundation
import Testing

@testable import OCCTSwiftPDF

/// How `PDF.compareArcs` scores a fit where the reference draws one arc as several laid end to
/// end (issue 91), on PDFs and references written by hand.
@Suite("Arc chains")
struct ArcChainTests {
    typealias Pairing = ArcPairingTests

    /// The chord of `degrees` of the circle of `fit`, in millimetres on the paper.
    static func chord(_ degrees: Double, on fit: PDF.ArcFit) -> Double {
        2 * fit.radius * sin(degrees / 2 * Double.pi / 180)
    }

    /// Every order of `items`.
    static func orders<T>(_ items: [T]) -> [[T]] {
        guard items.count > 1 else { return [items] }
        var found: [[T]] = []
        for position in items.indices {
            var rest = items
            let first = rest.remove(at: position)
            found += orders(rest).map { [first] + $0 }
        }
        return found
    }

    @Test("two reference arcs that meet end to end under one fit are scored as one arc")
    func endToEnd() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The fit's 90 degrees are an arc of 30 and an arc of 60 in the reference: paired with
        // either alone, its end error is the chord of the other (7.3 or 14.1 mm).
        let short = Pairing.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 30)
        let long = Pairing.arc(on: fit, from: fit.startDeg + 30, to: fit.endDeg)
        for (entities, shortAt) in [([short, long], 0), ([long, short], 1)] {
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            let ends = try #require(match.endpointError)
            #expect(ends < 0.01, "\(ends)")
            // Counterclockwise: the short one first, wherever it is in the file. The radius
            // and centre errors are against the one the fit lies along for the most.
            #expect(match.references == [shortAt, 1 - shortAt])
            #expect(match.reference == 1 - shortAt)
            #expect(!match.referenceIsCircle)
            #expect(result.unmatchedReference.isEmpty)
        }
    }

    @Test("two reference arcs of one circle with a gap between them stay two")
    func gap() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        let short = Pairing.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 30)
        // A degree of this circle is 0.25 mm; 0.01 of a degree is 0.0025 mm, over the 0.001
        // that two ends may be apart, and 0.001 of a degree is under it.
        for (gap, joined) in [(1.0, false), (0.01, false), (0.001, true)] {
            let long = Pairing.arc(on: fit, from: fit.startDeg + 30 + gap, to: fit.endDeg)
            for (entities, longAt) in [([short, long], 1), ([long, short], 0)] {
                let result = Pairing.compare(fitted, entities)
                let match = try #require(result.matches.first { $0.fit == 1 })
                let ends = try #require(match.endpointError)
                if joined {
                    #expect(match.references.count == 2, "\(gap)")
                    #expect(ends < 0.01, "\(gap): \(ends)")
                    #expect(result.unmatchedReference.isEmpty)
                } else {
                    // The fit has the longer arc, and the shorter has no fit.
                    #expect(match.references == [longAt], "\(gap)")
                    #expect(match.reference == longAt)
                    #expect(abs(ends - Self.chord(30 + gap, on: fit)) < 0.02, "\(gap): \(ends)")
                    #expect(result.unmatchedReference.map(\.index) == [1 - longAt])
                }
            }
        }
    }

    @Test("three reference arcs end to end under one fit, in every order of the file")
    func threePieces() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        let cuts = [0.0, 20, 50, 90]
        var seen = Set<String>()
        for order in Self.orders([0, 1, 2]) {
            let entities = order.map {
                Pairing.arc(on: fit, from: fit.startDeg + cuts[$0], to: fit.startDeg + cuts[$0 + 1])
            }
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            let ends = try #require(match.endpointError)
            #expect(ends < 0.01, "\(order): \(ends)")
            // The pieces in order along the circle, as positions in this file.
            let along = try [0, 1, 2].map { piece in try #require(order.firstIndex(of: piece)) }
            #expect(match.references == along, "\(order)")
            // The piece of 40 degrees is the one the fit lies along for the most.
            #expect(match.reference == along[2])
            #expect(result.unmatchedReference.isEmpty)
            seen.insert(String(format: "%.9f %.9f", ends, match.radiusError))
        }
        // The score does not depend on the order of the file.
        #expect(seen.count == 1, "\(seen)")
    }

    @Test("reference arcs that together close a circle match a fitted circle in shape")
    func closing() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[0]
        try #require(fit.shape == .circle)
        let cuts = [10.0, 100, 250, 370]
        for order in Self.orders([0, 1, 2]) {
            let entities = order.map { Pairing.arc(on: fit, from: cuts[$0], to: cuts[$0 + 1]) }
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 0 })
            #expect(match.referenceIsCircle && match.endpointError == nil, "\(order)")
            #expect(match.references.count == 3 && Set(match.references) == [0, 1, 2])
            // A closed run starts at the first of its arcs in the file.
            #expect(match.references.first == 0)
            #expect(result.unmatchedReference.isEmpty)
        }
        // Two of the three: an arc of 240 degrees, not a circle.
        let open = Pairing.compare(
            fitted,
            [
                Pairing.arc(on: fit, from: cuts[0], to: cuts[1]),
                Pairing.arc(on: fit, from: cuts[1], to: cuts[2]),
            ])
        let match = try #require(open.matches.first { $0.fit == 0 })
        #expect(!match.referenceIsCircle && match.references == [0, 1])
    }

    @Test("an arc on one piece of a circle drawn in pieces is scored against that piece")
    func onePieceOfACircle() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // A circle in four quarters, one of them the fit's own.
        let entities = (0..<4).map {
            Pairing.arc(
                on: fit, from: fit.startDeg + Double($0) * 90,
                to: fit.startDeg + Double($0 + 1) * 90)
        }
        let result = Pairing.compare(fitted, entities)
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.references == [0] && !match.referenceIsCircle)
        let ends = try #require(match.endpointError)
        #expect(ends < 0.01, "\(ends)")
        #expect(result.unmatchedReference.map(\.index) == [1, 2, 3])
    }

    @Test("a neighbour is taken with the fit's arc where the fit covers more than half of it")
    func halfCovered() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        let own = Pairing.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 60)
        // The fit runs 30 degrees onto the next arc: 40 per cent of an arc of 75, which is
        // left, and 60 per cent of an arc of 50, which is taken. The end error is the distance
        // to the nearer end of that arc either way.
        for (sweep, pieces, left) in [(75.0, 1, 30.0), (50.0, 2, 20.0)] {
            let next = Pairing.arc(on: fit, from: fit.startDeg + 60, to: fit.startDeg + 60 + sweep)
            for entities in [[own, next], [next, own]] {
                let result = Pairing.compare(fitted, entities)
                let match = try #require(result.matches.first { $0.fit == 1 })
                #expect(match.references.count == pieces, "\(sweep)")
                let ends = try #require(match.endpointError)
                #expect(abs(ends - Self.chord(left, on: fit)) < 0.02, "\(sweep): \(ends)")
                #expect(result.unmatchedReference.count == 2 - pieces)
            }
        }
    }

    @Test("where three reference arcs meet at a point none is joined")
    func threeAtAPoint() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The second arc is in the file twice, so which of the two follows the first is not
        // given by the geometry.
        let short = Pairing.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 30)
        let long = Pairing.arc(on: fit, from: fit.startDeg + 30, to: fit.endDeg)
        for entities in Self.orders([short, long, long]) {
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            #expect(match.references.count == 1)
            let ends = try #require(match.endpointError)
            #expect(abs(ends - Self.chord(30, on: fit)) < 0.02, "\(ends)")
            #expect(result.unmatchedReference.count == 2)
        }
    }

    @Test("arcs end to end that the fit covers are taken before a circle under them")
    func overACircle() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        let first = Pairing.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 45)
        let second = Pairing.arc(on: fit, from: fit.startDeg + 45, to: fit.endDeg)
        let result = Pairing.compare(fitted, [Pairing.circle(on: fit), second, first])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.references == [2, 1] && !match.referenceIsCircle)
        let ends = try #require(match.endpointError)
        #expect(ends < 0.01, "\(ends)")
        #expect(result.unmatchedReference.map(\.index) == [0])
    }

    /// An arc of `ArcChains` on the unit circle about the origin, moved by `offset`.
    static func link(_ start: Double, _ end: Double, offset: Double = 0) -> PDF.ArcChains.Arc {
        PDF.ArcChains.Arc(
            centre: .init(offset, 0), radius: 10, span: PDF.ArcSpan(from: start, to: end))
    }

    @Test("which arcs follow which, and the run a fit covers")
    func chains() throws {
        typealias Span = PDF.ArcSpan
        // 0 to 90 and 90 to 200 meet; 201 to 300 starts 0.17 mm on; the arc after it is of
        // another circle, its centre 0.0005 mm away; a whole turn is in no chain.
        let chains = PDF.ArcChains([
            Self.link(90, 200), Self.link(0, 90), Self.link(201, 300),
            Self.link(300, 350, offset: 0.0005), Self.link(200, 200),
        ])
        #expect(chains.next == [nil, 0, nil, nil, nil])
        #expect(chains.previous == [1, nil, nil, nil, nil])
        let both = try #require(chains.run(holding: 0, under: Span(from: 0, to: 200)))
        #expect(both.arcs == [1, 0] && !both.closed)
        #expect(both.span.start == 0 && abs(both.span.sweep - 200) < 1e-9)
        #expect(chains.run(holding: 1, under: Span(from: 0, to: 200)) == both)
        // Under half of the first arc: the second alone, and no run from the first.
        let second = try #require(chains.run(holding: 0, under: Span(from: 50, to: 200)))
        #expect(second.arcs == [0])
        #expect(chains.run(holding: 1, under: Span(from: 50, to: 200)) == nil)
        #expect(chains.run(holding: 2, under: Span(from: 0, to: 200)) == nil)

        // Three that close, asked from each: the same run, from the least position.
        let ring = PDF.ArcChains([Self.link(240, 360), Self.link(0, 100), Self.link(100, 240)])
        #expect(ring.next == [1, 2, 0])
        for position in 0..<3 {
            let run = try #require(ring.run(holding: position, under: .whole))
            #expect(run.arcs == [0, 1, 2] && run.closed && run.span == .whole)
        }
        // An arc of 290 degrees covers two of them and under half of the third.
        let part = try #require(ring.run(holding: 1, under: Span(from: 0, to: 290)))
        #expect(part.arcs == [1, 2] && !part.closed)
        #expect(part.span.start == 0 && abs(part.span.sweep - 240) < 1e-9)
        // Nothing to join in none.
        #expect(PDF.ArcChains([]).next.isEmpty)
    }
}
