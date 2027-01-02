import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Dashed circles and arcs that a writer draws dash by dash.
///
/// A writer that does not use the dash operator and flattens its curves draws each dash of a
/// hidden circle as a short solid polyline. The typed read can take such a run for the one
/// circle or arc it is, and must not take short strokes that only stand round a circle for one.
@Suite("Dashed circles and arcs drawn as strokes")
struct DashedArcTests {
    typealias P = ArcShapes.P

    static let millimetres = 25.4 / 72
    static let merged = PDF.ArcFitting(dashedLines: .merged)
    static let marked = PDF.ArcFitting(dashedLines: .marked)
    static let centre = P(300, 400)

    /// The content of strokes round a circle from `start` degrees.
    ///
    /// `dashes` are the angles they sweep, in degrees, and `gaps` what is skipped after each
    /// (one gap for all of them, or one for each). A negative `way` goes clockwise. Each stroke
    /// is a polyline with a vertex on the circle every `step` degrees, a path of its own unless
    /// `onePath`.
    static func strokes(
        _ dashes: [Double], gaps: [Double], centre: P = centre, radius: Double = 40,
        from start: Double = 0, way: Double = 1, step: Double = 4, onePath: Bool = false
    ) -> String {
        var at = start
        var out = ""
        for (index, dash) in dashes.enumerated() {
            let chords = max(1, Int((dash / step).rounded(.up)))
            for vertex in 0...chords {
                let angle = at + way * dash * Double(vertex) / Double(chords)
                let p = ArcShapes.point(centre, radius, angle)
                out += "\(FittedDrawingTests.number(p.x)) \(FittedDrawingTests.number(p.y)) "
                out += vertex == 0 ? "m " : "l "
            }
            if !onePath { out += "S\n" }
            let gap = gaps.count == 1 ? gaps[0] : (index < gaps.count ? gaps[index] : 0)
            at += way * (dash + gap)
        }
        return out + (onePath ? "S\n" : "")
    }

    /// Twelve dashes of 20 degrees with 10 between them: a whole circle.
    static let circle = strokes(Array(repeating: 20, count: 12), gaps: [10])

    /// Twelve dashes of a wide arc, each a single chord: a radius of 3000 points.
    static let wide = strokes(
        Array(repeating: 0.12, count: 12), gaps: [0.06], centre: P(300, -2700), radius: 3000,
        from: 89)

