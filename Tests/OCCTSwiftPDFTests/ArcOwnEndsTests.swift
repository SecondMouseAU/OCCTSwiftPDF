import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Which reference `PDF.compareArcs` pairs a fit with where one of the arcs it lies along has
/// its two ends at the fit's two ends (issue 122), on fits and references written by hand.
@Suite("Arc on the arc its ends are at")
struct ArcOwnEndsTests {
    typealias Quality = ArcMatchQualityTests
    typealias Along = ArcAlongTests

    /// The point `distance` from `centre` at `degrees`.
    static func out(_ distance: Double, at degrees: Double, from centre: DXF.Point) -> DXF.Point {
        let angle: Double = degrees * Double.pi / 180
        return DXF.Point(centre.x + distance * cos(angle), centre.y + distance * sin(angle))
    }

    /// A short fit with a loose centre, its own arc and an arc of a nearer circle.
    ///
    /// The fit is 57.5 degrees at 0.173 mm about `centre`, as a writer's end curve is read.
    /// Its own arc is 26 degrees of a circle of 0.375 mm that touches it in the middle and has
    /// its ends within 0.01 mm of the fit's: its centre is 0.202 mm from the fit's and its
    /// radius 0.202 mm more. The other arc is about the fit's own centre, 0.12 mm out, and has
    /// every angle of the fit: the nearer circle, with its ends 0.13 mm from the fit's.
    static func scene(
        at centre: DXF.Point
    ) -> (fit: PDF.ArcFit, own: DXF.Entity, nearer: DXF.Entity) {
        let middle = 269.15
        let fit = Quality.fit(at: centre, radius: 0.173, from: middle - 28.75, to: middle + 28.75)
        let own: DXF.Entity = .arc(
            center: out(0.202, at: middle - 180, from: centre), radius: 0.375,
            startDeg: middle - 13, endDeg: middle + 13, layer: "0", color: 7)
        let nearer: DXF.Entity = .arc(
            center: centre, radius: 0.293, startDeg: 230, endDeg: 310, layer: "0", color: 7)
        return (fit, own, nearer)
    }

    static func compare(_ fits: [PDF.ArcFit], _ entities: [DXF.Entity]) throws -> PDF.ArcComparison
    {
        PDF.compareArcs(
            try Quality.fitted(fits), with: DXF.Drawing(entities: entities),
            placedBy: Quality.onPaper)
    }

    @Test("a short fit has the arc its two ends are at, not an arc of a nearer circle")
    func ownArc() throws {
        let (fit, own, nearer) = Self.scene(at: Along.centre)
        // Alone, each has the fit: both are arcs it lies along, and the nearer is nearer.
        let onOwn = try #require(try Self.compare([fit], [own]).matches.first)
        let onNearer = try #require(try Self.compare([fit], [nearer]).matches.first)
        #expect(
            onOwn.centreError + abs(onOwn.radiusError)
                > onNearer.centreError + abs(onNearer.radiusError) + 0.2)
        let ownEnds = try #require(onOwn.endpointError)
        let nearerEnds = try #require(onNearer.endpointError)
        #expect(ownEnds < 0.02 && nearerEnds > 0.1, "\(ownEnds) \(nearerEnds)")
        for (entities, expected) in [([own, nearer], 0), ([nearer, own], 1)] {
            let result = try Self.compare([fit], entities)
            try #require(result.matches.count == 1)
            #expect(result.matches[0].reference == expected)
            let ends = try #require(result.matches[0].endpointError)
            #expect(ends < 0.02, "\(ends)")
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
    }

