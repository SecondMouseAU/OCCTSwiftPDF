import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Strokes of no length among the dashes of a line, a circle or an arc.
///
/// A writer that draws its dashes one by one draws a move and a line to one point for a dash
/// that the page's grid rounds to nothing, and for the end of a line whose last dash is cut to
/// nothing. Such a stroke is part of the run it carries on, and a row of points is no run.
@Suite("Strokes of no length among dashes")
struct DashedPointTests {
    typealias P = ArcShapes.P

    static let millimetres = 25.4 / 72
    static let merged = PDF.ArcFitting(dashedLines: .merged)
    static let marked = PDF.ArcFitting(dashedLines: .marked)
    /// As up to 0.7.0: a stroke of no length ends a run.
    static let without = PDF.ArcFitting(
        dashedLines: PDF.DashRecovery(mode: .merged, zeroLengthStrokes: false))

    static func fitted(_ content: String, _ options: PDF.ArcFitting = merged) throws
        -> PDF.FittedDrawing
    {
        try FittedDrawingTests.page(content).fittedDrawing(options)
    }

    /// The x of the ends of entity `index`, a `LINE`, in points.
    static func span(_ drawing: DXF.Drawing, _ index: Int = 0) -> (Double, Double)? {
        guard index < drawing.entities.count,
            case .line(let a, let b, _, _) = drawing.entities[index]
        else { return nil }
        return (a.x / millimetres, b.x / millimetres)
    }

    // MARK: Lines

