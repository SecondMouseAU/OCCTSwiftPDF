import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Which reference `PDF.compareArcs` pairs a fit with where the fit is on two circles of the
/// reference within the noise (issue 110), on PDFs and references written by hand.
@Suite("Arc on two near circles")
struct ArcNearCirclesTests {
    static let placement = ArcComparisonTests.placement

    /// A reference arc about the fit's centre from `start` to `end` in degrees on the paper, its
    /// radius `offset` millimetres on the paper more than the fit's.
    static func arc(
        by fit: PDF.ArcFit, from start: Double, to end: Double, offset: Double
    ) -> DXF.Entity {
        ArcPairingTests.arc(on: fit, from: start, to: end, offset: offset)
    }

    /// The degrees that `length` millimetres on the paper are on the circle of `fit`.
    static func degrees(_ length: Double, on fit: PDF.ArcFit) -> Double {
        length / fit.radius * 180 / Double.pi
    }

    /// The fitted arc of the page, a quarter turn at a radius of 14 mm, and the page.
    static func quarter() throws -> (fitted: PDF.FittedDrawing, fit: PDF.ArcFit) {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let fit = fitted.fits[1]
        try #require(fit.shape == .arc && abs(fit.sweepDeg - 90) < 1 && fit.radius > 10)
        return (fitted, fit)
    }

