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
        // Under half of the shorter in both is none; over half is. Half of 70 degrees is 35:
        // 34.5 in both is none and 35.5 is.
        try #expect(compare([(30, 100), (85, 150)]) == [0, 0])
        try #expect(compare([(30, 100), (65.5, 135.5)]) == [0, 0])
        try #expect(compare([(30, 100), (64.5, 134.5)]) == [1, 1])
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
        // Across 0 degrees: 50 of the 70 degrees of the shorter are in both, then 10 of 90.
        for (second, sharing) in [((350.0, 60.0), 1), ((30.0, 120.0), 0)] {
            let across = try Self.fitted([
                Self.fit(at: centre, radius: 5, from: 300, to: 40),
                Self.fit(at: centre, radius: 5, from: second.0, to: second.1),
            ])
            let result = PDF.compareArcs(
                across, with: DXF.Drawing(entities: [circle]), placedBy: Self.onPaper)
            try #require(result.matches.count == 2)
            #expect(result.matches.map(\.sharing) == [sharing, sharing], "\(second)")
        }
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
        // Three circles in a row, each within the tolerance of the next and the outer two not
        // of one another, are one circle drawn three times in whatever order the file has
        // them, and a fourth beyond the tolerance of them all is on its own.
        let step = PDF.sameCircleTolerance * 0.8
        let row: [DXF.Point2] = [0, 1, 2].map { DXF.Point2(Double($0) * step, 0) }
        let far = DXF.Point2(2 * step + PDF.sameCircleTolerance * 3, 0)
        for order in [[0, 1, 2], [0, 2, 1], [2, 0, 1], [1, 2, 0]] {
            let circles = order.map { (row[$0], 5.0, Span?.none) } + [(far, 5.0, Span?.none)]
            #expect(PDF.copies(of: circles) == [3, 3, 3, 1], "\(order)")
            let arcs = order.map { (row[$0], 5.0, Span?.some(Span(from: 10, to: 70))) }
            #expect(PDF.copies(of: arcs) == [3, 3, 3], "\(order)")
        }
    }

    @Test("how much of a fit is along its reference, seen from the reference's centre")
    func along() throws {
        let centre = DXF.Point(60, 80)
        func reference(_ start: Double, _ end: Double) -> DXF.Entity {
            .arc(center: centre, radius: 20, startDeg: start, endDeg: end, layer: "0", color: 7)
        }
        let fitted = try Self.fitted([Self.fit(at: centre, radius: 20, from: 30, to: 120)])
        // Its own arc, a longer one, one that has 54 of its 90 degrees, and a circle.
        for (entity, share) in [
            (reference(30, 120), 1.0), (reference(0, 200), 1.0), (reference(66, 200), 0.6),
            (DXF.Entity.circle(center: centre, radius: 20, layer: "0", color: 7), 1.0),
        ] {
            let result = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: [entity]), placedBy: Self.onPaper)
            let match = try #require(result.matches.first)
            #expect(abs(match.along - share) < 1e-9, "\(match.along)")
        }
        // A fit of 0.13 mm whose centre is not its reference's (issue 121): 80 degrees of a
        // circle of 0.1 mm, 0.2 mm out from the centre of a reference arc of 0.3 mm. Its own
        // angles are 75 to 155, and every point of it is within 0.02 mm of the reference's
        // circle. From the reference's centre the fit is at 102 to 128 degrees: an arc from 0
        // to 118 has three fifths of it, and one from 0 to 180 all of it. (An arc from 0 to 90,
        // which it lies past the end of, is no reference of it since issue 126:
        // `ArcAlongTests`.)
        let turn: Double = 115 * Double.pi / 180
        let small = Self.fit(
            at: DXF.Point(centre.x + 0.2 * cos(turn), centre.y + 0.2 * sin(turn)), radius: 0.1,
            from: 75, to: 155)
        for (end, least, most) in [(118.0, 0.55, 0.67), (180.0, 1.0, 1.0)] {
            let under: DXF.Entity = .arc(
                center: centre, radius: 0.3, startDeg: 0, endDeg: end, layer: "0", color: 7)
            let result = PDF.compareArcs(
                try Self.fitted([small]), with: DXF.Drawing(entities: [under]),
                placedBy: Self.onPaper)
            let match = try #require(result.matches.first)
            #expect(match.along >= least && match.along <= most, "\(match.along)")
            #expect(abs(match.radiusRatio - 1 / 3.0) < 1e-9)
        }
    }

    @Test("every side of a polygon is counted, wherever its corners are")
    func cornersAtAnyAngle() throws {
        // A circle fit starts at 0 degrees, so the middles of the sides of a polygon whose
        // corners are half a chord round from there are at whole chords from it. A hexagon
        // with a corner at 30 degrees, a square at 0 and at 45, a polygon of twelve sides at
        // 0 and at 15, and others between; as placed, and with the fit's centre 0.002 mm off.
        let centre = DXF.Point(100, 100)
        for (sides, turns) in [
            (6, [0.0, 15, 30, 59.9]), (4, [0, 44.9, 45, 45.1]), (12, [0, 15, 29.9]),
        ] {
            for turn in turns {
                for shift in [0.0, 0.002, -0.002] {
                    let fitted = try Self.fitted([
                        Self.fit(
                            at: DXF.Point(centre.x + shift, centre.y - shift), radius: 1.2,
                            chords: sides)
                    ])
                    let result = PDF.compareArcs(
                        fitted,
                        with: DXF.Drawing(
                            entities: Self.polygon(sides, at: centre, radius: 1.2, turn: turn)),
                        placedBy: Self.onPaper)
                    try #require(result.sides.count == 1)
                    #expect(result.sides[0].count == sides, "\(sides) \(turn) \(shift)")
                    #expect(result.sides[0].share == 1, "\(sides) \(turn) \(shift)")
                    // With two sides gone the share says so.
                    let fewer = PDF.compareArcs(
                        fitted,
                        with: DXF.Drawing(
                            entities: Array(
                                Self.polygon(sides, at: centre, radius: 1.2, turn: turn)
                                    .dropLast(2))),
                        placedBy: Self.onPaper)
                    #expect(
                        fewer.sides.first?.share == Double(sides - 2) / Double(sides),
                        "\(sides) \(turn) \(shift)")
                }
            }
        }
    }

    @Test("a fit seen from a centre outside its own circle spans what it covers (issue 121)")
    func seenFromOutside() throws {
        // A reference arc of 0.25 mm about the origin of the test, from 0 to 90 degrees, and a
        // fit of 0.1 mm whose centre is 0.2 mm along the x axis, from 46.17 to 163.83 degrees:
        // its ends are on the reference's circle and its middle 0.14 mm inside it. From the
        // reference's centre it is between 15 and 30 degrees, and comes back on itself. The
        // same turned over the x axis, against the arc from 270 to 360.
        let centre = DXF.Point(60, 80)
        for mirrored in [false, true] {
            let small = Self.fit(
                at: DXF.Point(centre.x + 0.2, centre.y), radius: 0.1,
                from: mirrored ? 196.17 : 46.17, to: mirrored ? 313.83 : 163.83)
            let span = PDF.ArcStretch.span(of: small, about: DXF.Point2(centre.x, centre.y))
            #expect(span.sweep > 14 && span.sweep < 16, "\(span)")
            #expect(abs(span.start - (mirrored ? 330 : 15)) < 1, "\(span)")
            let quarter: DXF.Entity = .arc(
                center: centre, radius: 0.25, startDeg: mirrored ? 270 : 0,
                endDeg: mirrored ? 360 : 90, layer: "0", color: 7)
            // Another fit along the reference where the small one is not: 40 to 80 degrees.
            let other = Self.fit(
                at: centre, radius: 0.25, from: mirrored ? 280 : 40, to: mirrored ? 320 : 80)
            let result = PDF.compareArcs(
                try Self.fitted([small, other]), with: DXF.Drawing(entities: [quarter]),
                placedBy: Self.onPaper)
            try #require(result.matches.count == 2)
            let match = try #require(result.matches.first { $0.fit == 0 })
            #expect(match.along == 1, "\(match.along)")
            #expect(result.matches.map(\.sharing) == [0, 0])
        }
        // From inside its own circle a circle is a whole turn, and an arc its own sweep.
        let whole = PDF.ArcStretch.span(
            of: Self.fit(at: centre, radius: 2), about: DXF.Point2(centre.x + 1, centre.y))
        #expect(whole == .whole)
        let arc = PDF.ArcStretch.span(
            of: Self.fit(at: centre, radius: 2, from: 10, to: 300),
            about: DXF.Point2(centre.x, centre.y))
        #expect(abs(arc.start - 10) < 1e-9 && abs(arc.sweep - 290) < 1e-9)
    }

    @Test("a small circle beside a long arc shares only the piece it is on")
    func dotOnAnArc() throws {
        // A reference arc of 0.4 mm from 0 to 90 degrees, drawn in the PDF as two pieces, and
        // a circle of 0.1 mm centred on it at 30 degrees, which is matched with it too. From
        // the reference's centre the circle is 29 degrees wide, inside the first piece.
        let centre = DXF.Point(60, 80)
        let turn: Double = 30 * Double.pi / 180
        let dot = Self.fit(
            at: DXF.Point(centre.x + 0.4 * cos(turn), centre.y + 0.4 * sin(turn)), radius: 0.1)
        let fitted = try Self.fitted([
            Self.fit(at: centre, radius: 0.4, from: 0, to: 45),
            Self.fit(at: centre, radius: 0.4, from: 45, to: 90), dot,
        ])
        let quarter: DXF.Entity = .arc(
            center: centre, radius: 0.4, startDeg: 0, endDeg: 90, layer: "0", color: 7)
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: [quarter]), placedBy: Self.onPaper)
        try #require(result.matches.count == 3)
        #expect(result.matches.sorted { $0.fit < $1.fit }.map(\.sharing) == [1, 0, 1])
        let match = try #require(result.matches.first { $0.fit == 2 })
        #expect(match.along == 1)
    }

    @Test("a polygon beside the real circle shares it though the reference draws it twice")
    func copyOfAnother() throws {
        // The discount for a second copy in the reference is for a stroke drawn twice, and
        // the hexagon of issue 115 is no copy of the circle inside it.
        let (fitted, reference) = try Self.symbol()
        let twice = DXF.Drawing(entities: reference.entities + [reference.entities[0]])
        let result = PDF.compareArcs(fitted, with: twice, placedBy: Self.onPaper)
        try #require(result.matches.count == 2)
        #expect(result.matches.map(\.sharing) == [1, 1])
        // The circle drawn twice in the PDF as well, and the hexagon: the two circles have a
        // copy each, and each still shares with the hexagon, which shares with both.
        var three = fitted
        three.fits.append(fitted.fits[0])
        let both = PDF.compareArcs(three, with: twice, placedBy: Self.onPaper)
        try #require(both.matches.count == 3)
        #expect(both.matches.sorted { $0.fit < $1.fit }.map(\.sharing) == [1, 2, 1])
    }

    /// `count` stretches laid end to end round one reference circle, each matched with it.
    static func endToEnd(_ count: Int) -> [PDF.ArcStretch] {
        let step = 360 / Double(count)
        return (0..<count).map {
            PDF.ArcStretch(
                of: fit(
                    at: DXF.Point(0, 0), radius: 500, from: Double($0) * step,
                    to: Double($0 + 1) * step),
                references: [0], about: DXF.Point2(0, 0))
        }
    }

    @Test(
        "thousands of fits end to end on one reference cost each its neighbours",
        .timeLimit(CostGrowth.backstop))
    func costOfSharing() throws {
        // Asking each fit of every other on the reference is the square of their number.
        let (growth, results) = CostGrowth.measure(
            small: 4_000, large: 64_000, input: { Self.endToEnd($0) },
            work: { PDF.sharing($0) })
        #expect(growth.isLinear, "\(growth)")
        #expect(results.large?.count == 64_000)
        #expect(results.large?.allSatisfy { $0 == 0 } == true)
        // The first three drawn again: each of the six shares, and no other does. One of
        // them that the reference has a second copy for does not.
        var over = Self.endToEnd(64)
        over += over.prefix(3)
        #expect(
            PDF.sharing(over) == [1, 1, 1] + Array(repeating: 0, count: 61) + [1, 1, 1])
        over[65].copies = 2
        #expect(
            PDF.sharing(over) == [1, 1, 1] + Array(repeating: 0, count: 61) + [1, 0, 1])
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
