import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Which reference arcs laid end to end `PDF.compareArcs` takes a fit to cover: asked from the
/// arcs' centre and not by the fit's own angles (issue 134), on fits and references written by
/// hand.
@Suite("Arcs laid end to end, covered as seen from their centre")
struct ArcChainCoverTests {
    typealias Quality = ArcMatchQualityTests
    typealias Along = ArcAlongTests
    typealias Own = ArcOwnEndsTests

    /// Two reference arcs of 25 degrees laid end to end on a circle of 0.36 mm about `centre`,
    /// and a fit of 0.12 mm radius through the points of that circle at 221.6 and 249.4
    /// degrees: the second arc, read with a loose centre.
    ///
    /// The fit's own centre is 0.266 mm out towards its middle, so about it the fit runs from
    /// 189.4 to 281.6 degrees, which is all of both arcs. From the arcs' centre it is under
    /// 2.4 degrees of the first and all of the second.
    static func scene(
        at centre: DXF.Point
    ) -> (fit: PDF.ArcFit, first: DXF.Entity, second: DXF.Entity) {
        func arc(_ start: Double, _ end: Double) -> DXF.Entity {
            .arc(center: centre, radius: 0.36, startDeg: start, endDeg: end, layer: "0", color: 7)
        }
        let half: Double = 13.9 * Double.pi / 180
        let chord: Double = 0.36 * sin(half)
        let inward: Double = (0.12 * 0.12 - chord * chord).squareRoot()
        let own: Double = asin(chord / 0.12) * 180 / Double.pi
        let fit = Quality.fit(
            at: Own.out(0.36 * cos(half) - inward, at: 235.5, from: centre), radius: 0.12,
            from: 235.5 - own, to: 235.5 + own)
        return (fit, arc(199, 224), arc(224, 249))
    }

    static func compare(_ fits: [PDF.ArcFit], _ entities: [DXF.Entity]) throws -> PDF.ArcComparison
    {
        PDF.compareArcs(
            try Quality.fitted(fits), with: DXF.Drawing(entities: entities),
            placedBy: Quality.onPaper)
    }

    @Test("a fit with a loose centre has the one arc it is on, not that and the arc before it")
    func looseCentre() throws {
        let (fit, first, second) = Self.scene(at: Along.centre)
        // What the test rests on: by its own angles the fit covers both arcs, and from
        // their centre it is on the second.
        let own = PDF.ArcSpan(from: fit.startDeg, to: fit.endDeg)
        #expect(own.shared(with: PDF.ArcSpan(from: 199, to: 224)) > 24.9)
        let seen = PDF.ArcStretch.span(
            of: fit, about: DXF.Point2(Along.centre.x, Along.centre.y))
        #expect(abs(seen.start - 221.6) < 0.1 && abs(seen.sweep - 27.8) < 0.1, "\(seen)")
        for (entities, expected) in [([first, second], 1), ([second, first], 0)] {
            let result = try Self.compare([fit], entities)
            try #require(result.matches.count == 1)
            let match = result.matches[0]
            #expect(match.references == [expected])
            let ends = try #require(match.endpointError)
            #expect(ends < 0.02, "\(ends)")
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
    }

    @Test("each such fit has its one arc, in every order of the fits and of the file")
    func everyOrder() throws {
        let scenes = (0..<3).map {
            Self.scene(at: DXF.Point(Along.centre.x + 3 * Double($0), Along.centre.y))
        }
        // A fit about the centre of two more arcs that covers both, which stays on both.
        let far = DXF.Point(Along.centre.x, Along.centre.y + 10)
        let whole = Quality.fit(at: far, radius: 2, from: 10, to: 170)
        let halves: [DXF.Entity] = [
            .arc(center: far, radius: 2, startDeg: 10, endDeg: 90, layer: "0", color: 7),
            .arc(center: far, radius: 2, startDeg: 90, endDeg: 170, layer: "0", color: 7),
        ]
        let fits = scenes.map(\.fit) + [whole]
        let forward = scenes.flatMap { [$0.first, $0.second] } + halves
        let backward = Array(forward.reversed())
        let expected: [(entities: [DXF.Entity], references: [[Int]])] = [
            (forward, [[1], [3], [5], [6, 7]]), (backward, [[6], [4], [2], [1, 0]]),
        ]
        for order in ArcPartingTests.orders(fits.count) {
            for (entities, references) in expected {
                let result = try Self.compare(order.map { fits[$0] }, entities)
                try #require(result.matches.count == fits.count)
                for match in result.matches {
                    #expect(match.references == references[order[match.fit]], "\(order)")
                }
            }
        }
    }

    @Test("a fitted circle at the joint of two arcs has the arc it is on, not both")
    func circleAtAJoint() throws {
        // A circle of 0.05 mm on the circle of two quarter arcs of 0.4 mm that meet at 90
        // degrees, its centre at 87: from theirs it is seen from 79.8 to 94.2 degrees, 10.2
        // of them on the first arc. About its own centre a circle has every angle, and it
        // was given both arcs, whatever it covers of them.
        let dot = Quality.fit(at: Along.out(0.4, at: 87), radius: 0.05)
        let first = Along.arc(0.4, from: 0, to: 90)
        let second = Along.arc(0.4, from: 90, to: 180)
        for (entities, expected) in [([first, second], 0), ([second, first], 1)] {
            let result = try Self.compare([dot], entities)
            try #require(result.matches.count == 1)
            #expect(result.matches[0].references == [expected])
            #expect(!result.matches[0].referenceIsCircle)
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
        // A circle about their centre, and one 0.05 mm off it, covers two halves that close:
        // the reference's circle.
        let halves = [Along.arc(0.4, from: 0, to: 180), Along.arc(0.4, from: 180, to: 0)]
        for shift in [0.0, 0.05] {
            let ring = Quality.fit(at: Along.out(shift, at: 30), radius: 0.4)
            for entities in [halves, Array(halves.reversed())] {
                let result = try Self.compare([ring], entities)
                try #require(result.matches.count == 1)
                #expect(result.matches[0].references.sorted() == [0, 1], "\(shift)")
                #expect(result.matches[0].referenceIsCircle && result.unmatchedReference.isEmpty)
            }
        }
    }

    @Test("each arc of a chain is asked of the angles the fit is seen under from its centre")
    func askedOfEachArc() throws {
        typealias Span = PDF.ArcSpan
        let chains = PDF.ArcChains([ArcChainTests.link(0, 90), ArcChainTests.link(90, 200)])
        try #require(chains.chains.count == 1)
        // Under 60 degrees of the first and 70 of the second: both covered, one run.
        let both = chains.runs(of: 0) { _ in Span(from: 30, to: 160) }
        #expect(both.map(\.arcs) == [[0, 1]])
        // Seen under those angles from the first arc's centre and under 150 to 160 from
        // the second's: the second is not covered, and there is no run of two.
        let one = chains.runs(of: 0) {
            $0 == 0 ? Span(from: 30, to: 160) : Span(from: 150, to: 160)
        }
        #expect(one.isEmpty)
        // Exactly half of an arc is not more than half.
        #expect(!chains.covers(Span(from: 45, to: 100), 0))
        #expect(chains.covers(Span(from: 44, to: 100), 0))
    }
}
