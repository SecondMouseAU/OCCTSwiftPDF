import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// What `PDF.compareArcs` says of a match beside "matched": the radius as a ratio, the fits
/// that share a stretch of one reference, and the reference's sides on a fit from chords
/// (issues 115 and 121), on fits and references written by hand.
@Suite("Arc match quality")
struct ArcMatchQualityTests {
    /// The reference in the paper's own millimetres.
    static let onPaper = PDF.Placement(scale: 1, rotationDeg: 0, translationX: 0, translationY: 0)

    /// A fit written by hand: a circle, or an arc from `start` to `end`, of `chords` chords or
    /// of curves where there are none.
    static func fit(
        at centre: DXF.Point, radius: Double, from start: Double = 0, to end: Double = 360,
        chords: Int = 0
    ) -> PDF.ArcFit {
        PDF.ArcFit(
            entityIndex: 0, shape: start == 0 && end == 360 ? .circle : .arc,
            input: chords > 0 ? .lines : .curves, center: centre, radius: radius, startDeg: start,
            endDeg: end, maxResidual: 0, rmsResidual: 0, stepRatio: 1,
            segments: chords > 0 ? chords : 4, sources: [], lineWidth: 0.06)
    }

    /// A drawing of the fits `fits`: only they are read by the comparison.
    static func fitted(_ fits: [PDF.ArcFit]) throws -> PDF.FittedDrawing {
        var drawing = try ArcComparisonTests.fitted()
        drawing.fits = fits
        return drawing
    }

    /// The `LINE`s of a regular polygon of `sides` sides with its corners `radius` from `centre`,
    /// the first at `turn` degrees.
    static func polygon(
        _ sides: Int, at centre: DXF.Point, radius: Double, turn: Double = 15
    ) -> [DXF.Entity] {
        let corners: [DXF.Point] = (0..<sides).map {
            let angle: Double = (turn + Double($0) * 360 / Double(sides)) * Double.pi / 180
            return DXF.Point(centre.x + radius * cos(angle), centre.y + radius * sin(angle))
        }
        return corners.indices.map {
            .line(a: corners[$0], b: corners[($0 + 1) % sides], layer: "0", color: 7)
        }
    }

    /// The symbol of issue 115: a circle of 0.137 mm and the hexagon round it, and the two
    /// circles a reader that took the hexagon for a circle would give.
    static func symbol(movedBy shift: Double = 0) throws -> (PDF.FittedDrawing, DXF.Drawing) {
        let centre = DXF.Point(223.774, 113.802)
        let radius = 0.1376
        let corners: Double = radius * 2 / 3.0.squareRoot()
        let fitted = try fitted([
            fit(at: centre, radius: radius),
            fit(at: centre, radius: corners, chords: 6),
        ])
        let placed = DXF.Point(centre.x + shift, centre.y)
        let circle: DXF.Entity = .circle(center: placed, radius: radius, layer: "0", color: 7)
        return (
            fitted, DXF.Drawing(entities: [circle] + polygon(6, at: placed, radius: corners))
        )
    }

    @Test("a hexagon read as a circle is matched, and is flagged three ways (issue 115)")
    func hexagonRoundACircle() throws {
        // As drawn, and with the reference placed 0.05 mm off, which is a third of the radius.
        for shift in [0.0, 0.05] {
            let (fitted, reference) = try Self.symbol(movedBy: shift)
            let result = PDF.compareArcs(fitted, with: reference, placedBy: Self.onPaper)
            // Both are on the reference's circle within 0.2 mm, so both are matched: that is
            // the count the issue is about.
            try #require(result.matches.count == 2)
            let real = try #require(result.matches.first { $0.fit == 0 })
            let hexagon = try #require(result.matches.first { $0.fit == 1 })
            #expect(real.reference == 0 && hexagon.reference == 0)
            #expect(real.sharing == 1 && hexagon.sharing == 1, "\(shift)")
            #expect(abs(real.radiusRatio - 1) < 1e-9)
            #expect(abs(hexagon.radiusRatio - 2 / 3.0.squareRoot()) < 1e-9)
            try #require(result.sides.count == 2)
            #expect(result.sides[0] == .none)
            #expect(result.sides[1].count == 6 && result.sides[1].share == 1, "\(shift)")
            #expect(result.sides[1].isPolygon && !result.sides[0].isPolygon)
        }
    }