    @Test("each of several such fits has its own arc, in every order of the fits and the file")
    func everyOrder() throws {
        // Three of the scene 5 mm apart, and a long arc that is no part of any.
        let scenes = (0..<3).map {
            Self.scene(at: DXF.Point(Along.centre.x + 5 * Double($0), Along.centre.y))
        }
        let far = DXF.Point(Along.centre.x, Along.centre.y + 20)
        let long = Quality.fit(at: far, radius: 3, from: 10, to: 200)
        let longArc: DXF.Entity = .arc(
            center: far, radius: 3, startDeg: 10, endDeg: 200, layer: "0", color: 7)
        let fits = scenes.map(\.fit) + [long]
        // The file with each fit's own arc before the nearer one, and after it.
        let ownFirst = scenes.flatMap { [$0.own, $0.nearer] } + [longArc]
        let ownLast = [longArc] + scenes.flatMap { [$0.nearer, $0.own] }
        let expected: [(entities: [DXF.Entity], own: [Int])] = [
            (ownFirst, [0, 2, 4, 6]), (ownLast, [2, 4, 6, 0]),
        ]
        for order in ArcPartingTests.orders(fits.count) {
            for (entities, own) in expected {
                let result = try Self.compare(order.map { fits[$0] }, entities)
                try #require(result.matches.count == fits.count)
                let found = ArcPartingTests.references(result, of: order)
                for position in fits.indices {
                    #expect(found[position] == own[position], "\(order) fit \(position)")
                }
            }
        }
    }

    @Test("an arc fit has the arc its ends are at before a circle of the reference nearer it")
    func beforeACircle() throws {
        // 25 degrees at 1.69 mm, a reference circle about its centre 0.05 mm out, and its
        // own arc on a circle of 1.82 mm that touches it in the middle: 23.2 degrees there,
        // with the centre 0.13 mm away. All of the fit lies along the circle, and 0.05 mm
        // less of it along the arc by its own angles, which is as much.
        let centre = Along.centre
        let fit = Quality.fit(at: centre, radius: 1.69, from: 77.5, to: 102.5)
        let circle: DXF.Entity = .circle(center: centre, radius: 1.74, layer: "0", color: 7)
        let own: DXF.Entity = .arc(
            center: Self.out(0.13, at: 270, from: centre), radius: 1.82, startDeg: 78.4,
            endDeg: 101.6, layer: "0", color: 7)
        for (entities, expected) in [([circle, own], 1), ([own, circle], 0)] {
            let result = try Self.compare([fit], entities)
            try #require(result.matches.count == 1)
            let match = result.matches[0]
            #expect(match.reference == expected && !match.referenceIsCircle)
            let ends = try #require(match.endpointError)
            #expect(ends < 0.02, "\(ends)")
        }
        // With no arc at its ends the circle has it, as it had.
        let alone = try Self.compare([fit], [circle])
        #expect(alone.matches.first?.referenceIsCircle == true)
    }

    @Test("a piece of a long arc keeps it where a shorter arc beside it has nearer ends")
    func pieceOfALongArc() throws {
        // 100 degrees at 1 mm about the reference's centre: a piece of an arc of 200
        // degrees, whose ends are 0.8 mm and more from its own. An arc 0.1 mm out from 3 to
        // 97 degrees has its ends 0.12 mm from the fit's, which is nearer and not at them,
        // and 0.105 mm less of the fit: the long arc has it. An arc 0.005 mm out from 1 to
        // 99 degrees has its ends 0.018 mm from the fit's and the fit's points as near as
        // the long arc has them, within 0.01 mm: that one is the fit's own.
        let fit = Quality.fit(at: Along.centre, radius: 1, from: 0, to: 100)
        let long = Along.arc(1, from: 300, to: 140)
        let beside = Along.arc(1.1, from: 3, to: 97)
        let own = Along.arc(1.005, from: 1, to: 99)
        for (entities, expected) in [([long, beside], 0), ([beside, long], 1)] {
            let result = try Self.compare([fit], entities)
            #expect(result.matches.map(\.reference) == [expected])
            let ends = try #require(result.matches.first?.endpointError)
            #expect(ends > 0.6, "\(ends)")
        }
        for (entities, expected) in [([long, own], 1), ([own, long], 0)] {
            let result = try Self.compare([fit], entities)
            #expect(result.matches.map(\.reference) == [expected])
            let ends = try #require(result.matches.first?.endpointError)
            #expect(ends < 0.04, "\(ends)")
        }
    }

