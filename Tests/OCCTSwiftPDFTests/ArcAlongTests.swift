import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Whether `PDF.compareArcs` takes a fit to lie along a reference arc: asked from the reference's
/// centre and not by the fit's own angles (issue 126), on fits and references written by hand.
@Suite("Arc along its reference")
struct ArcAlongTests {
    typealias Quality = ArcMatchQualityTests

    /// The centre of the reference's circle in these tests.
    static let centre = DXF.Point(60, 80)

    /// A reference arc of `radius` about ``centre``.
    static func arc(_ radius: Double, from start: Double, to end: Double) -> DXF.Entity {
        .arc(center: centre, radius: radius, startDeg: start, endDeg: end, layer: "0", color: 7)
    }

    /// The point `distance` from ``centre`` at `degrees`.
    static func out(_ distance: Double, at degrees: Double) -> DXF.Point {
        let angle: Double = degrees * Double.pi / 180
        return DXF.Point(centre.x + distance * cos(angle), centre.y + distance * sin(angle))
    }

    static func compare(_ fit: PDF.ArcFit, _ entities: [DXF.Entity]) throws -> PDF.ArcComparison {
        PDF.compareArcs(
            try Quality.fitted([fit]), with: DXF.Drawing(entities: entities),
            placedBy: Quality.onPaper)
    }

    /// A fit of 0.14 mm on the circle of 0.3 mm about ``centre``, at 108 to 122 degrees from
    /// there, whose own centre is beyond that circle: it curves the other way, as a short fit
    /// with a loose centre does, and its own angles are 255 to 335 degrees.
    static let turnedOver = Quality.fit(at: out(0.4, at: 115), radius: 0.1, from: 255, to: 335)

    @Test("a fit past the end of the only arc of its circle has no reference")
    func pastTheEnd() throws {
        // 80 degrees of a circle of 0.1 mm, 0.2 mm out from the centre of a reference arc of
        // 0.3 mm from 0 to 90 degrees. Its own angles are 75 to 155, which meet the arc's, and
        // every point of it is within 0.02 mm of the arc's circle. From the arc's centre it is
        // at 102 to 128 degrees, 0.06 mm past the arc's end.
        let small = Quality.fit(at: Self.out(0.2, at: 115), radius: 0.1, from: 75, to: 155)
        let span = PDF.ArcStretch.span(of: small, about: DXF.Point2(Self.centre.x, Self.centre.y))
        #expect(span.start > 101 && span.start + span.sweep < 129, "\(span)")
        let result = try Self.compare(small, [Self.arc(0.3, from: 0, to: 90)])
        #expect(result.matches.isEmpty && result.unmatchedFits == [0])
        #expect(result.unmatchedReference.map(\.index) == [0])
        // The arc that runs on under it has it, as it had.
        let under = try Self.compare(small, [Self.arc(0.3, from: 0, to: 180)])
        #expect(under.matches.map(\.reference) == [0] && under.unmatchedFits.isEmpty)
    }

