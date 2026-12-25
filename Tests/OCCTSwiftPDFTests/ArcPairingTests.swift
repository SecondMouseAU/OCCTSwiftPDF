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
        // The fit's 90 degrees are 30 of the first arc and 60 of the second.
        let short = Self.arc(on: fit, from: fit.startDeg, to: fit.startDeg + 30)
        let long = Self.arc(on: fit, from: fit.startDeg + 30, to: fit.endDeg)
        let result = Self.compare(fitted, [short, long])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 1)
        let ends = try #require(match.endpointError)
        // The chord of the 30 degrees the second arc does not cover.
        let chord = 2 * fit.radius * sin(15 * Double.pi / 180)
        #expect(abs(ends - chord) < 0.02, "\(ends)")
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

    @Test("the nearest circle is still taken before the angles are looked at")
    func nearestCircleFirst() throws {
        let fitted = try ArcComparisonTests.fitted()
        let fit = fitted.fits[1]
        // A concentric arc 0.3 mm larger has the fit's own angles; the arc of the fit's own
        // circle covers half of them. They are not arcs of one circle, so the nearer is taken.
        let concentric = Self.arc(on: fit, from: fit.startDeg, to: fit.endDeg, offset: 0.3)
        let half = Self.arc(on: fit, from: fit.startDeg + 45, to: fit.endDeg + 45)
        let result = Self.compare(fitted, [concentric, half])
        let match = try #require(result.matches.first { $0.fit == 1 })
        #expect(match.reference == 1)
        #expect(abs(match.radiusError) < 0.01)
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
        // An arc whose ends coincide has no length, and corresponds to nothing.
        let none = Span(from: 45, to: 45)
        #expect(none.sweep == 0 && none.correspondence(with: none) == 0)
    }
}