    /// Checks that `content` is `count` solid entities, with nothing recovered.
    static func expectSolid(
        _ content: String, entities count: Int, _ options: PDF.ArcFitting = merged
    ) throws {
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(options)
        #expect(fitted.dashedArcs.isEmpty && fitted.dashedLines.isEmpty)
        #expect(fitted.drawing.entities.count == count)
        #expect(
            DashedLineTests.lineTypes(fitted.drawing).allSatisfy { $0 == PDF.continuousLineType })
    }

    // MARK: Recovered

    @Test("a circle drawn as twelve dashes is one CIRCLE with the pattern's line type")
    func dashedCircle() throws {
        let page = try FittedDrawingTests.page(Self.circle)
        let plain = page.fittedDrawing().drawing
        #expect(plain.entities.count == 12 && plain.counts.polyline == 12)
        let fitted = page.fittedDrawing(Self.merged)
        let drawing = fitted.drawing
        // 20 degrees of a 40 point radius are 4.926 mm and 10 are 2.463: 4.9 and 2.5.
        let name = "PDF_4900_2500"
        #expect(drawing.entities.count == 1)
        #expect(drawing.counts.circle == 1 && drawing.counts.polyline == 0)
        #expect(drawing.entityLineTypes == [name])
        #expect(drawing.lineType(named: name)?.pattern == [4.9, -2.5])
        if case .circle(let centre, let radius, let layer, _) = drawing.entities[0] {
            #expect(abs(centre.x - 300 * Self.millimetres) < 1e-6)
            #expect(abs(centre.y - 400 * Self.millimetres) < 1e-6)
            #expect(abs(radius - 40 * Self.millimetres) < 1e-6)
            #expect(layer == "0")
        } else {
            Issue.record("the run did not become a CIRCLE")
        }
        #expect(
            drawing.identity(ofEntityAt: 0).locator
                == plain.identity(ofEntityAt: 0).locator + ":FITTED")
        // Its report is among the dashed arcs, not among the fits or the dashed lines.
        #expect(fitted.fits.isEmpty && fitted.dashedLines.isEmpty)
        #expect(fitted.dashedArcs.count == 1)
        if let arc = fitted.dashedArcs.first {
            #expect(arc.entities == 0..<1 && arc.shape == .circle)
            #expect(arc.startDeg == 0 && arc.endDeg == 360 && arc.sweepDeg == 360)
            #expect(arc.strokes == plain.identities)
            #expect(arc.dashes.count == 12 && arc.lineType == name)
            #expect(arc.dashes.allSatisfy { abs($0 - 4.9262) < 1e-3 })
            #expect(abs(arc.gap - 2.4631) < 1e-3)
            #expect(arc.pattern == [4.9, 2.5] && arc.maxResidual < 1e-6)
            #expect(abs(arc.length - 2 * .pi * 40 * Self.millimetres) < 1e-6)
        }
    }

    @Test("a chain line round a third of a circle is one ARC, whichever way it was drawn")
    func chainArc() throws {
        for way in [1.0, -1.0] {
            // Counterclockwise from 30 to 150 degrees, or clockwise from 150 down to 30.
            let content = Self.strokes(
                [30, 5, 30, 5, 30], gaps: [5], from: way > 0 ? 30 : 150, way: way)
            let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
            let drawing = fitted.drawing
            // 30 degrees are 7.389 mm and 5 are 1.232.
            let name = "PDF_7400_1200_1200_1200"
            #expect(drawing.entities.count == 1 && drawing.counts.arc == 1)
            #expect(drawing.entityLineTypes == [name])
            if case .arc(let centre, let radius, let start, let end, _, _) = drawing.entities[0] {
                #expect(abs(centre.x - 300 * Self.millimetres) < 1e-6)
                #expect(abs(radius - 40 * Self.millimetres) < 1e-6)
                #expect(abs(start - 30) < 1e-6 && abs(end - 150) < 1e-6)
            } else {
                Issue.record("the run did not become an ARC")
            }
            if let arc = fitted.dashedArcs.first {
                #expect(arc.shape == .arc && arc.strokes.count == 5)
                #expect(abs(arc.startDeg - 30) < 1e-6 && abs(arc.endDeg - 150) < 1e-6)
                #expect(abs(arc.sweepDeg - 120) < 1e-6)
                #expect(arc.pattern == [7.4, 1.2, 1.2, 1.2])
            } else {
                Issue.record("no report")
            }
        }
    }

    @Test("marked: the strokes keep their entities and identities and take the line type")
    func markedStrokes() throws {
        let page = try FittedDrawingTests.page(Self.circle)
        let plain = page.fittedDrawing().drawing
        let fitted = page.fittedDrawing(Self.marked)
        #expect(
            FittedDrawingTests.described(fitted.drawing) == FittedDrawingTests.described(plain))
        #expect(fitted.drawing.counts.polyline == 12 && fitted.drawing.counts.circle == 0)
        #expect(fitted.drawing.entityLineTypes == Array(repeating: "PDF_4900_2500", count: 12))
        #expect(fitted.dashedArcs.map(\.entities) == [0..<12])
        #expect(fitted.dashedArcs.first?.shape == .circle)
    }

    @Test("off by default, and off for arcs alone where the option says so")
    func off() throws {
        let page = try FittedDrawingTests.page(Self.circle)
        #expect(PDF.DashRecovery.merged.arcs && PDF.DashRecovery().arcs)
        for drawing in [page.drawing(), page.fittedDrawing().drawing] {
            #expect(drawing.entities.count == 12)
            #expect(
                DashedLineTests.lineTypes(drawing).allSatisfy { $0 == PDF.continuousLineType })
        }
        #expect(page.fittedDrawing().dashedArcs.isEmpty)
        try Self.expectSolid(
            Self.circle, entities: 12,
            PDF.ArcFitting(dashedLines: PDF.DashRecovery(mode: .merged, arcs: false)))
        // The recovery changes nothing of drawing().
        let before = FittedDrawingTests.described(page.drawing())
        _ = page.fittedDrawing(Self.merged)
        #expect(FittedDrawingTests.described(page.drawing()) == before)
    }

    @Test("dashes that stop short of going round are an ARC, not a CIRCLE")
    func notClosed() throws {
        // Ten of the twelve dashes: 290 degrees drawn, 70 left, far more than a gap.
        let content = Self.strokes(Array(repeating: 20, count: 10), gaps: [10])
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.counts.arc == 1 && fitted.drawing.counts.circle == 0)
        if let arc = fitted.dashedArcs.first {
            #expect(arc.shape == .arc)
            #expect(abs(arc.startDeg) < 1e-6 && abs(arc.endDeg - 290) < 1e-6)
        }
    }

    @Test("up to two gaps left open is a CIRCLE, and more than two an ARC")
    func circleBound() throws {
        // Eleven dashes of 20 degrees with 10 between, and a twelfth cut short: cut to 11
        // degrees it leaves 19 degrees of the circle, 1.9 gaps, and cut to 8 it leaves 2.2.
        func shape(last: Double) throws -> [PDF.ArcFit.Shape] {
            let content = Self.strokes(Array(repeating: 20, count: 11) + [last], gaps: [10])
            return try FittedDrawingTests.page(content).fittedDrawing(Self.merged).dashedArcs
                .map(\.shape)
        }
        #expect(try shape(last: 20) == [.circle])
        #expect(try shape(last: 11) == [.circle])
        #expect(try shape(last: 8) == [.arc])
        #expect(DashedLineRecovery.circleGaps == 2)
    }

    @Test("the subpaths of one path, and dashes of one chord each, are dashes all the same")
    func onePathAndChords() throws {
        let onePath = Self.strokes(Array(repeating: 20, count: 12), gaps: [10], onePath: true)
        #expect(
            try FittedDrawingTests.page(onePath).fittedDrawing(Self.merged).drawing.counts.circle
                == 1)
        // Each dash a single chord of 4 degrees: a LINE, its middle 0.009 mm inside the circle.
        let chords = Self.strokes(Array(repeating: 4, count: 45), gaps: [4])
        let page = try FittedDrawingTests.page(chords)
        #expect(page.fittedDrawing().drawing.counts.line == 45)
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.circle == 1)
        #expect(fitted.drawing.counts.line == 0 && fitted.dashedLines.isEmpty)
    }

    @Test("a circle drawn in two halves, a dash cut in two at the seam, is one CIRCLE")
    func seam() throws {
        // From 0 to 180 degrees and from 180 to 360: half a dash, five dashes and half a dash
        // each, so the dash across 180 degrees is two strokes that meet there.
        let half: [Double] = [10, 20, 20, 20, 20, 20, 10]
        let gaps: [Double] = [10, 10, 10, 10, 10, 10, 0, 10, 10, 10, 10, 10, 10]
        let page = try FittedDrawingTests.page(Self.strokes(half + half, gaps: gaps))
        #expect(page.fittedDrawing().drawing.entities.count == 14)
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.circle == 1)
        if let arc = fitted.dashedArcs.first {
            #expect(arc.shape == .circle && arc.strokes.count == 14)
            // Thirteen dashes: the two strokes that meet are one, of the pattern's length.
            #expect(arc.dashes.count == 13)
            #expect(abs(arc.dashes[6] - 4.9262) < 1e-3 && abs(arc.dashes[0] - 2.4631) < 1e-3)
            #expect(arc.lineType == "PDF_4900_2500")
        } else {
            Issue.record("no report")
        }
        // Marked, all fourteen strokes are its entities.
        let marked = page.fittedDrawing(Self.marked)
        #expect(marked.dashedArcs.map(\.entities) == [0..<14])
    }

    @Test("two halves that each end on a whole dash are two ARCs: the dashes that meet are two")
    func halvesWithTheirOwnPattern() throws {
        // A long, a short, a long, a short and a long dash to each half: at 180 degrees two
        // long dashes meet, and one dash of their length together is no dash of the pattern.
        let half: [Double] = [35, 10, 35, 10, 35]
        let gaps: [Double] = [13.75, 13.75, 13.75, 13.75, 0, 13.75, 13.75, 13.75, 13.75]
        let page = try FittedDrawingTests.page(Self.strokes(half + half, gaps: gaps))
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 2 && fitted.drawing.counts.arc == 2)
        #expect(fitted.dashedArcs.map(\.strokes.count) == [5, 5])
        if fitted.dashedArcs.count == 2 {
            let (first, second) = (fitted.dashedArcs[0], fitted.dashedArcs[1])
            // The fitted circle is the drawn one to a rounding, so 0 degrees may read as 360.
            #expect(abs(cos(first.startDeg * .pi / 180) - 1) < 1e-9)
            #expect(abs(first.endDeg - 180) < 1e-6 && abs(first.sweepDeg - 180) < 1e-6)
            #expect(abs(second.startDeg - 180) < 1e-6 && abs(second.sweepDeg - 180) < 1e-6)
        }
    }

    @Test("a straight dashed line that runs into a dashed arc is a LINE and an ARC")
    func lineIntoArc() throws {
        // Four dashes along y = 300, then four round a circle the line is tangent to, the
        // gap between the last dash of the line and the first of the arc the same as the rest.
        let line = DashedLineTests.strokes([10, 10, 10, 10], gaps: [5], from: P(100, 300))
        let turn = 10.0 / 40 * 180 / .pi
        let arc = Self.strokes(
            Array(repeating: turn, count: 4), gaps: [turn / 2], centre: P(160, 260), from: 90,
            way: -1)
        let fitted = try FittedDrawingTests.page(line + arc).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 2)
        #expect(fitted.drawing.counts.line == 1 && fitted.drawing.counts.arc == 1)
        #expect(fitted.dashedLines.first?.strokes.count == 4)
        #expect(fitted.dashedArcs.first?.strokes.count == 4)
        if let found = fitted.dashedArcs.first {
            #expect(abs(found.radius - 40 * Self.millimetres) < 1e-6)
            #expect(abs(found.endDeg - 90) < 1e-6)
        }
    }

    @Test("two dashed circles drawn one after the other are two circles")
    func twoCircles() throws {
        let content =
            Self.circle
            + Self.strokes(Array(repeating: 20, count: 12), gaps: [10], radius: 60)
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 2 && fitted.drawing.counts.circle == 2)
        #expect(fitted.dashedArcs.map(\.entities) == [0..<1, 1..<2])
        let radii = fitted.dashedArcs.map(\.radius)
        #expect(abs(radii[0] - 40 * Self.millimetres) < 1e-6)
        #expect(abs(radii[1] - 60 * Self.millimetres) < 1e-6)
    }

    @Test("a wide arc whose dashes lie three at a time along a line is one ARC, not lines")
    func wideArc() throws {
        // Twelve dashes of 0.12 degrees on a radius of 3000 points: any four are straight to
        // the tolerance (they rise 0.018 mm), and the twelve rise 0.18 mm.
        let content = Self.wide
        let page = try FittedDrawingTests.page(content)
        let lines = page.fittedDrawing(
            PDF.ArcFitting(dashedLines: PDF.DashRecovery(mode: .merged, arcs: false)))
        #expect(lines.dashedLines.count > 1 && lines.dashedArcs.isEmpty)
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.dashedLines.isEmpty && fitted.dashedArcs.count == 1)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.arc == 1)
        if let arc = fitted.dashedArcs.first {
            #expect(arc.strokes.count == 12)
            #expect(abs(arc.radius - 3000 * Self.millimetres) < 0.05 * arc.radius)
        }
    }

    @Test("fits, chains, ellipses, lines and arcs keep their entities through several merges")
    func reportsMove() throws {
        let round = ArcShapes.bezierArc(
            centre: P(120, 600), radius: 40, from: 0, sweep: 360, curves: 4)
        let ellipse = ArcShapes.ellipseCurves(centre: P(450, 650), a: 90, b: 54)
        let wave = "100 100 m 120 140 160 140 180 100 c 200 60 240 60 260 100 c S\n"
        let content =
            Self.circle
            + "\(FittedDrawingTests.operators(round)) S\n"
            + DashedLineTests.strokes([12, 3, 12, 3, 12], gaps: [3], from: P(100, 250))
            + Self.strokes([30, 5, 30, 5, 30], gaps: [5], centre: P(450, 250), from: 30)
            + "\(FittedDrawingTests.operators(ellipse)) S\n"
            + Self.strokes(Array(repeating: 20, count: 12), gaps: [10], radius: 60)
            + wave
        let page = try FittedDrawingTests.page(content)
        // Without the recovery: 12 strokes, the circle, 5, 5, the ellipse, 12, the spline.
        let plain = page.fittedDrawing()
        #expect(plain.drawing.entities.count == 37)
        #expect(plain.fits.map(\.entityIndex) == [12])
        #expect(plain.ellipses.map(\.entityIndex) == [23])
        #expect(plain.chains.map(\.entityIndex) == [36])
        let fitted = page.fittedDrawing(Self.merged)
        let drawing = fitted.drawing
        #expect(drawing.entities.count == 7)
        #expect(fitted.dashedArcs.map(\.entities) == [0..<1, 3..<4, 5..<6])
        #expect(fitted.dashedArcs.map(\.shape) == [.circle, .arc, .circle])
        #expect(fitted.dashedLines.map(\.entities) == [2..<3])
        #expect(fitted.fits.map(\.entityIndex) == [1])
        #expect(fitted.ellipses.map(\.entityIndex) == [4])
        #expect(fitted.chains.map(\.entityIndex) == [6])
        #expect(fitted.fit(atEntity: 1)?.shape == .circle)
        #expect(fitted.fit(atEntity: 0) == nil && fitted.fit(atEntity: 5) == nil)
        let kinds = drawing.entities.map(\.typeName)
        #expect(kinds == ["CIRCLE", "CIRCLE", "LINE", "ARC", "ELLIPSE", "CIRCLE", "SPLINE"])
        #expect(drawing.counts.circle == 3 && drawing.counts.arc == 1)
        #expect(drawing.counts.line == 1 && drawing.counts.polyline == 0)
        #expect(drawing.identities.count == 7 && drawing.entityLineTypes.count == 7)
        // Each report names the strokes it replaced, and each merged entity its first stroke.
        #expect(fitted.dashedArcs.map(\.strokes.count) == [12, 5, 12])
        for arc in fitted.dashedArcs {
            #expect(
                drawing.identity(ofEntityAt: arc.entities.lowerBound).locator
                    == arc.strokes[0].locator + ":FITTED")
            #expect(drawing.entityLineTypes[arc.entities.lowerBound] == arc.lineType)
        }
        #expect(fitted.dashedArcs[0].strokes == Array(plain.drawing.identities[0..<12]))
        #expect(fitted.dashedArcs[1].strokes == Array(plain.drawing.identities[18..<23]))
        #expect(fitted.dashedArcs[2].strokes == Array(plain.drawing.identities[24..<36]))
        // Marked, nothing moves.
        let marked = page.fittedDrawing(Self.marked)
        #expect(marked.drawing.entities.count == 37)
        #expect(marked.fits.map(\.entityIndex) == [12])
        #expect(marked.ellipses.map(\.entityIndex) == [23])
        #expect(marked.chains.map(\.entityIndex) == [36])
        #expect(marked.dashedArcs.map(\.entities) == [0..<12, 18..<23, 24..<36])
        #expect(marked.dashedLines.map(\.entities) == [13..<18])
    }

    // MARK: Not recovered

    @Test("a straight dashed line is a LINE, and a row too flat to show its circle is no arc")
    func straight() throws {
        let line = DashedLineTests.strokes([6, 6, 6, 6, 6, 6], gaps: [3])
        let fitted = try FittedDrawingTests.page(line).fittedDrawing(Self.merged)
        #expect(fitted.dashedArcs.isEmpty && fitted.dashedLines.count == 1)
        // Six dashes on a radius of 30,000 points rise 0.004 mm off their chord: a line.
        let flat = Self.strokes(
            Array(repeating: 0.012, count: 6), gaps: [0.006], centre: P(300, -29_700),
            radius: 30_000, from: 89.95, step: 1)
        let other = try FittedDrawingTests.page(flat).fittedDrawing(Self.merged)
        #expect(other.dashedArcs.isEmpty && other.dashedLines.count == 1)
        #expect(other.drawing.counts.line == 1)
    }

    @Test("short marks that stand across a circle, as round a ring of holes, are not dashes")
    func radialMarks() throws {
        var content = ""
        for index in 0..<12 {
            let a = ArcShapes.point(Self.centre, 38, Double(index) * 30)
            let b = ArcShapes.point(Self.centre, 42, Double(index) * 30)
            content += "\(a.x) \(a.y) m \(b.x) \(b.y) l S\n"
        }
        try Self.expectSolid(content, entities: 12)
    }

    @Test("marks along a pitch circle, one at each hole, are too far apart to be dashes")
    func holeMarks() throws {
        // Eight marks of 6 degrees along the circle, 39 degrees between them: evenly spaced
        // and of one length, as dashes are, with gaps six times as long as the marks.
        let content = Self.strokes(Array(repeating: 6, count: 8), gaps: [39])
        try Self.expectSolid(content, entities: 8)
        // A recovery told to allow such gaps takes them, so the gap's bound is what refuses.
        var wide = PDF.DashRecovery.merged
        wide.maximumGapRatio = 10
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(
            PDF.ArcFitting(dashedLines: wide))
        #expect(fitted.dashedArcs.count == 1)
    }

    @Test("the lines of a knurl or a hatch round a ring, each across the circle, are not dashes")
    func slantedMarks() throws {
        // Twenty-four short lines at 45 degrees to the circle, their middles on it.
        var content = ""
        for index in 0..<24 {
            let angle = Double(index) * 15
            let a = ArcShapes.point(Self.centre, 38.5, angle - 2)
            let b = ArcShapes.point(Self.centre, 41.5, angle + 2)
            content += "\(a.x) \(a.y) m \(b.x) \(b.y) l S\n"
        }
        try Self.expectSolid(content, entities: 24)
    }

    @Test("dashes stroked with a dash array already have their line type and are left alone")
    func alreadyDashed() throws {
        let content = "[6 2] 0 d\n" + Self.circle
        let page = try FittedDrawingTests.page(content)
        let plain = page.fittedDrawing()
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.dashedArcs.isEmpty && fitted.drawing.entities.count == 12)
        #expect(
            DashedLineTests.lineTypes(fitted.drawing) == DashedLineTests.lineTypes(plain.drawing))
        #expect(
            DashedLineTests.lineTypes(plain.drawing).allSatisfy {
                $0 != PDF.continuousLineType
            })
    }

    @Test("dashes that go round a circle twice are not taken: once round is all a run may go")
    func twiceRound() throws {
        let content = Self.strokes(Array(repeating: 20, count: 26), gaps: [10])
        try Self.expectSolid(content, entities: 26)
    }

    @Test("the sides of a polygon with its corners cut are not dashes: a chord is not an arc")
    func polygonSides() throws {
        // Eight straight sides of 30 degrees with 15 between: every end is on the circle, and
        // the middle of each side is 0.48 mm inside it.
        let content = Self.strokes(Array(repeating: 30, count: 8), gaps: [15], step: 30)
        try Self.expectSolid(content, entities: 8)
        // The same sides drawn round the circle are a dashed circle.
        let round = Self.strokes(Array(repeating: 30, count: 8), gaps: [15])
        #expect(
            try FittedDrawingTests.page(round).fittedDrawing(Self.merged).dashedArcs.count == 1)
    }

    @Test("unequal gaps: short arcs round a circle that are not evenly spaced are not dashes")
    func unequalGaps() throws {
        let content = Self.strokes(
            Array(repeating: 20, count: 8), gaps: [10, 14, 10, 18, 10, 12, 16, 10])
        try Self.expectSolid(content, entities: 8)
    }

    @Test("the tips of gear teeth are not dashes: their ends are met by the flanks")
    func gearTeeth() throws {
        // Twelve tip lands of 12 degrees with 18 between, then a flank at each end of each.
        var content = Self.strokes(Array(repeating: 12, count: 12), gaps: [18])
        for index in 0..<12 {
            for edge in [0.0, 12.0] {
                let a = ArcShapes.point(Self.centre, 40, Double(index) * 30 + edge)
                let b = ArcShapes.point(Self.centre, 34, Double(index) * 30 + edge)
                content += "\(a.x) \(a.y) m \(b.x) \(b.y) l S\n"
            }
        }
        try Self.expectSolid(content, entities: 36)
        // Without the flanks the same lands are a dashed circle.
        let alone = Self.strokes(Array(repeating: 12, count: 12), gaps: [18])
        #expect(
            try FittedDrawingTests.page(alone).fittedDrawing(Self.merged).dashedArcs.count == 1)
    }

    @Test("a solid circle under the dashes, along them, does not stop the recovery")
    func overSolidCircle() throws {
        let under = ArcShapes.bezierArc(centre: Self.centre, radius: 40)
        let content = "\(FittedDrawingTests.operators(under)) S\n" + Self.circle
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 2 && fitted.drawing.counts.circle == 2)
        #expect(fitted.fits.map(\.entityIndex) == [0])
        #expect(fitted.dashedArcs.map(\.entities) == [1..<2])
    }

    @Test("strokes in two colours, or with a fill painted between them, are not one run")
    func brokenRuns() throws {
        // Two dashes in black, two in red, two in black: no three of one style in a row.
        var colours = ""
        for (index, colour) in ["0 0 0", "1 0 0", "0 0 0"].enumerated() {
            colours +=
                "\(colour) RG\n"
                + Self.strokes([20, 20], gaps: [10], from: Double(index) * 60)
        }
        try Self.expectSolid(colours, entities: 6)
        // A filled square after every second dash.
        var filled = ""
        for index in 0..<6 {
            filled += Self.strokes([20, 20], gaps: [10], from: Double(index) * 60)
            filled += "500 700 m 510 700 l 510 710 l 500 710 l f\n"
        }
        try Self.expectSolid(filled, entities: 12)
    }

    @Test("three dashes are a line and not yet a circle; lengths with no period are neither")
    func fewOrNoPattern() throws {
        // A long, a short and a long: a chain line along a line, too few round a circle.
        let three = Self.strokes([30, 8, 30], gaps: [6])
        try Self.expectSolid(three, entities: 3)
        let asked = PDF.ArcFitting(
            dashedLines: PDF.DashRecovery(mode: .merged, minimumArcDashes: 3))
        #expect(try FittedDrawingTests.page(three).fittedDrawing(asked).dashedArcs.count == 1)
        #expect(PDF.DashRecovery.merged.minimumArcDashes == 4)
        // Four are enough.
        let four = Self.strokes([30, 8, 30, 8], gaps: [6])
        #expect(
            try FittedDrawingTests.page(four).fittedDrawing(Self.merged).dashedArcs.count == 1)
        // Five lengths that do not repeat.
        try Self.expectSolid(Self.strokes([20, 12, 31, 9, 25], gaps: [8]), entities: 5)
    }

    @Test("a few specks closer together than the tolerance can tell are not a circle")
    func tinyRadius() throws {
        // A radius of 0.03 mm, under three tolerances of 0.02 mm.
        let content = Self.strokes(
            Array(repeating: 60, count: 4), gaps: [30], radius: 0.085, step: 20)
        try Self.expectSolid(content, entities: 4)
        // The bound is three tolerances: 0.055 mm is under it and 0.065 mm over.
        func run(_ radius: Double) -> ArcDashRun? {
            ArcDashRunTests.run(ArcDashRunTests.dashes(4, dash: 50, gap: 25, radius: radius))
        }
        #expect(run(0.055) == nil)
        #expect(run(0.065) != nil)
    }

    @Test("the lands of a round with flats, the flats drawn after them, are not dashes")
    func landsAndFlats() throws {
        // Six lands of 30 degrees, then the six flats that join the end of each land to the
        // start of the next: a flat ends on the lands' circle at both ends and is a chord of
        // it, 0.48 mm inside at its middle, so the ends of the lands are met.
        var content = Self.strokes(Array(repeating: 30, count: 6), gaps: [30])
        for index in 0..<6 {
            let a = ArcShapes.point(Self.centre, 40, Double(index) * 60 + 30)
            let b = ArcShapes.point(Self.centre, 40, Double(index) * 60 + 60)
            content += "\(FittedDrawingTests.number(a.x)) \(FittedDrawingTests.number(a.y)) m "
            content += "\(FittedDrawingTests.number(b.x)) \(FittedDrawingTests.number(b.y)) l S\n"
        }
        try Self.expectSolid(content, entities: 12)
        // Without the flats the lands are a dashed circle, so it is the flats that refuse.
        let lands = Self.strokes(Array(repeating: 30, count: 6), gaps: [30])
        #expect(
            try FittedDrawingTests.page(lands).fittedDrawing(Self.merged).dashedArcs.count == 1)
    }

    @Test("dashes that bend too little to fix their radius against the page's grid are no arc")
    func looseRadius() throws {
        // Five dashes over 16 degrees of a 50 mm circle, on a page rounded to 0.05 mm: they
        // rise 0.49 mm off their chord, and the grid leaves the radius loose by a millimetre
        // or more.
        var entities: [DXF.Entity] = []
        for index in 0..<5 {
            let from = 80 + 3.4 * Double(index)
            let vertices = [0.0, 1.2, 2.4].map { step -> DXF.PolyVertex in
                let p = ArcShapes.point(P(100, 100), 50, from + step)
                return DXF.PolyVertex(DXF.Point(p.x, p.y))
            }
            entities.append(.polyline(vertices: vertices, closed: false, layer: "0", color: 7))
        }
        func recovered(_ options: PDF.DashRecovery) -> [PDF.DashedArc] {
            var pass = DashedLineRecovery(
                entities: entities,
                identities: entities.indices.map { DXF.Identity(locator: "p1:op\($0):0") },
                lineTypes: Array(repeating: PDF.continuousLineType, count: entities.count),
                widths: Array(repeating: 0.1, count: entities.count),
                counts: DXF.Drawing.Counts())
            var table = LineTypeTable()
            pass.recover(options, step: 0.05, table: &table)
            return pass.arcs
        }
        let allowed = recovered(PDF.DashRecovery(mode: .marked, maximumArcRadiusError: 1))
        #expect(allowed.count == 1)
        if let arc = allowed.first {
            let sigma = arc.radiusSigma
            #expect(sigma > 0.02 * arc.radius && sigma < arc.radius)
        } else {
            Issue.record("no arc, or no radius error")
        }
        #expect(PDF.DashRecovery.marked.maximumArcRadiusError == 0.02)
        #expect(recovered(.marked).isEmpty)
    }

    // MARK: The parts

    @Test("the sums kept as points arrive give the circle the points are on, or none for a line")
    func moments() {
        var sums = CircleMoments()
        #expect(sums.circle == nil)
        for degrees in stride(from: 10.0, through: 70, by: 10) {
            sums.add(ArcShapes.point(P(1200, -340), 25, degrees))
        }
        if let circle = sums.circle {
            #expect(abs(circle.centre.x - 1200) < 1e-6 && abs(circle.centre.y + 340) < 1e-6)
            #expect(abs(circle.radius - 25) < 1e-6)
        } else {
            Issue.record("no circle")
        }
        var line = CircleMoments()
        for step in 0..<10 { line.add(P(100 + 3 * Double(step), 50 + 4 * Double(step))) }
        #expect(line.circle == nil)
    }

    /// Strokes of one chord each, `count` of them evenly round a circle, as the search sees
    /// them.
    static func chordStrokes(_ count: Int, radius: Double) -> [ArcDashStroke?] {
        let style = DashStroke.Style(layer: "0", colour: 7, width: 0.1)
        let each = 360 / Double(count)
        return (0..<count).map { index -> ArcDashStroke? in
            let a = ArcShapes.point(P(0, 0), radius, Double(index) * each)
            let b = ArcShapes.point(P(0, 0), radius, (Double(index) + 0.5) * each)
            return ArcDashStroke(
                .line(a: DXF.Point(a.x, a.y), b: DXF.Point(b.x, b.y), layer: "0", color: 7),
                index: index, width: style.width)
        }
    }

    @Test(
        "the search for arcs does not look at a run again for each stroke it adds",
        .timeLimit(CostGrowth.backstop))
    func searchIsLinear() {
        // Strokes round one circle, sixteen times as many in the large run as in the small, and
        // the circle as much larger: a search that fitted the run again for each stroke would
        // take 256 times as long for them, not sixteen.
        let (growth, runs) = CostGrowth.measure(
            small: 20_000, large: 320_000,
            input: { Self.chordStrokes($0, radius: Double($0) / 16) },
            work: { ArcDashRun.find($0, tolerance: 0.02, options: .merged) })
        #expect(growth.isLinear, "\(growth)")
        for (found, count) in [(runs.small, 20_000), (runs.large, 320_000)] {
            // The large input is not run where the growth to the small one is not linear.
            guard let found else { continue }
            #expect(found.count == 1)
            #expect(found.first?.count == count)
            if let run = found.first {
                #expect(abs(run.circle.radius - Double(count) / 16) < 1e-3)
                #expect(run.gaps.allSatisfy { abs($0 - run.gaps[0]) < 1e-6 })
            }
        }
    }

    @Test(
        "strokes that meet end to start are one dash however many they are, in linear time",
        .timeLimit(CostGrowth.backstop))
    func meetingStrokesAreLinear() {
        // A solid circle and a solid line, each drawn as strokes that start where the one
        // before ended: one dash each, so no dashed arc, and a dash that was copied for each
        // stroke it gained would cost 256 times as much for sixteen times the strokes.
        let style = DashStroke.Style(layer: "0", colour: 7, width: 0.1)
        func strokes(_ points: [P]) -> [ArcDashStroke?] {
            (0..<(points.count - 1)).map { index -> ArcDashStroke? in
                let (a, b) = (points[index], points[index + 1])
                return ArcDashStroke(
                    .line(a: DXF.Point(a.x, a.y), b: DXF.Point(b.x, b.y), layer: "0", color: 7),
                    index: index, width: style.width)
            }
        }
        func round(_ count: Int) -> [ArcDashStroke?] {
            strokes(
                (0...count).map {
                    ArcShapes.point(P(0, 0), Double(count) / 16, Double($0) * 360 / Double(count))
                })
        }
        func along(_ count: Int) -> [ArcDashStroke?] {
            strokes((0...count).map { P(Double($0) * 0.25, 0) })
        }
        for shape in [round, along] {
            let (growth, runs) = CostGrowth.measure(
                small: 20_000, large: 320_000, input: shape,
                work: { ArcDashRun.find($0, tolerance: 0.02, options: .merged) })
            #expect(growth.isLinear, "\(growth)")
            #expect(runs.small.isEmpty && runs.large?.isEmpty != false)
        }
    }

    @Test("a run ends at a stroke that is off its circle, and the stroke starts the next")
    func runEnds() {
        // Six dashes round one circle, then six round another that starts a gap away.
        let style = DashStroke.Style(layer: "0", colour: 7, width: 0.1)
        func dashes(centre: P, radius: Double, from: Double, way: Double, first: Int)
            -> [ArcDashStroke?]
        {
            (0..<6).map { index -> ArcDashStroke? in
                let at = from + way * Double(index) * 15
                let a = ArcShapes.point(centre, radius, at)
                let b = ArcShapes.point(centre, radius, at + way * 10)
                return ArcDashStroke(
                    .line(a: DXF.Point(a.x, a.y), b: DXF.Point(b.x, b.y), layer: "0", color: 7),
                    index: first + index, width: style.width)
            }
        }
        // The first circle ends at 85 degrees; the second, of the same radius and touching it
        // from outside, carries on a gap further along and bends the other way.
        let radius = 1.0
        let join = ArcShapes.point(P(0, 0), radius, 90)
        let other = P(2 * join.x, 2 * join.y)
        let strokes =
            dashes(centre: P(0, 0), radius: radius, from: 0, way: 1, first: 0)
            + dashes(centre: other, radius: radius, from: 265, way: -1, first: 6)
        let runs = ArcDashRun.find(strokes, tolerance: 0.02, options: .merged)
        #expect(runs.count == 2)
        #expect(runs.map(\.count) == [6, 6])
        #expect(runs.map { $0.sweep > 0 } == [true, false])
    }

    @Test("an arc keeps strokes that lines lie wholly within, and gives way to one that does not")
    func settled() throws {
        let page = try FittedDrawingTests.page(Self.wide)
        let drawing = page.fittedDrawing().drawing
        var pass = DashedLineRecovery(
            entities: drawing.entities, identities: drawing.identities,
            lineTypes: drawing.entityLineTypes,
            widths: Array(repeating: 0.1, count: drawing.entities.count), counts: drawing.counts)
        var table = LineTypeTable()
        pass.recover(.marked, step: 0, table: &table)
        #expect(pass.arcs.count == 1 && pass.lines.isEmpty)
        // The runs as they are found, before one is chosen: an arc of all twelve, and lines.
        func taken(_ shape: DashedLineRecovery.Taken.Shape, _ first: Int, _ count: Int)
            -> DashedLineRecovery.Taken
        {
            DashedLineRecovery.Taken(
                shape: shape, pattern: DashPattern(period: [1], gap: 1), first: first,
                count: count)
        }
        let strokes = drawing.entities.indices.map {
            ArcDashStroke(drawing.entities[$0], index: $0, width: 0.1)
        }
        let arc = try #require(
            ArcDashRun.find(strokes, tolerance: 0.02, options: .marked).first)
        let straight = drawing.entities.indices.map {
            DashStroke(drawing.entities[$0], index: $0, width: 0.1, tolerance: 0.02)
        }
        let line = try #require(
            DashRun.find(straight, tolerance: 0.02, options: .marked).first)
        // Lines within the arc's strokes are dropped for it.
        let within = DashedLineRecovery.settled(
            [taken(.line(line), 0, 4), taken(.line(line), 4, 4), taken(.arc(arc), 0, 12)],
            entities: 20)
        #expect(within.count == 1 && within.first?.count == 12)
        // A line that reaches past the arc's last stroke keeps its strokes, and the arc goes.
        let reaching = DashedLineRecovery.settled(
            [taken(.line(line), 0, 4), taken(.line(line), 9, 6), taken(.arc(arc), 0, 12)],
            entities: 20)
        #expect(reaching.map(\.first) == [0, 9] && reaching.map(\.count) == [4, 6])
    }
}
