import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Which reference arc `PDF.compareArcs` pairs a fit with where the reference holds several arcs
/// of one circle, on PDFs and references written by hand.
@Suite("Arc pairing")
struct ArcPairingTests {
    typealias P = ArcShapes.P

    static let placement = ArcComparisonTests.placement

    /// A reference arc on the circle of `fit`, from `start` to `end` in degrees on the paper,
    /// its radius `offset` millimetres on the paper more than the fit's.
    static func arc(
        on fit: PDF.ArcFit, from start: Double, to end: Double, offset: Double = 0
    ) -> DXF.Entity {
        let turn = Self.placement.rotationDeg
        return .arc(
            center: ArcComparisonTests.reference(of: fit.center),
            radius: (fit.radius + offset) / Self.placement.scale,
            startDeg: start - turn, endDeg: end - turn, layer: "0", color: 7)
    }

    /// A reference circle on the circle of `fit`.
    static func circle(on fit: PDF.ArcFit) -> DXF.Entity {
        .circle(
            center: ArcComparisonTests.reference(of: fit.center),
            radius: fit.radius / Self.placement.scale, layer: "0", color: 7)
    }

    static func compare(_ fitted: PDF.FittedDrawing, _ entities: [DXF.Entity]) -> PDF.ArcComparison
    {
        PDF.compareArcs(fitted, with: DXF.Drawing(entities: entities), placedBy: Self.placement)
    }

    /// The length on the paper of `degrees` of the circle of `fit`, in millimetres.
    static func length(_ degrees: Double, on fit: PDF.ArcFit) -> Double {
        degrees * Double.pi / 180 * fit.radius
    }