    @Test("a short piece of a long arc keeps it beside a tiny arc of another circle")
    func shortPieceBesideATinyArc() throws {
        // Pieces of 0.02 to 0.15 mm of an arc of 200 degrees at 1 mm, each exactly on it.
        // Beside each, on a circle 0.03 mm out, a tiny arc whose two ends are within 0.05 mm
        // of the piece's two ends: one of the piece's own angles, one of 0.005 mm at its
        // middle, and one that runs 0.02 mm past it at each end. Ends that near say
        // nothing of a piece no longer than the noise, and the piece's points are on the
        // long arc: it keeps it.
        let long = Along.arc(1, from: 300, to: 140)
        let perMillimetre: Double = 180 / Double.pi
        for length in [0.02, 0.04, 0.08, 0.15] {
            let sweep: Double = length * perMillimetre
            let fit = Quality.fit(at: Along.centre, radius: 1, from: 40, to: 40 + sweep)
            let middle: Double = 40 + sweep / 2
            var beside = [Along.arc(1.03, from: 40, to: 40 + sweep)]
            if length <= 0.08 {
                let tiny: Double = 0.0025 * perMillimetre
                beside.append(Along.arc(1.03, from: middle - tiny, to: middle + tiny))
            }
            if length <= 0.04 {
                let past: Double = 0.02 * perMillimetre
                beside.append(Along.arc(1.03, from: 40 - past, to: 40 + sweep + past))
            }
            for tiny in beside {
                // What the test rests on: alone, the tiny arc has the fit, with its ends
                // within the noise of the fit's.
                let alone = try #require(try Self.compare([fit], [tiny]).matches.first)
                let near = try #require(alone.endpointError)
                #expect(near <= PDF.endNoise, "\(length) \(near)")
                for (entities, expected) in [([long, tiny], 0), ([tiny, long], 1)] {
                    let result = try Self.compare([fit], entities)
                    #expect(result.matches.map(\.reference) == [expected], "\(length)")
                    #expect(result.matches.first?.radiusError == 0, "\(length)")
                }
            }
        }
    }

    @Test("an arc half the fit's length on its circle is not its own by its ends")
    func tinyArcOnTheSameCircle() throws {
        // A fit of 0.17 mm about a centre that is loose, as a short fit's is: its own arc is
        // on a circle of twice the radius that touches it, with ends 0.01 mm from its own.
        // An arc of that circle under half as long at the fit's middle has its ends
        // 0.046 mm from the fit's, within the noise, and is not the fit: with the fit's own
        // arc there, that one has it; without, the tiny arc is not taken for it by its
        // ends, and the choice is among all by the order as it was.
        let (fit, own, nearer) = Self.scene(at: Along.centre)
        let middle = 269.15
        let centre = Self.out(0.202, at: middle - 180, from: Along.centre)
        func arc(_ half: Double) -> DXF.Entity {
            .arc(
                center: centre, radius: 0.375, startDeg: middle - half, endDeg: middle + half,
                layer: "0", color: 7)
        }
        let tiny = arc(6)
        let alone = try #require(try Self.compare([fit], [tiny]).matches.first)
        let near = try #require(alone.endpointError)
        #expect(near <= PDF.endNoise && near > 0.04, "\(near)")
        for entities in [[tiny, own, nearer], [nearer, own, tiny]] {
            let result = try Self.compare([fit], entities)
            #expect(result.matches.map(\.reference) == [1])
        }
        for (entities, at) in [([tiny, arc(65), nearer], 0), ([nearer, arc(65), tiny], 2)] {
            let result = try Self.compare([fit], entities)
            try #require(result.matches.count == 1)
            #expect(result.matches[0].reference != at)
        }
    }