    /// The match of the fit at `position` against `entities` in the order given.
    static func match(
        _ fitted: PDF.FittedDrawing, _ position: Int, _ entities: [DXF.Entity]
    ) throws -> (match: PDF.ArcMatch, result: PDF.ArcComparison) {
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: entities), placedBy: Self.placement)
        let match = try #require(result.matches.first { $0.fit == position })
        return (match, result)
    }

    @Test("a fit has its own arc on the further of two circles, not an arc elsewhere on the nearer")
    func arcElsewhereOnTheNearer() throws {
        let (fitted, fit) = try Self.quarter()
        // The nearer circle, 0.02 mm out, holds an arc on the other side that runs a degree
        // into the fit; the fit's own arc is on a circle 0.1 mm out. The nearest circle was
        // taken whatever its angles, and the end error was the length of the fit.
        let elsewhere = Self.arc(
            by: fit, from: fit.startDeg - 100, to: fit.startDeg + 1, offset: 0.02)
        let own = Self.arc(by: fit, from: fit.startDeg, to: fit.endDeg, offset: 0.1)
        for (entities, expected) in [([elsewhere, own], 1), ([own, elsewhere], 0)] {
            let (match, result) = try Self.match(fitted, 1, entities)
            #expect(match.reference == expected)
            #expect(abs(match.radiusError + 0.1) < 0.01, "\(match.radiusError)")
            let ends = try #require(match.endpointError)
            #expect(ends < 0.11, "\(ends)")
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
    }

    @Test("a fit has arcs laid end to end on the further circle as one, before the nearer's arc")
    func piecesOnTheFurther() throws {
        let (fitted, fit) = try Self.quarter()
        let elsewhere = Self.arc(
            by: fit, from: fit.startDeg - 100, to: fit.startDeg + 1, offset: 0.02)
        let middle = fit.startDeg + 40
        let first = Self.arc(by: fit, from: fit.startDeg, to: middle, offset: 0.1)
        let second = Self.arc(by: fit, from: middle, to: fit.endDeg, offset: 0.1)
        // In order along the circle, whatever the order of the file; the errors are against
        // the longer of the two, the second.
        for (entities, pieces) in [
            ([elsewhere, first, second], [1, 2]), ([second, elsewhere, first], [2, 0]),
        ] {
            let (match, result) = try Self.match(fitted, 1, entities)
            #expect(match.references == pieces)
            #expect(match.reference == pieces[1])
            let ends = try #require(match.endpointError)
            #expect(ends < 0.11, "\(ends)")
            #expect(result.unmatchedReference.count == 1)
        }
    }

    @Test("a fit keeps its own arc where one of a near circle lies along as much of it")
    func tieInLength() throws {
        let (fitted, fit) = try Self.quarter()
        // The fit runs 0.04 mm past each end of its own arc, which is the noise of an end, and
        // lies whole under a longer arc, and under a circle, 0.1 mm out: they have 0.08 mm
        // more of it, within the 0.1 mm that counts as the same, so the nearer circle decides.
        let past = Self.degrees(0.04, on: fit)
        let own = Self.arc(
            by: fit, from: fit.startDeg + past, to: fit.endDeg - past, offset: 0.01)
        let longer = Self.arc(by: fit, from: fit.startDeg - 20, to: fit.endDeg + 20, offset: 0.1)
        let circle = ArcOnCircleTests.circle(by: fit, offset: 0.1)
        for other in [longer, circle] {
            for (entities, expected) in [([other, own], 1), ([own, other], 0)] {
                let (match, result) = try Self.match(fitted, 1, entities)
                #expect(match.reference == expected)
                #expect(!match.referenceIsCircle)
                let ends = try #require(match.endpointError)
                #expect(ends > 0.03 && ends < 0.06, "\(ends)")
                #expect(result.unmatchedReference.map(\.index) == [1 - expected])
            }
        }
        // Past the 0.1 mm the fit is no longer taken to lie along its neighbour as much: it
        // runs 0.3 mm past each end of the nearer arc, and has the longer one.
        let far = Self.degrees(0.3, on: fit)
        let short = Self.arc(by: fit, from: fit.startDeg + far, to: fit.endDeg - far, offset: 0.01)
        for (entities, expected) in [([longer, short], 0), ([short, longer], 1)] {
            let (match, _) = try Self.match(fitted, 1, entities)
            #expect(match.reference == expected)
        }
    }

    @Test("a fitted circle has the nearer of two circles about its centre, larger or smaller")
    func concentricCircles() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let fit = fitted.fits[0]
        try #require(fit.shape == .circle && fit.radius > 10)
        // All of the fit lies along either circle, so its length says nothing and the centre
        // and radius decide. The length is the fit's: counted on the reference's radius the
        // larger circle would have 2 pi times 0.2 mm more and be taken both times.
        for (near, far) in [(0.05, -0.15), (-0.05, 0.15)] {
            let nearer = ArcOnCircleTests.circle(by: fit, offset: near)
            let further = ArcOnCircleTests.circle(by: fit, offset: far)
            for (entities, expected) in [([further, nearer], 1), ([nearer, further], 0)] {
                let (match, result) = try Self.match(fitted, 0, entities)
                #expect(match.reference == expected, "\(near)")
                #expect(match.referenceIsCircle && match.endpointError == nil)
                #expect(abs(match.radiusError + near) < 0.01, "\(match.radiusError)")
                #expect(result.unmatchedReference.map(\.index) == [1 - expected])
            }
        }
    }

    @Test("a fitted circle has a circle of the reference before an arc of a nearer one")
    func circleBeforeAnArc() throws {
        let fitted = try ArcComparisonTests.fitted()
        try #require(fitted.fits.count == 3)
        let fit = fitted.fits[0]
        try #require(fit.shape == .circle && fit.radius > 10)
        let half = ArcPairingTests.arc(on: fit, from: 10, to: 190, offset: 0.02)
        let whole = ArcOnCircleTests.circle(by: fit, offset: 0.1)
        for (entities, expected) in [([half, whole], 1), ([whole, half], 0)] {
            let (match, _) = try Self.match(fitted, 0, entities)
            #expect(match.reference == expected)
            #expect(match.referenceIsCircle)
        }
    }

    @Test("a fit shorter than the 0.1 mm still has the nearer circle, whatever its angles")
    func shorterThanTheWindow() throws {
        // A quarter turn at 0.053 mm, 0.083 mm long. This states a limit and no wish: every
        // reference the fit touches lies along it within 0.1 mm of the most, so the length
        // tells nothing and the nearer circle is taken, as before issue 110. A window that
        // is a share of the fit was measured and makes the pairing worse on the real sheets
        // (`okf/experiments/option-1-spike.md`, "A fit shorter than the 0.1 mm").
        let arc = ArcShapes.bezierArc(
            centre: ArcShapes.P(300, 400), radius: 0.15, from: 30, sweep: 90, curves: 2)
        let page = try FittedDrawingTests.page(FittedDrawingTests.operators(arc) + " S")
        let fitted = page.fittedDrawing()
        let fit = try #require(fitted.fits.first)
        try #require(fitted.fits.count == 1 && fit.shape == .arc && abs(fit.sweepDeg - 90) < 1)
        try #require(fit.radius * Double.pi / 2 < 0.1)
        let elsewhere = Self.arc(
            by: fit, from: fit.startDeg - 100, to: fit.startDeg + 1, offset: 0.005)
        let own = Self.arc(by: fit, from: fit.startDeg, to: fit.endDeg, offset: 0.015)
        for (entities, expected) in [([elsewhere, own], 0), ([own, elsewhere], 1)] {
            let (match, result) = try Self.match(fitted, 0, entities)
            #expect(match.reference == expected)
            #expect(abs(match.radiusError + 0.005) < 0.001, "\(match.radiusError)")
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
        // Alone, its own arc is what it has.
        let (match, _) = try Self.match(fitted, 0, [own])
        let ends = try #require(match.endpointError)
        #expect(ends < 0.02, "\(ends)")
    }
}