    @Test("a point on the end of the last dash is more of that dash, and goes with the line")
    func pointOnTheEnd() throws {
        // A long dash, a short one and a long one from 100 to 133, and a point at 133.
        let content = DashedLineTests.strokes([12, 3, 12, 0], gaps: [3, 3, 0])
        let plain = try Self.fitted(content, PDF.ArcFitting()).drawing
        #expect(plain.entities.count == 4)
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.line == 1)
        if let (from, to) = Self.span(fitted.drawing) {
            #expect(abs(from - 100) < 1e-9 && abs(to - 133) < 1e-9)
        } else {
            Issue.record("no LINE")
        }
        if let line = fitted.dashedLines.first {
            // Four strokes and three dashes: the point is no dash of its own.
            #expect(line.strokes == plain.identities && line.dashes.count == 3)
            #expect(line.lineType == "PDF_4200_1100_1100_1100")
        } else {
            Issue.record("no report")
        }
        // Marked, the point has the line type with the dashes.
        let marked = try Self.fitted(content, Self.marked)
        #expect(marked.drawing.entities.count == 4)
        #expect(
            DashedLineTests.lineTypes(marked.drawing)
                == Array(repeating: "PDF_4200_1100_1100_1100", count: 4))
        #expect(marked.dashedLines.map(\.entities) == [0..<4])
        // Without the option the point ends the run and stays beside the line.
        let before = try Self.fitted(content, Self.without)
        #expect(before.drawing.entities.count == 2)
        #expect(before.dashedLines.first?.strokes.count == 3)
        #expect(
            DashedLineTests.lineTypes(before.drawing)
                == ["PDF_4200_1100_1100_1100", PDF.continuousLineType])
    }

    @Test("a point a gap past the last dash is a dash cut to nothing: the line ends on it")
    func cutToNothing() throws {
        // Three dashes of 6 with 3 between, from 100 to 124, and a point at 127.
        let content = DashedLineTests.strokes([6, 6, 6, 0], gaps: [3])
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 1)
        if let (from, to) = Self.span(fitted.drawing) {
            #expect(abs(from - 100) < 1e-9 && abs(to - 127) < 1e-9)
        } else {
            Issue.record("no LINE")
        }
        if let line = fitted.dashedLines.first {
            #expect(line.strokes.count == 4 && line.dashes.count == 4)
            #expect(line.dashes.last == 0)
            // The pattern is that of the dashes that are whole.
            #expect(line.lineType == "PDF_2100_1100")
        } else {
            Issue.record("no report")
        }
        let before = try Self.fitted(content, Self.without)
        #expect(before.drawing.entities.count == 2)
        if let (_, to) = Self.span(before.drawing) { #expect(abs(to - 124) < 1e-9) }
        // A polyline whose vertices are all one point is a stroke of no length as well.
        let doubled =
            DashedLineTests.strokes([6, 6, 6], gaps: [3]) + "127 300 m 127 300 l 127 300 l S\n"
        #expect(try Self.fitted(doubled, PDF.ArcFitting()).drawing.counts.polyline == 1)
        let both = try Self.fitted(doubled)
        #expect(both.drawing.entities.count == 1 && both.drawing.counts.polyline == 0)
        #expect(both.dashedLines.first?.strokes.count == 4)
    }

    @Test("a point nearer than a gap past the last dash is where the line ends, and ends the run")
    func endInAGap() throws {
        // Three dashes of 6 with 3 between, from 100 to 124, and a point at 125.5: the
        // pattern stopped half way through a gap.
        let dashes = DashedLineTests.strokes([6, 6, 6], gaps: [3])
        let content = dashes + "125.5 300 m 125.5 300 l S\n"
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 1)
        if let (from, to) = Self.span(fitted.drawing) {
            #expect(abs(from - 100) < 1e-9 && abs(to - 125.5) < 1e-9)
        } else {
            Issue.record("no LINE")
        }
        if let line = fitted.dashedLines.first {
            // The point is an entity of the line and no dash of it.
            #expect(line.strokes.count == 4 && line.dashes.count == 3)
            #expect(line.lineType == "PDF_2100_1100")
            #expect(abs(line.end.x - 125.5 * Self.millimetres) < 1e-9)
        } else {
            Issue.record("no report")
        }
        let marked = try Self.fitted(content, Self.marked)
        #expect(
            DashedLineTests.lineTypes(marked.drawing)
                == Array(repeating: "PDF_2100_1100", count: 4))
        #expect(try Self.fitted(content, Self.without).drawing.entities.count == 2)
        // A point on the start of the line, drawn after it, goes with it and moves nothing.
        let back = try Self.fitted(dashes + "100 300 m 100 300 l S\n")
        #expect(back.drawing.entities.count == 1)
        #expect(back.dashedLines.first?.strokes.count == 4)
        if let (from, to) = Self.span(back.drawing) {
            #expect(abs(from - 100) < 1e-9 && abs(to - 124) < 1e-9)
        }
        // Nothing carries the run on past the point that ends it: dashes that follow at the
        // run's gap from its last dash are a run of their own.
        let strokes = [
            Self.dash(0, from: 0, to: 2), Self.dash(1, from: 3, to: 5),
            Self.dash(2, from: 6, to: 8), Self.point(3, at: 8.4),
            Self.dash(4, from: 9, to: 11), Self.dash(5, from: 12, to: 14),
            Self.dash(6, from: 15, to: 17),
        ]
        let runs = DashRun.find(strokes, tolerance: 0.02, options: .merged, points: true)
        #expect(runs.map(\.entityCount) == [4, 3])
        #expect(runs.first?.closing?.entity == 3 && runs.first?.end == SIMD2(8.4, 0))
        #expect(runs.first?.strokes.count == 3 && runs.first?.pointCount == 1)
        // After one stroke no gap is known, and the point is a dash of nothing a gap on.
        let early = DashRun.find(
            [
                Self.dash(0, from: 0, to: 2), Self.point(1, at: 2.4),
                Self.dash(2, from: 2.8, to: 4.8),
            ],
            tolerance: 0.02, options: .merged, points: true)
        #expect(early.first?.closing == nil && early.first?.strokes.count == 3)
    }

    @Test("a dot of a chain line drawn as a stroke of no length is a dot of the line type")
    func dots() throws {
        // A long dash, a dot, a long dash, a dot, a long dash.
        var content = ""
        for index in 0..<3 {
            content += "\(100 + 20 * index) 300 m \(112 + 20 * index) 300 l S\n"
            if index < 2 { content += "\(116 + 20 * index) 300 m \(116 + 20 * index) 300 l S\n" }
        }
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 1)
        // 12 points are 4.2 mm and 4 are 1.4; the dot is a dash of no length, as in a dash
        // array.
        let name = "PDF_4200_1400_0_1400"
        #expect(name == PDF.lineTypeName(ofDash: [4.2, 1.4, 0, 1.4]))
        #expect(fitted.drawing.entityLineTypes == [name])
        #expect(fitted.drawing.lineType(named: name)?.pattern == [4.2, -1.4, 0, -1.4])
        #expect(fitted.dashedLines.first?.pattern == [4.2, 1.4, 0, 1.4])
        #expect(fitted.dashedLines.first?.dashes.count == 5)
        // Without the option the line is cut at each dot, and nothing is left to recover.
        let before = try Self.fitted(content, Self.without)
        #expect(before.dashedLines.isEmpty && before.drawing.entities.count == 5)
    }

    @Test("two dashes and a point make three; a run needs two strokes that have length")
    func counted() throws {
        // Two dashes alike and the end of the line a gap on.
        let two = try Self.fitted(DashedLineTests.strokes([6, 6, 0], gaps: [3]))
        #expect(two.drawing.entities.count == 1)
        #expect(two.dashedLines.first?.lineType == "PDF_2100_1100")
        // A dash, a point and a dash: a short dash rounded to nothing between two long ones.
        let between = try Self.fitted(DashedLineTests.strokes([6, 0, 6], gaps: [3]))
        #expect(between.dashedLines.first?.lineType == "PDF_2100_1100_0_1100")
        // Two dashes and a point on the end of the second, or nearer than their gap past it:
        // the point is not a third stroke of the pattern, and two strokes are not a run.
        try DashedLineTests.expectSolid(
            DashedLineTests.strokes([6, 6, 0], gaps: [3, 0]), entities: 3)
        try DashedLineTests.expectSolid(
            DashedLineTests.strokes([6, 6, 0], gaps: [3, 1]), entities: 3)
        // A long and a short dash and a point show no length twice, as three lengths do not.
        try DashedLineTests.expectSolid(
            DashedLineTests.strokes([12, 3, 0], gaps: [3]), entities: 3)
        // One stroke and points after it.
        try DashedLineTests.expectSolid(
            DashedLineTests.strokes([6, 0, 0], gaps: [3]), entities: 3)
        try DashedLineTests.expectSolid(
            DashedLineTests.strokes([6, 0, 0, 0, 0, 0], gaps: [3]), entities: 6)
        // A stroke short enough to be one with a point, and points after it: one stroke.
        try DashedLineTests.expectSolid(
            DashedLineTests.strokes([0.05, 0, 0, 0, 0], gaps: [0.06]), entities: 5)
    }

    @Test("a row of points is not a dashed line, with or without a stroke at its start")
    func rowOfPoints() throws {
        // Ten points, 3 apart: the nodes of a dotted grid, or point markers.
        let points = DashedLineTests.strokes(Array(repeating: 0, count: 10), gaps: [3])
        try DashedLineTests.expectSolid(points, entities: 10)
        try DashedLineTests.expectSolid(points, entities: 10, Self.marked)
        // Rows of them, one after the other.
        var grid = ""
        for row in 0..<5 {
            grid += DashedLineTests.strokes(
                Array(repeating: 0, count: 10), gaps: [3], from: P(100, 300 + 3 * Double(row)))
        }
        try DashedLineTests.expectSolid(grid, entities: 50)
        // A point starts no run: before three dashes it is left, and the dashes are a line.
        let leading = try Self.fitted(DashedLineTests.strokes([0, 6, 6, 6], gaps: [3]))
        #expect(leading.drawing.entities.count == 2)
        #expect(leading.dashedLines.first?.strokes.count == 3)
        if let (from, _) = Self.span(leading.drawing, 1) { #expect(abs(from - 103) < 1e-9) }
        // And before two it makes no three.
        try DashedLineTests.expectSolid(
            DashedLineTests.strokes([0, 6, 6], gaps: [3]), entities: 3)
        // Nor do the points and ticks of a scale: a point, a tick, a point, a tick.
        let search = DashRun.find(
            [Self.point(0, at: 0), Self.dash(1, from: 3, to: 9), Self.point(2, at: 12)],
            tolerance: 0.02, options: .merged, points: true)
        #expect(search.isEmpty)
    }

    @Test("a point off the line, at another gap, in another style or after a fill is no dash")
    func notOfTheRun() throws {
        let dashes = DashedLineTests.strokes([6, 6, 6], gaps: [3])
        func stays(_ rest: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            let fitted = try Self.fitted(dashes + rest)
            #expect(fitted.drawing.entities.count == 2, sourceLocation: sourceLocation)
            #expect(fitted.dashedLines.first?.strokes.count == 3, sourceLocation: sourceLocation)
            if let (_, to) = Self.span(fitted.drawing) {
                #expect(abs(to - 124) < 1e-9, sourceLocation: sourceLocation)
            }
        }
        // Where it would be taken.
        #expect(try Self.fitted(dashes + "127 300 m 127 300 l S\n").drawing.entities.count == 1)
        // Off the line by a point (0.35 mm).
        try stays("127 301 m 127 301 l S\n")
        // Two gaps on.
        try stays("130 300 m 130 300 l S\n")
        // Behind the end of the run.
        try stays("121 300 m 121 300 l S\n")
        // In another colour, and in another width.
        try stays("1 0 0 RG\n127 300 m 127 300 l S\n")
        try stays("2 w\n127 300 m 127 300 l S\n")
        // With a fill painted before it.
        try stays("200 400 m 210 400 l 205 410 l f\n127 300 m 127 300 l S\n")
    }

    @Test("a run that is refused with a point keeps the line it is without it")
    func neverLost() throws {
        // Three dashes from 100 to 124 and a point at 127, with lines drawn before them that
        // end on the start of the second dash, on the end of the third and on the point.
        // Without the point one of the four ends inside the run is met; with it three of six,
        // which is what the pieces of a line broken at its crossings look like.
        var content = ""
        for x in [109, 124, 127] { content += "\(x) 300 m \(x) 330 l S\n" }
        content += DashedLineTests.strokes([6, 6, 6, 0], gaps: [3])
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 5)
        #expect(fitted.dashedLines.first?.strokes.count == 3)
        #expect(fitted.dashedLines.first?.entities == 3..<4)
        if let (_, to) = Self.span(fitted.drawing, 3) { #expect(abs(to - 124) < 1e-9) }
        // It is the same as without the option.
        let before = try Self.fitted(content, Self.without)
        #expect(before.drawing.entities.count == 5)
        #expect(before.dashedLines == fitted.dashedLines)
        #expect(before.drawing.entityLineTypes == fitted.drawing.entityLineTypes)
        // A run that is the same strokes and a point after them keeps its name: three dashes
        // and a cut one are plain dashes, and with a point a gap on they still are, where
        // read with the point the cut dash would be a short dash of a period of four.
        let cut = DashedLineTests.strokes([6, 6, 6, 2, 0], gaps: [3])
        let kept = try Self.fitted(cut)
        #expect(kept.drawing.entities.count == 1)
        #expect(kept.dashedLines.first?.strokes.count == 5)
        #expect(kept.dashedLines.first?.lineType == "PDF_2100_1100")
        #expect(
            try Self.fitted(cut, Self.without).dashedLines.first?.lineType == "PDF_2100_1100")
    }

    @Test("a run with a point takes the place of the runs within it, and of no run it cuts")
    func extended() {
        let line = DashRun([
            DashRun.Placed(
                stroke: Self.dash(0, from: 0, to: 1)!, start: SIMD2(0, 0), end: SIMD2(1, 0))
        ])
        func taken(_ shape: DashedLineRecovery.Taken.Shape, _ first: Int, _ count: Int)
            -> DashedLineRecovery.Taken
        {
            DashedLineRecovery.Taken(
                shape: shape, pattern: DashPattern(period: [1], gap: 1), first: first,
                count: count)
        }
        let base = [taken(.line(line), 0, 3), taken(.line(line), 4, 3), taken(.line(line), 10, 4)]
        // It holds the first two runs and the point between them.
        let joined = DashedLineRecovery.extended(
            base, by: [taken(.line(line), 0, 7)], entities: 20)
        #expect(joined.map(\.first) == [0, 10] && joined.map(\.count) == [7, 4])
        // It holds the first run and cuts the second: the runs stay as they were.
        let cutting = DashedLineRecovery.extended(
            base, by: [taken(.line(line), 0, 5)], entities: 20)
        #expect(cutting.map(\.first) == [0, 4, 10] && cutting.map(\.count) == [3, 3, 4])
        // It lies inside a run: that run stays.
        let inside = DashedLineRecovery.extended(
            base, by: [taken(.line(line), 11, 2)], entities: 20)
        #expect(inside.map(\.count) == [3, 3, 4])
        // It shares nothing: one run more.
        let apart = DashedLineRecovery.extended(
            base, by: [taken(.line(line), 7, 3)], entities: 20)
        #expect(apart.map(\.first) == [0, 4, 7, 10])
        // One run and a point after it: the run's pattern stays.
        var ended = line
        ended.strokes[0].joined = [Self.point(3, at: 1)!]
        var withPoint = taken(.line(ended), 0, 4)
        withPoint.pattern = DashPattern(period: [1, 2], gap: 1)
        let named = DashedLineRecovery.extended(base, by: [withPoint], entities: 20)
        #expect(named.map(\.count) == [4, 3, 4])
        #expect(named.first?.pattern == DashPattern(period: [1], gap: 1))
        // Two runs within it: its own pattern.
        var long = taken(.line(ended), 0, 7)
        long.pattern = DashPattern(period: [1, 2], gap: 1)
        #expect(
            DashedLineRecovery.extended(base, by: [long], entities: 20).first?.pattern
                == DashPattern(period: [1, 2], gap: 1))
        // A line does not take the place of an arc within it.
        let strokes = DashedArcTests.chordStrokes(60, radius: 5)
        if let arc = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged).first {
            let overArc = DashedLineRecovery.extended(
                [taken(.arc(arc), 0, 3)], by: [taken(.line(line), 0, 4)], entities: 20)
            #expect(overArc.map(\.count) == [3])
            let arcOverLine = DashedLineRecovery.extended(
                [taken(.line(line), 0, 3)], by: [taken(.arc(arc), 0, 4)], entities: 20)
            #expect(arcOverLine.map(\.count) == [4])
        } else {
            Issue.record("no arc run")
        }
    }

    // MARK: Circles and arcs

    @Test("a circle with every other dash rounded to nothing by the grid is one CIRCLE")
    func roundedDashes() throws {
        // Nine dashes of 20 degrees and nine points in turn, 10 degrees between each two.
        let content = DashedArcTests.strokes(
            Array(repeating: [20, 0], count: 9).flatMap { $0 }, gaps: [10])
        let plain = try Self.fitted(content, PDF.ArcFitting()).drawing
        #expect(plain.entities.count == 18)
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.circle == 1)
        if let arc = fitted.dashedArcs.first {
            #expect(arc.shape == .circle && arc.strokes == plain.identities)
            #expect(arc.dashes.count == 18 && arc.dashes.filter { $0 == 0 }.count == 9)
            #expect(arc.lineType == "PDF_4900_2500_0_2500")
        } else {
            Issue.record("no report")
        }
        // Marked, every stroke and point has the line type.
        let marked = try Self.fitted(content, Self.marked)
        #expect(
            DashedLineTests.lineTypes(marked.drawing)
                == Array(repeating: "PDF_4900_2500_0_2500", count: 18))
        // Without the option each point ends a run, and one dash is no arc.
        let before = try Self.fitted(content, Self.without)
        #expect(before.dashedArcs.isEmpty && before.drawing.entities.count == 18)
    }

    @Test("an arc ends on the point its last dash was cut to, and is an ARC as without it")
    func arcEnd() throws {
        // Six dashes of 20 degrees with 10 between, from 0 to 170, and a point at 180.
        let content = DashedArcTests.strokes([20, 20, 20, 20, 20, 20, 0], gaps: [10])
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.arc == 1)
        if let arc = fitted.dashedArcs.first {
            #expect(arc.strokes.count == 7 && arc.dashes.count == 7)
            #expect(abs(arc.endDeg - 180) < 1e-6)
            #expect(arc.lineType == "PDF_4900_2500")
        } else {
            Issue.record("no report")
        }
        let before = try Self.fitted(content, Self.without)
        #expect(before.drawing.entities.count == 2)
        if let arc = before.dashedArcs.first { #expect(abs(arc.endDeg - 170) < 1e-6) }
        // A point on the end of the last dash goes with it and moves nothing.
        let onEnd = try Self.fitted(
            DashedArcTests.strokes([20, 20, 20, 20, 20, 20, 0], gaps: [10, 10, 10, 10, 10, 0]))
        #expect(onEnd.drawing.entities.count == 1)
        if let arc = onEnd.dashedArcs.first {
            #expect(arc.strokes.count == 7 && arc.dashes.count == 6)
            #expect(abs(arc.endDeg - 170) < 1e-6)
        } else {
            Issue.record("no report")
        }
    }

    @Test("an arc whose pattern stopped in a gap ends on its point, and a circle on its start")
    func arcEndInAGap() throws {
        // Six dashes of 20 degrees with 10 between, from 0 to 170, and a point at 175.
        let six = Array(repeating: 20.0, count: 6)
        let content = DashedArcTests.strokes(six + [0], gaps: [10, 10, 10, 10, 10, 5])
        let fitted = try Self.fitted(content)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.arc == 1)
        if let arc = fitted.dashedArcs.first {
            #expect(arc.strokes.count == 7 && arc.dashes.count == 6)
            #expect(abs(arc.startDeg) < 1e-6 && abs(arc.endDeg - 175) < 1e-6)
        } else {
            Issue.record("no report")
        }
        // Drawn the other way the arc ends on the point all the same.
        let clockwise = try Self.fitted(
            DashedArcTests.strokes(six + [0], gaps: [10, 10, 10, 10, 10, 5], from: 180, way: -1))
        if let arc = clockwise.dashedArcs.first {
            #expect(arc.strokes.count == 7)
            #expect(abs(arc.startDeg - 5) < 1e-6 && abs(arc.endDeg - 180) < 1e-6)
        } else {
            Issue.record("no report")
        }
        // A point off the circle by a point (0.35 mm) is left.
        let off = ArcShapes.point(DashedArcTests.centre, 41, 175)
        let stray =
            DashedArcTests.strokes(six, gaps: [10])
            + "\(FittedDrawingTests.number(off.x)) \(FittedDrawingTests.number(off.y)) m "
            + "\(FittedDrawingTests.number(off.x)) \(FittedDrawingTests.number(off.y)) l S\n"
        let left = try Self.fitted(stray)
        #expect(left.drawing.entities.count == 2 && left.dashedArcs.first?.strokes.count == 6)
        // A circle of twelve dashes and a point where it began.
        let start = ArcShapes.point(DashedArcTests.centre, 40, 0)
        let closed =
            DashedArcTests.circle
            + "\(FittedDrawingTests.number(start.x)) \(FittedDrawingTests.number(start.y)) m "
            + "\(FittedDrawingTests.number(start.x)) \(FittedDrawingTests.number(start.y)) l S\n"
        let circle = try Self.fitted(closed)
        #expect(circle.drawing.entities.count == 1 && circle.drawing.counts.circle == 1)
        #expect(circle.dashedArcs.first?.strokes.count == 13)
        #expect(try Self.fitted(closed, Self.without).drawing.entities.count == 2)
    }

    @Test("a point starts no arc, ends one only ahead of it, and nothing carries on past it")
    func arcGuards() throws {
        let six = Array(repeating: 20.0, count: 6)
        // A point a gap before the first dash stays beside the arc.
        let led = try Self.fitted(DashedArcTests.strokes([0] + six, gaps: [10]))
        #expect(led.drawing.entities.count == 2)
        #expect(led.dashedArcs.first?.strokes.count == 6)
        // A point behind the end of the last dash, at 165 degrees, is not where the arc ends.
        let behind = try Self.fitted(
            DashedArcTests.strokes(six + [0], gaps: [10, 10, 10, 10, 10, -5]))
        #expect(behind.drawing.entities.count == 2)
        if let arc = behind.dashedArcs.first {
            #expect(arc.strokes.count == 6 && abs(arc.endDeg - 170) < 1e-6)
        } else {
            Issue.record("no report")
        }
        // Six dashes, the point that ends them half a gap on, and four dashes more at the
        // gap of the six from the sixth: the point ended the run, and the four are their own.
        let two = try Self.fitted(
            DashedArcTests.strokes(
                six + [0, 20, 20, 20, 20], gaps: [10, 10, 10, 10, 10, 5, 5, 10, 10, 10]))
        #expect(two.dashedArcs.map(\.strokes.count) == [7, 4])
        #expect(two.drawing.entities.count == 2)
    }

    @Test("the search for arcs takes a point only where it is asked to; a point has one end")
    func arcSearch() {
        // Five dashes of 10 degrees and five points in turn, 5 degrees between each two.
        var strokes: [ArcDashStroke?] = []
        for index in 0..<5 {
            let at = 20 * Double(index)
            strokes.append(ArcDashRunTests.stroke(2 * index, from: at, to: at + 10))
            strokes.append(
                ArcDashRunTests.stroke(2 * index + 1, from: at + 15, to: at + 15, step: 0))
        }
        #expect(strokes.compactMap { $0 }.filter(\.isPoint).count == 5)
        #expect(ArcDashRun.find(strokes, tolerance: 0.02, options: .merged).isEmpty)
        let runs = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged, points: true)
        #expect(runs.map(\.count) == [10])
        if let run = runs.first {
            #expect(run.dashes.count == 10 && run.solidDashes == 5 && run.pointCount == 5)
            // Nine starts, and the ends of the five dashes that have length.
            #expect(run.innerEnds.count == 14)
        }
    }

    @Test("a point in what a run leaves open does not close it: the last dash with length does")
    func stillAnArc() throws {
        // Eleven dashes of 21 degrees with 10 between end at 331: 29 degrees are open, 2.9
        // gaps, so an arc. A point at 341 has 19 after it, which two gaps would close.
        let dashes = Array(repeating: 21.0, count: 11)
        let open = try Self.fitted(DashedArcTests.strokes(dashes, gaps: [10]))
        #expect(open.dashedArcs.map(\.shape) == [.arc])
        let fitted = try Self.fitted(DashedArcTests.strokes(dashes + [0], gaps: [10]))
        #expect(fitted.dashedArcs.map(\.shape) == [.arc])
        #expect(fitted.dashedArcs.first?.strokes.count == 12)
        if let arc = fitted.dashedArcs.first { #expect(abs(arc.endDeg - 341) < 1e-6) }
    }

    @Test("three dashes and a point are not a circle or an arc: four must have length")
    func fourWithLength() throws {
        // A long, a short and a long dash round a circle, and a point a gap on.
        let three = DashedArcTests.strokes([30, 8, 30, 0], gaps: [6])
        let fitted = try Self.fitted(three)
        #expect(fitted.dashedArcs.isEmpty)
        #expect(fitted.drawing.entities.count == 4)
        // Four dashes and the point are.
        let four = DashedArcTests.strokes([30, 8, 30, 8, 0], gaps: [6])
        #expect(try Self.fitted(four).dashedArcs.first?.strokes.count == 5)
        // Points alone round a circle are nothing, nor after one dash.
        try DashedArcTests.expectSolid(
            DashedArcTests.strokes(Array(repeating: 0, count: 24), gaps: [15]), entities: 24)
        try DashedArcTests.expectSolid(
            DashedArcTests.strokes([20] + Array(repeating: 0, count: 23), gaps: [10]),
            entities: 24)
    }

    // MARK: The searches

    static let style = DashStroke.Style(layer: "0", colour: 7, width: 0.1)

    static func dash(_ entity: Int, from: Double, to: Double) -> DashStroke? {
        DashStroke(entity: entity, a: SIMD2(from, 0), b: SIMD2(to, 0), style: style)
    }

    static func point(_ entity: Int, at: Double) -> DashStroke? {
        DashStroke(entity: entity, a: SIMD2(at, 0), b: SIMD2(at, 0), style: style)
    }

    @Test("the search for lines takes a point only where it is asked to, and starts none on one")
    func lineSearch() {
        let strokes = [
            Self.dash(0, from: 0, to: 2), Self.dash(1, from: 3, to: 5),
            Self.dash(2, from: 6, to: 8), Self.point(3, at: 8), Self.point(4, at: 9),
            Self.dash(5, from: 10, to: 12), Self.dash(6, from: 13, to: 15),
        ]
        // As before: the points end the run, and two dashes after them are none.
        let before = DashRun.find(strokes, tolerance: 0.02, options: .merged)
        #expect(before.map(\.entityCount) == [3])
        #expect(before.first?.pointCount == 0)
        // With points: one on the end of the third dash, one a gap on, and the run goes on.
        let runs = DashRun.find(strokes, tolerance: 0.02, options: .merged, points: true)
        #expect(runs.map(\.entityCount) == [7] && runs.first?.pointCount == 2)
        if let run = runs.first {
            #expect(run.strokes.count == 6 && run.strokes[2].joined.count == 1)
            #expect(run.dashes == [2, 2, 2, 0, 2, 2])
            #expect(run.gaps.allSatisfy { abs($0 - 1) < 1e-12 })
            // A point has one end: nine ends inside the run, not ten.
            #expect(run.innerEnds.count == 9)
        }
        // A point on the end of the first stroke holds it the way it is turned: the stroke
        // behind it does not carry the run on, and starts its own.
        let held = DashRun.find(
            [
                Self.dash(0, from: 10, to: 12), Self.point(1, at: 12),
                Self.dash(2, from: 7, to: 9), Self.dash(3, from: 4, to: 6),
                Self.dash(4, from: 1, to: 3),
            ], tolerance: 0.02, options: .merged, points: true)
        #expect(held.map(\.entityCount) == [3])
        #expect(held.first?.strokes.first?.stroke.entity == 2)
        // A point a gap before the first dash starts no run: the dashes are the run.
        let led = DashRun.find(
            [
                Self.point(0, at: -1), Self.dash(1, from: 0, to: 2),
                Self.dash(2, from: 3, to: 5), Self.dash(3, from: 6, to: 8),
            ], tolerance: 0.02, options: .merged, points: true)
        #expect(led.map(\.entityCount) == [3])
        #expect(led.first?.strokes.first?.stroke.entity == 1)
    }

    @Test(
        "dashes and points in turn are one run, found in time linear in the strokes",
        .timeLimit(CostGrowth.backstop))
    func searchIsLinear() {
        // A dash from 0 to 1, a point at 2, a dash from 3 to 4, a point at 5, and sixteen times
        // as many of them in the large run as in the small.
        let (growth, runs) = CostGrowth.measure(
            small: 25_000, large: 400_000,
            input: { count -> [DashStroke?] in
                (0..<count).map {
                    let at = 3 * Double($0 / 2)
                    return $0 % 2 == 0
                        ? Self.dash($0, from: at, to: at + 1) : Self.point($0, at: at + 2)
                }
            },
            work: { DashRun.find($0, tolerance: 0.02, options: .merged, points: true) })
        #expect(growth.isLinear, "\(growth)")
        for (found, count) in [(runs.small, 25_000), (runs.large, 400_000)] {
            // The large input is not run where the growth to the small one is not linear.
            guard let found else { continue }
            #expect(found.count == 1)
            #expect(found.first?.strokes.count == count)
        }
    }

    @Test(
        "dashes and points in turn round a circle are one arc, found in linear time",
        .timeLimit(CostGrowth.backstop))
    func arcSearchIsLinear() {
        // Dashes of one chord and points, round two thirds of a circle that grows with them.
        func round(_ count: Int) -> [ArcDashStroke?] {
            let unit = 240 / Double(count)
            return (0..<count).map { index -> ArcDashStroke? in
                let at = 3 * Double(index / 2) + (index % 2 == 0 ? 0 : 2)
                let a = ArcShapes.point(P(0, 0), Double(count) / 16, at * unit)
                let b = ArcShapes.point(
                    P(0, 0), Double(count) / 16, (at + (index % 2 == 0 ? 1 : 0)) * unit)
                return ArcDashStroke(
                    .line(a: DXF.Point(a.x, a.y), b: DXF.Point(b.x, b.y), layer: "0", color: 7),
                    index: index, width: 0.1)
            }
        }
        let sizes = (small: 20_000, large: 320_000)
        let (growth, arcs) = CostGrowth.measure(
            small: sizes.small, large: sizes.large, input: round,
            work: { ArcDashRun.find($0, tolerance: 0.02, options: .merged, points: true) })
        #expect(growth.isLinear, "\(growth)")
        for (found, count) in [(arcs.small, sizes.small), (arcs.large, sizes.large)] {
            // The large input is not run where the growth to the small one is not linear.
            guard let found else { continue }
            #expect(found.count == 1)
            #expect(found.first?.count == count && found.first?.solidDashes == count / 2)
        }
        // Without the points each dash ends its run, and there is no arc.
        let (without, none) = CostGrowth.measure(
            small: sizes.small, large: sizes.large, input: round,
            work: { ArcDashRun.find($0, tolerance: 0.02, options: .merged) })
        #expect(without.isLinear, "\(without)")
        #expect(none.small.isEmpty && none.large?.isEmpty != false)
    }

    @Test(
        "points in a row on the end of one stroke are passed in time linear in the points",
        .timeLimit(CostGrowth.backstop))
    func pointsOnOneStrokeAreLinear() {
        // One dash from 0 to 1 and every stroke after it a point on its end: no run, since
        // one stroke has length, and each point joined to the dash without copying the rest.
        let (growth, runs) = CostGrowth.measure(
            small: 20_000, large: 320_000,
            input: { count -> [DashStroke?] in
                (0..<count).map { $0 == 0 ? Self.dash(0, from: 0, to: 1) : Self.point($0, at: 1) }
            },
            work: { DashRun.find($0, tolerance: 0.02, options: .merged, points: true) })
        #expect(growth.isLinear, "\(growth)")
        #expect(runs.small.isEmpty && runs.large?.isEmpty != false)
    }
}