    @Test("an ARC of a whole turn is no arc with ends: the nearer circle has the fit")
    func wholeTurnArc() throws {
        // A fit of 358 degrees at 1 mm, whose two ends are 0.035 mm apart. A reference
        // `ARC` from 0 to 0 degrees, 0.005 mm off, is a whole turn whose two ends are one
        // point, within the noise of both of the fit's; the `CIRCLE` exactly under the
        // fit is the nearer circle and has it, as before the ends were asked.
        let fit = Quality.fit(at: Along.centre, radius: 1, from: 1, to: 359)
        let turn: DXF.Entity = .arc(
            center: DXF.Point(Along.centre.x + 0.005, Along.centre.y), radius: 1, startDeg: 0,
            endDeg: 0, layer: "0", color: 7)
        let circle: DXF.Entity = .circle(center: Along.centre, radius: 1, layer: "0", color: 7)
        let alone = try #require(try Self.compare([fit], [turn]).matches.first)
        if let ends = alone.endpointError { #expect(ends <= PDF.endNoise, "\(ends)") }
        for (entities, expected) in [([turn, circle], 1), ([circle, turn], 0)] {
            let result = try Self.compare([fit], entities)
            #expect(result.matches.map(\.reference) == [expected])
            #expect(result.matches.first?.referenceIsCircle == true)
        }
    }

    @Test("of two moves as much worse, the parting makes the one with the smaller end error")
    func partingByTheEnds() throws {
        // Two fits of 2 mm about one centre lie over one another on a reference circle 0.10
        // mm out, the nearest. The reference has two arcs laid end to end 0.14 mm out: the
        // first fit is the second of them, end to end, and the other fit covers both and
        // stops 17 degrees short of where they start. Either may leave the circle, each for
        // a place 0.04 mm farther off, and the two places have an arc in common.
        let first = ArcPartingTests.fit(from: 45, to: 80)
        let other = ArcPartingTests.fit(from: 27, to: 78)
        let circle = ArcPartingTests.circle(2.10)
        let low = Along.arc(2.14, from: 10, to: 45)
        let high = Along.arc(2.14, from: 45, to: 80)
        for fits in [[first, other], [other, first]] {
            for (entities, places) in [
                ([circle, low, high], [0, 1, 2]), ([high, low, circle], [2, 1, 0]),
            ] {
                let result = try Self.compare(fits, entities)
                try #require(result.matches.count == 2)
                for match in result.matches {
                    let isFirst = abs(fits[match.fit].startDeg - 45) < 1e-9
                    #expect(match.references == [isFirst ? places[2] : places[0]])
                    #expect(match.sharing == 0)
                }
                #expect(result.unmatchedReference.map(\.index) == [places[1]])
            }
        }
    }

    @Test("offers as much worse are taken by the end error, in every order of the stretches")
    func offersByTheEnds() throws {
        // Two fits on one reference, each with one free place, both 0.01 mm worse: the
        // place of the one whose ends are nearer is given, whichever comes first.
        func stretch(_ start: Double) -> PDF.ArcStretch {
            PDF.ArcStretch(
                of: ArcPartingTests.fit(from: start, to: start + 60), references: [0],
                about: DXF.Point2(Along.centre.x, Along.centre.y))
        }
        let pair = [stretch(10), stretch(20)]
        for order in [[0, 1], [1, 0]] {
            let stretches = order.map { pair[$0] }
            for (near, far) in [(0, 1), (1, 0)] {
                let moves = PDF.ArcParting.moves(stretches, taken: [0]) { place in
                    let fit = order[place]
                    return [
                        PDF.ArcParting.Place(
                            number: 1, groups: [5], worse: 0.01, ends: fit == near ? 0.06 : 0.3,
                            key: [1, 2, 3, 0, 60])
                    ]
                }
                try #require(moves.count == 1)
                #expect(order[moves[0].fit] == near, "\(order) \(near) \(far)")
            }
        }
    }
}