    @Test("of two reference arcs of one circle, a fit on the second is paired with the second")
    func secondOfTwo() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The first arc ends a degree inside the fit and the second is the fit's own: before the
        // rule the first in the file was taken, and the end error was the first arc's length.
        let before = Self.arc(on: fit, from: fit.startDeg - 100, to: fit.startDeg + 1)
        let own = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg)
        for (entities, expected) in [([before, own], 1), ([own, before], 0)] {
            let result = Self.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            #expect(match.reference == expected)
            let ends = try #require(match.endpointError)
            #expect(ends < 0.01, "\(ends)")
            // The arc the fit does not stand for has no fit.
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
    }

    @Test("a fit that only touches the next arc of its circle keeps the arc it lies on")
    func touching() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // Two arcs that meet at the fit's end, as a reference draws a circle in pieces; the fit
        // stops 2 degrees short of the first one's start.
        let next = Self.arc(on: fit, from: fit.endDeg, to: fit.endDeg + 150)
        let own = Self.arc(on: fit, from: fit.startDeg - 2, to: fit.endDeg)
        let result = Self.compare(fitted, [next, own])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 1)
        let ends = try #require(match.endpointError)
        #expect(abs(ends - Self.length(2, on: fit)) < 0.02, "\(ends)")
    }

    @Test("a fit over two reference arcs is paired with the one it shares more of")
    func larger() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The fit's 90 degrees are 30 of the first arc and 59 of the second, with a degree
        // between the two: arcs that meet end to end are scored together (`ArcChainTests`).
        let short = Self.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 30)
        let long = Self.arc(on: fit, from: fit.startDeg + 31, to: fit.endDeg)
        let result = Self.compare(fitted, [short, long])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 1 && match.references == [1])
        let ends = try #require(match.endpointError)
        // The chord of the 31 degrees the second arc does not cover.
        let chord = 2 * fit.radius * sin(15.5 * Double.pi / 180)
        #expect(abs(ends - chord) < 0.02, "\(ends)")
    }

    /// A page with one arc of 40 degrees from 245, and its fit.
    static func short() throws -> PDF.FittedDrawing {
        let arc = ArcShapes.bezierArc(
            centre: P(300, 400), radius: 40, from: 245, sweep: 40, curves: 1)
        let page = try FittedDrawingTests.page(FittedDrawingTests.operators(arc) + " S")
        return page.fittedDrawing()
    }

    @Test("a fit mostly on a long arc is not given to a short neighbour it runs a little onto")
    func mostlyOnTheLongArc() throws {
        let fitted = try Self.short()
        try #require(fitted.fits.count == 1)
        let fit = fitted.fits[0]
        // 35 of the fit's 40 degrees are on an arc of 340, and 5 on an arc of 6 that follows
        // it. By the angles in both over the angles in either the short arc is the better
        // (5 of 41 against 35 of 345); by the length the fit has along each it is the long one.
        let long = Self.arc(on: fit, from: fit.endDeg - 345, to: fit.endDeg - 5)
        let neighbour = Self.arc(on: fit, from: fit.endDeg - 5, to: fit.endDeg + 1)
        for (entities, expected) in [([long, neighbour], 0), ([neighbour, long], 1)] {
            let result = Self.compare(fitted, entities)
            let match = try #require(result.matches.first)
            #expect(match.reference == expected)
            // The fit is a piece of the long arc, whose start is 305 degrees before its own:
            // the end error is that chord.
            let ends = try #require(match.endpointError)
            let chord = 2 * fit.radius * sin(152.5 * Double.pi / 180)
            #expect(abs(ends - chord) < 0.03, "\(ends)")
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
    }

    @Test("a fit mostly on a short arc is given to it, not to the long arc before it")
    func mostlyOnTheShortArc() throws {
        let fitted = try Self.short()
        try #require(fitted.fits.count == 1)
        let fit = fitted.fits[0]
        // The mirror: 35 degrees on an arc of 40, and 5 on the arc of 310 before it.
        let long = Self.arc(on: fit, from: fit.startDeg - 305, to: fit.startDeg + 5)
        let own = Self.arc(on: fit, from: fit.startDeg + 5, to: fit.endDeg + 5)
        for (entities, expected) in [([long, own], 1), ([own, long], 0)] {
            let result = Self.compare(fitted, entities)
            let match = try #require(result.matches.first)
            #expect(match.reference == expected)
            let ends = try #require(match.endpointError)
            #expect(abs(ends - Self.length(5, on: fit)) < 0.03, "\(ends)")
        }
    }

    @Test("an end that runs a little past its arc does not give the fit to a circle under it")
    func pastItsEnd() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The reference arc stops 0.1 degree (0.025 mm) short of the fit's end, so the circle
        // under it has a little more of the fit: within the noise of an end, the two have as
        // much, and the arc's angles are the fit's.
        let own = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg - 0.1)
        let result = Self.compare(fitted, [Self.circle(on: fit), own])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 1 && !match.referenceIsCircle)
    }

    @Test("of arcs that correspond alike, the first in the file is taken, not the nearest")
    func firstNotNearest() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The same arc twice, the first with a radius 0.0000005 mm larger: one circle still,
        // and the second is the nearer in centre and radius.
        let larger = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg, offset: 5e-7)
        let own = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg)
        let result = Self.compare(fitted, [larger, own])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 0)
        #expect(abs(abs(match.radiusError) - 5e-7) < 1e-7, "\(match.radiusError)")
        #expect(result.unmatchedReference.map(\.index) == [1])
    }

    @Test("arcs whose radii differ by what single precision leaves are of one circle")
    func oneCircle() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // An arc a degree longer than the fit at each end with a radius a little off, after
        // a longer arc of the fit's exact radius that the fit lies under whole: both have all
        // its length, and the longer is the nearer. At 0.00005 mm the two are one circle and
        // the fit has the shorter, whose angles are nearer its own; at 0.0005 they are two
        // circles, and the nearer is taken. A degree is 0.24 mm here, so neither arc has its
        // ends at the fit's, which would decide before the circle does (issue 122).
        let longer = Self.arc(on: fit, from: fit.startDeg - 50, to: fit.endDeg + 50)
        for (offset, expected) in [(5e-5, 1), (5e-4, 0)] {
            let own = Self.arc(
                on: fit, from: fit.startDeg - 1, to: fit.endDeg + 1, offset: offset)
            for (entities, index) in [([longer, own], expected), ([own, longer], 1 - expected)] {
                let result = Self.compare(fitted, entities)
                let match = try #require(result.matches.first { $0.fit == 1 })
                #expect(match.reference == index, "\(offset)")
            }
        }
    }

    @Test("a reference arc from 0 to 360 degrees is a whole turn")
    func wholeTurnArc() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // An `ARC` whose two angles are the same, written two ways, and a short arc that the
        // fit runs 10 degrees onto: the fit lies along the whole turn for all its length.
        let turn = Self.placement.rotationDeg
        for (start, end) in [(turn, turn + 360), (turn + 200, turn + 200)] {
            let whole = Self.arc(on: fit, from: start, to: end)
            let short = Self.arc(on: fit, from: fit.endDeg - 10, to: fit.endDeg + 20)
            let result = Self.compare(fitted, [short, whole])
            let match = try #require(result.matches.first { $0.fit == 1 })
            #expect(match.reference == 1 && !match.referenceIsCircle)
            // Alone, it is matched by an arc that does not hold its start angle.
            let alone = Self.compare(fitted, [whole])
            #expect(alone.matches.contains { $0.fit == 1 })
            #expect(alone.unmatchedReference.isEmpty)
        }
        #expect(PDF.ArcSpan(from: 0, to: 360).sweep == 360)
        #expect(PDF.ArcSpan(from: 90, to: 90 + 1e-12).sweep == 360)
        #expect(PDF.ArcSpan(from: 90, to: 90.001).sweep < 0.0011)
    }

    @Test("of two reference arcs that correspond alike, the first in the file is taken")
    func ties() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // The same arc twice: the first in the file.
        let own = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg)
        let twice = Self.compare(fitted, [own, own])
        #expect(twice.matches.first { $0.fit == 1 }?.reference == 0)
        #expect(twice.unmatchedReference.map(\.index) == [1])
    }

    @Test("a circle is paired with the reference circle, not with an arc of it")
    func circleOnCircle() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[0]
        let part = Self.arc(on: fit, from: 10, to: 200)
        let result = Self.compare(fitted, [part, Self.circle(on: fit)])
        let match = try #require(result.matches.first { $0.fit == 0 })
        #expect(match.reference == 1 && match.referenceIsCircle && match.endpointError == nil)
    }

    @Test("an arc is paired with the reference arc it lies on, not with a circle under it")
    func arcOnArc() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        let own = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg)
        let result = Self.compare(fitted, [Self.circle(on: fit), own])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 1 && !match.referenceIsCircle)
        // With only a sliver of an arc on the circle, the circle is what the fit stands for.
        let sliver = Self.arc(on: fit, from: fit.endDeg - 5, to: fit.endDeg + 100)
        let under = Self.compare(fitted, [sliver, Self.circle(on: fit)])
        #expect(under.matches.first { $0.fit == 1 }?.reference == 1)
    }

    @Test("the length a fit lies along an arc is asked before which circle is nearest")
    func lengthBeforeNearestCircle() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // A concentric arc 0.15 mm larger has the fit's own angles; the arc of the fit's own
        // circle covers half of them. The nearer circle was taken whatever its angles (issue
        // 110); the fit has the arc it lies along, in either order of the file.
        let concentric = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg, offset: 0.15)
        let half = Self.arc(on: fit, from: fit.startDeg + 45, to: fit.endDeg + 45)
        for (entities, expected) in [([concentric, half], 0), ([half, concentric], 1)] {
            let result = Self.compare(fitted, entities)
            let match = try #require(result.matches.first { $0.fit == 1 })
            #expect(match.reference == expected)
            #expect(abs(match.radiusError + 0.15) < 0.01)
        }
        // 0.3 mm larger, the fit is not on the concentric arc's circle, and has the half.
        let off = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg, offset: 0.3)
        let result = Self.compare(fitted, [off, half])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 1 && abs(match.radiusError) < 0.01)
    }

    @Test("two fits on one reference arc are both paired with it, each with its own end error")
    func twoFitsOnOneArc() throws {
        // Two arcs of one circle, 80 degrees each with 20 between them, on a reference arc
        // that runs through both.
        let centre = P(300, 400)
        var content = ""
        for start in [10.0, 110.0] {
            let arc = ArcShapes.bezierArc(
                centre: centre, radius: 40, from: start, sweep: 80, curves: 1)
            content += FittedDrawingTests.operators(arc) + " S "
        }
        let fitted = try FittedDrawingTests.page(content).fittedDrawing()
        try #require(fitted.fits.count == 2)
        let first = fitted.fits[0]
        let whole = Self.arc(on: first, from: first.startDeg, to: first.startDeg + 180)
        let result = Self.compare(fitted, [whole])
        #expect(result.matches.map(\.fit) == [0, 1])
        #expect(result.matches.map(\.reference) == [0, 0])
        #expect(result.unmatchedReference.isEmpty)
        // Each fit leaves 100 degrees of the reference arc uncovered, at one end.
        let chord = 2 * first.radius * sin(50 * Double.pi / 180)
        for match in result.matches {
            let ends = try #require(match.endpointError)
            #expect(abs(ends - chord) < 0.05, "\(ends)")
        }
    }

    @Test("the angles two spans share, across 0 degrees and at both ends of a long one")
    func spans() {
        typealias Span = PDF.ArcSpan
        let a = Span(from: 350, to: 20)
        #expect(a.start == 350 && a.sweep == 30)
        #expect(a.shared(with: Span(from: 10, to: 40)) == 10)
        #expect(Span(from: 10, to: 40).shared(with: a) == 10)
        #expect(a.shared(with: Span(from: 20, to: 90)) == 0)
        #expect(a.shared(with: Span(from: 100, to: 200)) == 0)
        #expect(a.shared(with: .whole) == 30 && Span.whole.shared(with: a) == 30)
        // An arc of 300 degrees and one of 120 across its gap share 30 at each end.
        let long = Span(from: 0, to: 300)
        let across = Span(from: 270, to: 30)
        #expect(long.shared(with: across) == 60 && across.shared(with: long) == 60)
        #expect(abs(long.correspondence(with: across) - 60.0 / 360) < 1e-12)
        #expect(a.correspondence(with: a) == 1)
        #expect(a.correspondence(with: Span(from: 20, to: 90)) == 0)
        #expect(Span.whole.correspondence(with: Span(from: 0, to: 90)) == 0.25)
        // An arc whose two angles are equal is a whole turn.
        let turn = Span(from: 45, to: 45)
        #expect(turn.sweep == 360 && turn.shared(with: a) == 30)
    }
}