    @Test("a fit that runs a little onto an arc is not along it, and one that covers half is")
    func aShare() throws {
        // A fit of 100 degrees at 1 mm about the reference's centre, so that its own angles
        // are those seen from there: 1.75 mm long.
        let fit = Quality.fit(at: Self.centre, radius: 1, from: 0, to: 100)
        // An arc that has 5 degrees of it, one that has 49, one that has 51, and a short one
        // of 30 degrees that the fit covers 20 of.
        for (start, end, along) in [
            (95.0, 200.0, false), (51.0, 200.0, false), (49.0, 200.0, true), (80.0, 110.0, true),
        ] {
            let result = try Self.compare(fit, [Self.arc(1, from: start, to: end)])
            #expect(result.matches.count == (along ? 1 : 0), "\(start) to \(end)")
            #expect(result.unmatchedFits == (along ? [] : [0]), "\(start) to \(end)")
        }
        // Between an arc that has 5 degrees of it and one that has 60, in both orders.
        let touched = Self.arc(1, from: 95, to: 200)
        let own = Self.arc(1, from: 300, to: 60)
        for (entities, expected) in [([touched, own], 1), ([own, touched], 0)] {
            let result = try Self.compare(fit, entities)
            #expect(result.matches.map(\.reference) == [expected])
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
    }

    @Test("a short piece over the end of its arc, or just past it, is along it")
    func overTheEnd() throws {
        // 55 degrees of a circle of 0.05 mm, 0.048 mm long, on an arc of that circle that ends
        // 15 degrees into it: 0.035 mm of the piece is past the end. The same ten times the
        // size has 0.35 mm past the end, and is not along the arc.
        for (radius, along) in [(0.05, true), (0.5, false)] {
            let piece = Quality.fit(at: Self.centre, radius: radius, from: 60, to: 115)
            let result = try Self.compare(piece, [Self.arc(radius, from: 0, to: 75)])
            #expect(result.matches.count == (along ? 1 : 0), "\(radius)")
            #expect(result.unmatchedFits == (along ? [] : [0]), "\(radius)")
            // Wholly past the end, by 15 degrees: 0.013 mm at the small size, and the piece is
            // no longer than the noise of an end, so it is still the end of that arc. At the
            // large size it is 0.48 mm long and 0.13 mm past.
            let past = try Self.compare(piece, [Self.arc(radius, from: 0, to: 45)])
            #expect(past.matches.count == (along ? 1 : 0), "\(radius)")
            // And 60 degrees past, which is 0.052 mm at the small size: no reference.
            let far = try Self.compare(piece, [Self.arc(radius, from: 240, to: 0)])
            #expect(far.matches.isEmpty && far.unmatchedFits == [0], "\(radius)")
        }
        // Between its own arc, which ends 15 degrees before it, and the arc that starts 60
        // degrees after it, in both orders.
        let piece = Quality.fit(at: Self.centre, radius: 0.05, from: 60, to: 115)
        let own = Self.arc(0.05, from: 0, to: 45)
        let next = Self.arc(0.05, from: 175, to: 300)
        for (entities, expected) in [([own, next], 0), ([next, own], 1)] {
            let result = try Self.compare(piece, entities)
            #expect(result.matches.map(\.reference) == [expected])
        }
    }

    @Test("a fit is paired with the arc it is on, though only another arc meets its own angles")
    func theArcItIsOn() throws {
        // Two arcs of one circle: one from 100 to 130 degrees, where the fit is, and one from
        // 200 to 260, which the fit's own angles (255 to 335) run 5 degrees into.
        let own = Self.arc(0.3, from: 100, to: 130)
        let other = Self.arc(0.3, from: 200, to: 260)
        for (entities, expected) in [([own, other], 0), ([other, own], 1)] {
            let result = try Self.compare(Self.turnedOver, entities)
            let match = try #require(result.matches.first)
            #expect(match.reference == expected && match.references == [expected])
            #expect(match.along == 1, "\(match.along)")
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
        // With the arc it is on gone, the other does not have it.
        let alone = try Self.compare(Self.turnedOver, [other])
        #expect(alone.matches.isEmpty && alone.unmatchedFits == [0])
    }

    @Test("an arc placed off by more than its radius is still its reference's")
    func placedOff() throws {
        // A quarter arc of 0.15 mm whose reference is placed 0.17 mm above it, as a sheet
        // placed that far off has it: every point of the fit is within 0.13 mm of the
        // reference's circle, and from the reference's centre the fit is at 229 to 270 degrees,
        // none of it in the arc's 90 to 180. Its own angles are the arc's.
        let quarter = Quality.fit(
            at: DXF.Point(Self.centre.x, Self.centre.y - 0.17), radius: 0.15, from: 90, to: 180)
        let reference = Self.arc(0.15, from: 90, to: 180)
        // A second arc of that circle the fit is not on, in both orders of the file.
        let far = Self.arc(0.15, from: 300, to: 350)
        for (entities, expected) in [
            ([reference], 0), ([reference, far], 0), ([far, reference], 1),
        ] {
            let result = try Self.compare(quarter, entities)
            let match = try #require(result.matches.first)
            #expect(match.reference == expected)
            #expect(match.along == 0)
            let ends = try #require(match.endpointError)
            #expect(abs(ends - 0.17) < 1e-9, "\(ends)")
        }
        // A piece of the same angles as an arc elsewhere on its circle is not that arc placed
        // off: the fit's own angles are 255 to 335, the arc's 270 to 360, and the fit is 0.57
        // mm round the circle from it.
        let elsewhere = try Self.compare(Self.turnedOver, [Self.arc(0.3, from: 270, to: 360)])
        #expect(elsewhere.matches.isEmpty && elsewhere.unmatchedFits == [0])
    }

    @Test("a fitted circle beside the end of an arc is not on the arc")
    func circleBesideAnArc() throws {
        // A circle of 0.05 mm centred on the circle of an arc of 0.4 mm, at 135 degrees: every
        // point of it is within 0.05 mm of the arc's circle, and its centre and radius are
        // within the reach of the search. The two arcs do not meet, so they are no one arc
        // to a fit that covers both.
        let dot = Quality.fit(at: Self.out(0.4, at: 135), radius: 0.05)
        let before = Self.arc(0.4, from: 0, to: 90)
        let under = Self.arc(0.4, from: 100, to: 180)
        let alone = try Self.compare(dot, [under])
        #expect(alone.matches.map(\.reference) == [0])
        let past = try Self.compare(dot, [before])
        #expect(past.matches.isEmpty && past.unmatchedFits == [0])
        for (entities, expected) in [([before, under], 1), ([under, before], 0)] {
            let result = try Self.compare(dot, entities)
            #expect(result.matches.map(\.reference) == [expected])
            #expect(result.unmatchedReference.map(\.index) == [1 - expected])
        }
        // Nor is the circle along an arc it is 0.12 mm past the end of: it has every angle
        // about its own centre, which says nothing of where it is on the arc's circle.
        let near = Quality.fit(at: Self.out(0.4, at: 115), radius: 0.05)
        let beside = try Self.compare(near, [before])
        #expect(beside.matches.isEmpty && beside.unmatchedFits == [0])
        #expect(try Self.compare(near, [under]).matches.map(\.reference) == [0])
        // A circle about the arc's own centre has every angle, whatever the arc's.
        let whole = try Self.compare(Quality.fit(at: Self.centre, radius: 0.4), [before])
        #expect(whole.matches.map(\.reference) == [0])
    }

    @Test("the question asked of one reference is the comparison's")
    func oneReference() {
        func round(_ radius: Double, _ span: [Double]?) -> PDF.ReferenceRound {
            PDF.ReferenceRound(index: 0, center: Self.centre, radius: radius, spanDeg: span)
        }
        #expect(PDF.lies(Self.turnedOver, along: round(0.3, [100, 130])))
        #expect(!PDF.lies(Self.turnedOver, along: round(0.3, [200, 260])))
        #expect(!PDF.lies(Self.turnedOver, along: round(0.3, [270, 360])))
        #expect(PDF.lies(Self.turnedOver, along: round(0.3, nil)))
        // On no circle of 0.6 mm about that centre, arc or not.
        #expect(!PDF.lies(Self.turnedOver, along: round(0.6, nil)))
        #expect(!PDF.lies(Self.turnedOver, along: round(0.6, [100, 130])))
        #expect(PDF.lies(Self.turnedOver, along: round(0.6, nil), onCircle: 0.35))
    }

    @Test("the angle between two spans, the shorter way round")
    func gaps() {
        typealias Span = PDF.ArcSpan
        #expect(Span(from: 0, to: 90).gap(to: Span(from: 100, to: 130)) == 10)
        #expect(Span(from: 100, to: 130).gap(to: Span(from: 0, to: 90)) == 10)
        #expect(Span(from: 350, to: 10).gap(to: Span(from: 20, to: 40)) == 10)
        #expect(Span(from: 20, to: 40).gap(to: Span(from: 300, to: 350)) == 30)
        #expect(Span(from: 0, to: 90).gap(to: Span(from: 90, to: 180)) == 0)
        #expect(Span(from: 0, to: 90).gap(to: Span(from: 45, to: 50)) == 0)
        #expect(Span(from: 300, to: 60).gap(to: Span(from: 30, to: 100)) == 0)
        #expect(Span.whole.gap(to: Span(from: 30, to: 100)) == 0)
        #expect(Span(from: 0, to: 10).gap(to: Span(from: 180, to: 190)) == 170)
    }
}