    @Test("a circle of chords with no line of the reference on it has no side")
    func circleOfChords() throws {
        let centre = DXF.Point(100, 100)
        let fitted = try Self.fitted([Self.fit(at: centre, radius: 1.2, chords: 9)])
        let circle: DXF.Entity = .circle(center: centre, radius: 1.2, layer: "0", color: 7)
        // Lines that are no side of a polygon there: two across the circle, one that ends on
        // it and starts outside, one of a twentieth of a chord, and a side of a polygon about
        // another centre.
        let others: [DXF.Entity] = [
            .line(a: DXF.Point(98.8, 100), b: DXF.Point(101.2, 100), layer: "0", color: 7),
            .line(a: DXF.Point(100, 98.8), b: DXF.Point(100, 101.2), layer: "0", color: 7),
            .line(a: DXF.Point(101.2, 100), b: DXF.Point(103, 100), layer: "0", color: 7),
            .line(
                a: DXF.Point(101.2, 100), b: DXF.Point(101.2, 100.04), layer: "0", color: 7),
        ]
        let far = Self.polygon(9, at: DXF.Point(103, 100), radius: 1.2)
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: [circle] + others + far), placedBy: Self.onPaper)
        let match = try #require(result.matches.first)
        #expect(match.sharing == 0 && abs(match.radiusRatio - 1) < 1e-9)
        try #require(result.sides.count == 1)
        #expect(result.sides[0].count == 0 && !result.sides[0].isPolygon)

        // The same circle where the reference draws nine sides, as `LINE`s and as one closed
        // polyline, and each side twice: nine places, whatever the number of lines.
        let nine = Self.polygon(9, at: centre, radius: 1.2)
        let corners: [DXF.PolyVertex] = (0..<9).map {
            let angle: Double = Double($0) * 40 * Double.pi / 180
            return DXF.PolyVertex(
                DXF.Point(centre.x + 1.2 * cos(angle), centre.y + 1.2 * sin(angle)))
        }
        let closed: DXF.Entity = .polyline(vertices: corners, closed: true, layer: "0", color: 7)
        for (entities, count) in [(nine, 9), ([closed], 9), (nine + nine, 18)] {
            let drawn = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: [circle] + entities), placedBy: Self.onPaper)
            try #require(drawn.sides.count == 1)
            #expect(drawn.sides[0].count == count && drawn.sides[0].share == 1)
            #expect(drawn.sides[0].isPolygon)
            // With no reference circle the fit is not matched, and the sides are counted still.
            let alone = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: entities), placedBy: Self.onPaper)
            #expect(alone.matches.isEmpty && alone.sides == drawn.sides)
        }
        // Four of the nine sides are under half: no polygon.
        let part = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: [circle] + nine.prefix(4)),
            placedBy: Self.onPaper)
        #expect(part.sides.first?.count == 4 && part.sides.first?.isPolygon == false)
        // A circle of curves is not asked.
        let curves = try Self.fitted([Self.fit(at: centre, radius: 1.2)])
        let smooth = PDF.compareArcs(
            curves, with: DXF.Drawing(entities: [circle] + nine), placedBy: Self.onPaper)
        #expect(smooth.sides == [.none] && smooth.matches.count == 1)
    }

    @Test("the pieces of one arc do not share it, and a fit drawn over another does")
    func sharing() throws {
        let centre = DXF.Point(60, 80)
        let whole: DXF.Entity = .arc(
            center: centre, radius: 20, startDeg: 30, endDeg: 150, layer: "0", color: 7)
        func compare(_ spans: [(Double, Double)]) throws -> [Int] {
            let fitted = try Self.fitted(
                spans.map { Self.fit(at: centre, radius: 20, from: $0.0, to: $0.1) })
            let result = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: [whole]), placedBy: Self.onPaper)
            try #require(result.matches.count == spans.count)
            #expect(result.matches.allSatisfy { $0.reference == 0 })
            return result.matches.sorted { $0.fit < $1.fit }.map(\.sharing)
        }
        // End to end; running a degree (0.35 mm) into each other; and with a gap.
        try #expect(compare([(30, 70), (70, 110), (110, 150)]) == [0, 0, 0])
        try #expect(compare([(30, 71), (70, 111), (110, 150)]) == [0, 0, 0])
        try #expect(compare([(30, 60), (90, 150)]) == [0, 0])
        // One fit: nothing to share with.
        try #expect(compare([(30, 150)]) == [0])
        // The arc drawn twice; and a piece of it under the whole, which has all of the piece.
        try #expect(compare([(30, 150), (30, 150)]) == [1, 1])
        try #expect(compare([(30, 150), (40, 60), (100, 150)]) == [2, 1, 1])
        // Under half of the shorter in both is none; over half is.
        try #expect(compare([(30, 100), (85, 150)]) == [0, 0])
        try #expect(compare([(30, 100), (60, 130)]) == [1, 1])
    }

    @Test("fits on two halves of a reference circle do not share it, and two circles do")
    func sharingACircle() throws {
        let centre = DXF.Point(60, 80)
        let circle: DXF.Entity = .circle(center: centre, radius: 5, layer: "0", color: 7)
        let halves = try Self.fitted([
            Self.fit(at: centre, radius: 5, from: 0, to: 180),
            Self.fit(at: centre, radius: 5, from: 180, to: 359.9),
        ])
        let apart = PDF.compareArcs(
            halves, with: DXF.Drawing(entities: [circle]), placedBy: Self.onPaper)
        try #require(apart.matches.count == 2)
        #expect(apart.matches.map(\.sharing) == [0, 0])
        // Two circles about one centre on one reference circle, the second 0.1 mm larger; and
        // the same against a circle in two halves, which is one reference to both.
        let two = try Self.fitted([
            Self.fit(at: centre, radius: 5), Self.fit(at: centre, radius: 5.1, chords: 12),
        ])
        let arcs: [DXF.Entity] = [
            .arc(center: centre, radius: 5, startDeg: 0, endDeg: 180, layer: "0", color: 7),
            .arc(center: centre, radius: 5, startDeg: 180, endDeg: 0, layer: "0", color: 7),
        ]
        for entities in [[circle], arcs] {
            let both = PDF.compareArcs(
                two, with: DXF.Drawing(entities: entities), placedBy: Self.onPaper)
            try #require(both.matches.count == 2)
            #expect(both.matches.map(\.sharing) == [1, 1])
            #expect(both.matches.allSatisfy { $0.referenceIsCircle })
            let ratios = both.matches.sorted { $0.fit < $1.fit }.map(\.radiusRatio)
            #expect(abs(ratios[0] - 1) < 1e-9 && abs(ratios[1] - 1.02) < 1e-9)
        }
    }

    @Test("a fit the reference has a copy for does not share, and one over that does")
    func copies() throws {
        let centre = DXF.Point(60, 80)
        let circle: DXF.Entity = .circle(center: centre, radius: 5, layer: "0", color: 7)
        let arc: DXF.Entity = .arc(
            center: centre, radius: 5, startDeg: 10, endDeg: 100, layer: "0", color: 7)
        // The reference draws the circle and the arc `drawn` times and the PDF `read` times:
        // every fit is matched with the first of them in the file, and shares it with the
        // others less one for each further copy.
        for (drawn, read, sharing) in [(1, 2, 1), (2, 2, 0), (2, 3, 1), (3, 2, 0), (1, 1, 0)] {
            for (entity, fit) in [
                (circle, Self.fit(at: centre, radius: 5)),
                (arc, Self.fit(at: centre, radius: 5, from: 10, to: 100)),
            ] {
                let fitted = try Self.fitted(Array(repeating: fit, count: read))
                let result = PDF.compareArcs(
                    fitted, with: DXF.Drawing(entities: Array(repeating: entity, count: drawn)),
                    placedBy: Self.onPaper)
                try #require(result.matches.count == read)
                #expect(result.matches.allSatisfy { $0.reference == 0 })
                #expect(
                    result.matches.map(\.sharing) == Array(repeating: sharing, count: read),
                    "\(drawn) \(read)")
            }
        }
        // Which are copies: the same circle, and the same arc of it, and nothing else.
        typealias Span = PDF.ArcSpan
        let at = DXF.Point2(0, 0)
        let counts = PDF.copies(of: [
            (at, 5, nil), (at, 5, Span(from: 0, to: 90)), (at, 5, nil),
            (at, 5.001, nil), (at, 5, Span(from: 0, to: 90)), (at, 5, Span(from: 0, to: 91)),
            (DXF.Point2(0.001, 0), 5, nil), (at, 5, Span(from: 90, to: 0)),
        ])
        #expect(counts == [2, 2, 2, 1, 2, 1, 1, 1])
    }

    @Test("how much of a fit is along its reference, seen from the reference's centre")
    func along() throws {
        let centre = DXF.Point(60, 80)
        func reference(_ start: Double, _ end: Double) -> DXF.Entity {
            .arc(center: centre, radius: 20, startDeg: start, endDeg: end, layer: "0", color: 7)
        }
        let fitted = try Self.fitted([Self.fit(at: centre, radius: 20, from: 30, to: 120)])
        // Its own arc, a longer one, one that has 18 of its 90 degrees, and a circle.
        for (entity, share) in [
            (reference(30, 120), 1.0), (reference(0, 200), 1.0), (reference(102, 200), 0.2),
            (DXF.Entity.circle(center: centre, radius: 20, layer: "0", color: 7), 1.0),
        ] {
            let result = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: [entity]), placedBy: Self.onPaper)
            let match = try #require(result.matches.first)
            #expect(abs(match.along - share) < 1e-9, "\(match.along)")
        }
        // A fit of 0.13 mm whose centre is not its reference's (issue 121): 80 degrees of a
        // circle of 0.1 mm, 0.2 mm out from the centre of a reference arc of 0.3 mm from 0 to
        // 90 degrees. Its own angles are 75 to 155, which the reference's meet, and every point
        // of it is within 0.02 mm of the reference's circle, so the two are matched. From the
        // reference's centre the fit is at 102 to 128 degrees: past the arc's end.
        let turn: Double = 115 * Double.pi / 180
        let small = Self.fit(
            at: DXF.Point(centre.x + 0.2 * cos(turn), centre.y + 0.2 * sin(turn)), radius: 0.1,
            from: 75, to: 155)
        let short: DXF.Entity = .arc(
            center: centre, radius: 0.3, startDeg: 0, endDeg: 90, layer: "0", color: 7)
        let result = PDF.compareArcs(
            try Self.fitted([small]), with: DXF.Drawing(entities: [short]),
            placedBy: Self.onPaper)
        let match = try #require(result.matches.first)
        #expect(match.along == 0)
        #expect(abs(match.radiusRatio - 1 / 3.0) < 1e-9)
        // The same fit where the reference's arc runs on under it.
        let under: DXF.Entity = .arc(
            center: centre, radius: 0.3, startDeg: 0, endDeg: 180, layer: "0", color: 7)
        let whole = PDF.compareArcs(
            try Self.fitted([small]), with: DXF.Drawing(entities: [under]),
            placedBy: Self.onPaper)
        #expect(try #require(whole.matches.first).along == 1)
    }

    @Test("the radius ratio is of the radii on the paper, whatever the reference's scale")
    func ratio() throws {
        let fitted = try ArcComparisonTests.fitted()
        // The reference of the other tests, at 1:100 and turned, its circle a tenth larger.
        let fit = fitted.fits[0]
        let larger: DXF.Entity = .circle(
            center: ArcComparisonTests.reference(of: fit.center),
            radius: fit.radius * 1.01 / ArcComparisonTests.placement.scale, layer: "0", color: 7)
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: [larger]), placedBy: ArcComparisonTests.placement)
        let match = try #require(result.matches.first { $0.fit == 0 })
        #expect(abs(match.radiusRatio - 1 / 1.01) < 1e-9)
        #expect(abs(match.radiusError + fit.radius * 0.01) < 1e-9)
    }

    @Test("the width of a fit is its chord, or its diameter from a half turn on")
    func width() {
        let centre = DXF.Point(0, 0)
        #expect(Self.fit(at: centre, radius: 2).width == 4)
        #expect(abs(Self.fit(at: centre, radius: 2, from: 10, to: 70).width - 2) < 1e-12)
        #expect(
            abs(Self.fit(at: centre, radius: 2, from: 350, to: 80).width - 4 * sin(Double.pi / 4))
                < 1e-12)
        #expect(Self.fit(at: centre, radius: 2, from: 10, to: 190).width == 4)
        #expect(Self.fit(at: centre, radius: 2, from: 10, to: 300).width == 4)
    }
}
