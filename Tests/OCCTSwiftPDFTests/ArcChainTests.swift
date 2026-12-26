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
        // Two arcs start where the first ends, one of 60 degrees and one of 30, so which of
        // the two follows the first is not given by the geometry.
        let short = Pairing.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 30)
        let long = Pairing.arc(on: fit, from: fit.startDeg + 30, to: fit.endDeg)
        let other = Pairing.arc(on: fit, from: fit.startDeg + 30, to: fit.startDeg + 60)
        for entities in Self.orders([short, long, other]) {
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            #expect(match.references.count == 1)
            let ends = try #require(match.endpointError)
            #expect(abs(ends - Self.chord(30, on: fit)) < 0.02, "\(ends)")
            #expect(result.unmatchedReference.count == 2)
        }
    }

    @Test("an arc drawn twice in the reference is one arc to the arcs it meets (issue 120)")
    func drawnTwice() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The second arc is in the file twice: three arcs meet where the first ends, and two
        // of them are one arc.
        let short = Pairing.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 30)
        let long = Pairing.arc(on: fit, from: fit.startDeg + 30, to: fit.endDeg)
        for order in Self.orders([0, 1, 2]) {
            let entities = order.map { $0 == 0 ? short : long }
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            let shortAt = try #require(order.firstIndex(of: 0))
            let longAt = try #require(order.firstIndex { $0 != 0 })
            // The short arc and the first of the two long ones in the file, counterclockwise.
            #expect(match.references == [shortAt, longAt], "\(order)")
            #expect(match.reference == longAt && !match.referenceIsCircle)
            let ends = try #require(match.endpointError)
            #expect(ends < 0.01, "\(order): \(ends)")
            // The second of the two has no fit, as an arc drawn twice that meets no other.
            #expect(result.unmatchedReference.map(\.index) == [3 - shortAt - longAt])
        }
        // The first arc twice as well, and each of them three times.
        for copies in [[2, 2], [3, 3], [1, 3]] {
            let entities =
                Array(repeating: long, count: copies[1]) + Array(repeating: short, count: copies[0])
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            #expect(match.references == [copies[1], 0], "\(copies)")
            let ends = try #require(match.endpointError)
            #expect(ends < 0.01, "\(copies): \(ends)")
        }
    }

    @Test("a circle in two halves with one half drawn twice is a circle (issue 120)")
    func halfDrawnTwice() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[0]
        try #require(fit.shape == .circle)
        let halves = [
            Pairing.arc(on: fit, from: 20, to: 200), Pairing.arc(on: fit, from: 200, to: 20),
        ]
        for order in Self.orders([0, 1, 2]) {
            // The half from 200 degrees is in the file twice.
            let entities = order.map { halves[min($0, 1)] }
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 0 })
            #expect(match.referenceIsCircle && match.endpointError == nil, "\(order)")
            let firstAt = try #require(order.firstIndex(of: 0))
            let secondAt = try #require(order.firstIndex { $0 != 0 })
            #expect(Set(match.references) == [firstAt, secondAt], "\(order)")
            #expect(match.references.count == 2)
            #expect(result.unmatchedReference.map(\.index) == [3 - firstAt - secondAt])

            let chains = PDF.ArcChains(
                order.map { $0 == 0 ? Self.link(20, 200) : Self.link(200, 20) })
            let members = [firstAt, secondAt].sorted()
            #expect(chains.chains == [PDF.ArcChains.Chain(arcs: members, closed: true)])
            var twin: [Int?] = [nil, nil, nil]
            twin[3 - firstAt - secondAt] = secondAt
            #expect(chains.twin == twin, "\(order)")
            let run = try #require(chains.run(holding: firstAt, under: .whole))
            #expect(run.closed && run.arcs == members)
        }
    }

    @Test("arcs of the same two ends that are not one arc are not taken as one")
    func notTwins() throws {
        // The two halves of a circle have the same two points for ends, the other way about;
        // an arc of another circle through the same two ends is another arc; and so is one
        // whose end is 0.0017 mm on, over what two ends may be apart.
        let halves = PDF.ArcChains([Self.link(0, 180), Self.link(180, 0)])
        #expect(halves.twin == [nil, nil])
        #expect(halves.chains == [PDF.ArcChains.Chain(arcs: [0, 1], closed: true)])
        let apart = PDF.ArcChains([Self.link(0, 90), Self.link(0, 90, offset: 0.0005)])
        #expect(apart.twin == [nil, nil])
        let longer = PDF.ArcChains([Self.link(0, 90), Self.link(0, 90.01)])
        #expect(longer.twin == [nil, nil])
        let same = PDF.ArcChains([Self.link(0, 90), Self.link(0, 90.001), Self.link(0, 90)])
        #expect(same.twin == [nil, 0, 0])
    }

    @Test("copies each within the tolerance of the next are one group, in every order")
    func copiesInARow() throws {
        // Three arcs from one start whose ends are 0.0008 mm apart in turn (0.0046 degrees at
        // 10 mm), so the first and the third are 0.0016 mm apart, over the 0.001 mm of a
        // copy, and each is a copy of the second. Then an arc that starts where the first
        // ends, 0.0016 mm short of where the third does.
        let ends = [90.0, 90.0046, 90.0092]
        for order in Self.orders([0, 1, 2, 3]) {
            let chains = PDF.ArcChains(
                order.map { $0 == 3 ? Self.link(90, 200) : Self.link(0, ends[$0]) })
            let copies = order.indices.filter { order[$0] != 3 }
            let after = try #require(order.firstIndex(of: 3))
            var twin: [Int?] = [nil, nil, nil, nil]
            for position in copies.dropFirst() { twin[position] = copies[0] }
            #expect(chains.twin == twin, "\(order)")
            // The first of the three in the file stands for them, and what follows any of
            // them follows it.
            #expect(chains.next[copies[0]] == after && chains.previous[after] == copies[0])
            #expect(
                chains.chains == [PDF.ArcChains.Chain(arcs: [copies[0], after], closed: false)],
                "\(order)")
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

    @Test("an arc that covers both halves of a circle in halves is an arc on a circle")
    func arcOnHalves() throws {
        // An arc of 200 degrees, and a reference circle in two halves.
        let arc = ArcShapes.bezierArc(
            centre: ArcShapes.P(300, 400), radius: 40, from: 20, sweep: 200, curves: 3)
        let fitted = try FittedDrawingTests.page(FittedDrawingTests.operators(arc) + " S")
            .fittedDrawing()
        let fit = try #require(fitted.fits.first)
        try #require(fitted.fits.count == 1 && fit.shape == .arc && abs(fit.sweepDeg - 200) < 1)
        // Cut at the middle of the fit and opposite: 100 degrees of each half, more than
        // half of both, so the fit covers every piece of a chain that closes. The reference is
        // its circle and the fit an arc on a circle: no end error, though 160 degrees are not
        // drawn, as an arc on a reference `CIRCLE` has none.
        let middle = fit.startDeg + 100
        let halves = [
            Pairing.arc(on: fit, from: middle, to: middle + 180),
            Pairing.arc(on: fit, from: middle + 180, to: middle + 360),
        ]
        let both = Pairing.compare(fitted, halves)
        let match = try #require(both.matches.first)
        #expect(match.referenceIsCircle && match.endpointError == nil)
        #expect(Set(match.references) == [0, 1] && both.unmatchedReference.isEmpty)
        let circle = Pairing.compare(fitted, [Pairing.circle(on: fit)])
        let whole = try #require(circle.matches.first)
        #expect(whole.referenceIsCircle && whole.endpointError == nil)
        // Cut 80 degrees on: the fit covers all of one half and 20 degrees of the other, so
        // it has the one, and what it runs past it is its end error.
        let turned = [
            Pairing.arc(on: fit, from: fit.startDeg + 20, to: fit.startDeg + 200),
            Pairing.arc(on: fit, from: fit.startDeg + 200, to: fit.startDeg + 380),
        ]
        let one = Pairing.compare(fitted, turned)
        let piece = try #require(one.matches.first)
        #expect(piece.references == [0] && !piece.referenceIsCircle)
        let ends = try #require(piece.endpointError)
        #expect(abs(ends - Self.chord(20, on: fit)) < 0.03, "\(ends)")
        #expect(one.unmatchedReference.map(\.index) == [1])
    }

    @Test("arcs shorter than two ends may be apart are in no chain, and close no circle")
    func shorterThanAJoint() throws {
        typealias Span = PDF.ArcSpan
        // Two arcs of 0.00001 degree at r 10 mm, 0.0000017 mm long: each ends within 0.001 mm
        // of where the other starts.
        let short = Self.link(10, 10.00001)
        let chains = PDF.ArcChains([short, short])
        #expect(chains.next == [nil, nil] && chains.chains.isEmpty)
        #expect(chains.run(holding: 0, under: Span(from: 5, to: 15)) == nil)
        // One of them after a long arc is not joined to it either.
        let after = PDF.ArcChains([Self.link(0, 10), short])
        #expect(after.next == [nil, nil])

        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        let tiny = Pairing.arc(on: fit, from: fit.startDeg + 10, to: fit.startDeg + 10.00001)
        let result = Pairing.compare(fitted, [tiny, tiny])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.references == [0] && !match.referenceIsCircle)
        #expect(match.endpointError != nil)
        #expect(result.unmatchedReference.map(\.index) == [1])
    }

    @Test("arcs end to end that pass a whole turn are no chain, in every order of the file")
    func pastATurn() throws {
        // Four arcs of 130 degrees, each starting where the one before ends: 520 degrees.
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[0]
        try #require(fit.shape == .circle)
        var seen = Set<String>()
        for order in Self.orders([0, 1, 2, 3]) {
            let chains = PDF.ArcChains(
                order.map { Self.link(Double($0) * 130, Double($0 + 1) * 130) })
            #expect(chains.next == [nil, nil, nil, nil], "\(order)")
            #expect(chains.chains.isEmpty)
            let entities = order.map {
                Pairing.arc(on: fit, from: Double($0) * 130, to: Double($0 + 1) * 130)
            }
            let result = Pairing.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 0 })
            // Each arc is on its own, and of four that the circle lies along alike the first
            // in the file is taken, as the pairing has it.
            #expect(match.references == [0] && !match.referenceIsCircle, "\(order)")
            #expect(match.endpointError == nil)
            #expect(result.unmatchedReference.map(\.index) == [1, 2, 3])
            seen.insert("\(match.references.count) \(match.referenceIsCircle)")
        }
        #expect(seen.count == 1)
        // Three of them, 390 degrees, are past a turn as well; two are a chain.
        let three = PDF.ArcChains([Self.link(0, 130), Self.link(130, 260), Self.link(260, 30)])
        #expect(three.chains.isEmpty)
        let two = PDF.ArcChains([Self.link(0, 130), Self.link(130, 260)])
        #expect(two.chains == [PDF.ArcChains.Chain(arcs: [0, 1], closed: false)])
        // Three of 240 degrees come back to their start after two turns: no chain.
        let twice = PDF.ArcChains([Self.link(0, 240), Self.link(240, 120), Self.link(120, 0)])
        #expect(twice.next == [nil, nil, nil] && twice.chains.isEmpty)
    }

    /// A reference of `count` arcs laid end to end along the arc of `fit`, in an order that is
    /// not the order along the circle.
    static func pieces(_ count: Int, under fit: PDF.ArcFit) -> DXF.Drawing {
        let step = fit.sweepDeg / Double(count)
        var entities: [DXF.Entity] = []
        // Every third, from each of the three starts, so no arc follows its neighbour.
        for start in 0..<3 {
            for piece in stride(from: start, to: count, by: 3) {
                entities.append(
                    Pairing.arc(
                        on: fit, from: fit.startDeg + Double(piece) * step,
                        to: fit.startDeg + Double(piece + 1) * step))
            }
        }
        return DXF.Drawing(entities: entities)
    }

    @Test(
        "an arc drawn as thousands of arcs end to end costs each fit the length of the chain",
        .timeLimit(CostGrowth.backstop))
    func costOfALongChain() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // 9,600 pieces of the fit's 22 mm are 0.0023 mm each, over the 0.001 mm under which
        // an arc is in no chain. Asking the run of each arc of the chain in turn, each walk
        // putting arcs in at the front, is the cube of the length: with that put back the
        // growth from 37 to 600 is already not linear.
        let (growth, results) = CostGrowth.measure(
            small: 600, large: 9_600, input: { Self.pieces($0, under: fit) },
            work: { PDF.compareArcs(fitted, with: $0, placedBy: Pairing.placement) })
        #expect(growth.isLinear, "\(growth)")
        for (result, count) in [(results.small, 600), (results.large, 9_600)] {
            let match = try #require(result?.matches.first { $0.fit == 1 })
            #expect(match.references.count == count)
            let ends = try #require(match.endpointError)
            #expect(ends < 0.01, "\(ends)")
            #expect(result?.unmatchedReference.isEmpty == true)
        }
    }

    /// An arc of `ArcChains` on the circle of radius 10 about the origin, moved by `offset`.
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
        // Under half of the first arc: no run of two, from either.
        #expect(chains.run(holding: 0, under: Span(from: 50, to: 200)) == nil)
        #expect(chains.run(holding: 1, under: Span(from: 50, to: 200)) == nil)
        #expect(chains.chains == [PDF.ArcChains.Chain(arcs: [1, 0], closed: false)])
        #expect(chains.chainOf == [0, 0, nil, nil, nil] && chains.placeOf == [1, 0, 0, 0, 0])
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
