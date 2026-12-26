import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Dashed ellipses that a writer draws dash by dash.
///
/// A dashed circle seen at an angle is a dashed ellipse, and a writer that does not use the dash
/// operator draws each of its dashes as a short solid polyline. A few of those dashes lie within
/// the tolerance of one circle, so the typed read must not take them for a circular arc: the
/// whole run is one ellipse, and a piece of one is dashes with no circle to its name.
@Suite("Dashed ellipses drawn as strokes")
struct DashedEllipseTests {
    typealias P = ArcShapes.P

    static let millimetres = 25.4 / 72
    static let merged = PDF.ArcFitting(dashedLines: .merged)
    static let marked = PDF.ArcFitting(dashedLines: .marked)
    /// The same with the search for ellipses off: what the read did up to 0.8.0.
    static let circlesOnly = PDF.ArcFitting(
        dashedLines: PDF.DashRecovery(mode: .merged, ellipses: false))
    static let centre = P(300, 400)

    /// An ellipse in page units: its semi-axes, and how far its major axis is turned from the
    /// x axis, in degrees.
    struct Oval {
        var major = 60.0
        var minor = 30.0
        var turn = 20.0
        var centre = DashedEllipseTests.centre

        /// The point at parameter `degrees`, counterclockwise from the major axis.
        func point(_ degrees: Double) -> P {
            let t = degrees * .pi / 180
            let angle = turn * .pi / 180
            let u = major * cos(t)
            let v = minor * sin(t)
            return P(
                centre.x + u * cos(angle) - v * sin(angle),
                centre.y + u * sin(angle) + v * cos(angle))
        }

        /// The parameter, in degrees, that lies `length` further along the ellipse than
        /// `degrees`.
        func parameter(_ length: Double, pastDegrees degrees: Double) -> Double {
            let step = 0.0005
            var t = degrees * .pi / 180
            var left = length
            while left > 0 {
                let middle = t + step / 2
                let speed =
                    (major * major * sin(middle) * sin(middle)
                    + minor * minor * cos(middle) * cos(middle)).squareRoot()
                let piece = speed * step
                if piece >= left {
                    t += step * left / piece
                    break
                }
                left -= piece
                t += step
            }
            return t * 180 / .pi
        }

        /// The length of the whole ellipse.
        var perimeter: Double {
            var sum = 0.0
            let count = 20_000
            for index in 0..<count {
                let t = 2 * Double.pi * (Double(index) + 0.5) / Double(count)
                sum +=
                    (major * major * sin(t) * sin(t) + minor * minor * cos(t) * cos(t))
                    .squareRoot() * 2 * .pi / Double(count)
            }
            return sum
        }
    }

    /// The content of strokes round `oval` from parameter `start`, in degrees.
    ///
    /// `dashes` are what they sweep and `gaps` what is skipped after each (one gap for all of
    /// them, or one for each): degrees of the parameter, or with `byLength` page units along
    /// the ellipse. Each stroke is a path of its own, a polyline of `chords` chords.
    static func strokes(
        _ dashes: [Double], gaps: [Double], on oval: Oval = Oval(), from start: Double = 0,
        byLength: Bool = false, chords: Int = 5
    ) -> String {
        var at = start
        var out = ""
        for (index, dash) in dashes.enumerated() {
            let end = byLength ? oval.parameter(dash, pastDegrees: at) : at + dash
            for vertex in 0...chords {
                let p = oval.point(at + (end - at) * Double(vertex) / Double(chords))
                out += "\(FittedDrawingTests.number(p.x)) \(FittedDrawingTests.number(p.y)) "
                out += vertex == 0 ? "m " : "l "
            }
            out += "S\n"
            let gap = gaps.count == 1 ? gaps[0] : (index < gaps.count ? gaps[index] : 0)
            at = byLength ? oval.parameter(gap, pastDegrees: end) : end + gap
        }
        return out
    }

    /// Twelve dashes of 20 degrees of the parameter with 10 between them: a whole ellipse, a
    /// dashed circle squashed to half its height and turned 20 degrees.
    static let ellipse = strokes(Array(repeating: 20, count: 12), gaps: [10])

    /// Six dashes along the flat side of an ellipse of 60 by 40, from 60 to 120 degrees of its
    /// parameter, even along the curve: one circle passes within 0.016 mm of them all.
    static let flatSide = strokes(
        Array(repeating: 8, count: 6), gaps: [2.58], on: Oval(major: 60, minor: 40, turn: 0),
        from: 60, byLength: true, chords: 4)

    // MARK: Recovered

    @Test("an ellipse drawn as twelve dashes is one ELLIPSE, and no circular arc")
    func dashedEllipse() throws {
        let page = try FittedDrawingTests.page(Self.ellipse)
        let plain = page.fittedDrawing().drawing
        #expect(plain.entities.count == 12 && plain.counts.polyline == 12)
        let fitted = page.fittedDrawing(Self.merged)
        let drawing = fitted.drawing
        // 20 degrees of the circle of the major axis, 60 points, are 7.389 mm and 10 are 3.694.
        let name = "PDF_7400_3700"
        #expect(drawing.entities.count == 1)
        #expect(drawing.counts.ellipse == 1 && drawing.counts.polyline == 0)
        #expect(drawing.counts.arc == 0 && drawing.counts.circle == 0)
        #expect(drawing.entityLineTypes == [name])
        #expect(drawing.lineType(named: name)?.pattern == [7.4, -3.7])
        let turn = 20 * Double.pi / 180
        if case .ellipse(let centre, let axis, let ratio, let start, let end, let layer, _) =
            drawing.entities[0]
        {
            #expect(abs(centre.x - 300 * Self.millimetres) < 1e-5)
            #expect(abs(centre.y - 400 * Self.millimetres) < 1e-5)
            #expect(abs(axis.x - 60 * Self.millimetres * cos(turn)) < 1e-5)
            #expect(abs(axis.y - 60 * Self.millimetres * sin(turn)) < 1e-5)
            #expect(abs(ratio - 0.5) < 1e-6)
            #expect(start == 0 && end == 2 * .pi && layer == "0")
        } else {
            Issue.record("the run did not become an ELLIPSE")
        }
        #expect(
            drawing.identity(ofEntityAt: 0).locator
                == plain.identity(ofEntityAt: 0).locator + ":FITTED")
        // Its report is among the dashed ellipses, and nowhere else.
        #expect(fitted.dashedArcs.isEmpty && fitted.dashedLines.isEmpty)
        #expect(fitted.fits.isEmpty && fitted.ellipses.isEmpty)
        #expect(fitted.dashedEllipses.count == 1)
        if let found = fitted.dashedEllipses.first {
            #expect(found.entities == 0..<1 && found.strokes == plain.identities)
            #expect(abs(found.semiMajor - 60 * Self.millimetres) < 1e-5)
            #expect(abs(found.semiMinor - 30 * Self.millimetres) < 1e-5)
            #expect(abs(found.ratio - 0.5) < 1e-6)
            #expect(found.spacing == .parameter && found.dashes.count == 12)
            #expect(found.dashes.allSatisfy { abs($0 - 7.3892) < 1e-3 })
            #expect(abs(found.gap - 3.6946) < 1e-3)
            #expect(found.pattern == [7.4, 3.7] && found.lineType == name)
            #expect(found.maxResidual < 1e-5)
            // No circle is near: the best one misses a vertex by millimetres.
            #expect(found.circleResidual > 1)
            let tip = found.point(atParameter: 0)
            #expect(abs(tip.x - (300 + 60 * cos(turn)) * Self.millimetres) < 1e-5)
            #expect(abs(tip.y - (400 + 60 * sin(turn)) * Self.millimetres) < 1e-5)
        }
    }

    @Test("marked: the strokes of an ellipse keep their entities and take the line type")
    func markedStrokes() throws {
        let page = try FittedDrawingTests.page(Self.ellipse)
        let plain = page.fittedDrawing().drawing
        let fitted = page.fittedDrawing(Self.marked)
        #expect(
            FittedDrawingTests.described(fitted.drawing) == FittedDrawingTests.described(plain))
        #expect(fitted.drawing.counts.polyline == 12 && fitted.drawing.counts.ellipse == 0)
        #expect(fitted.drawing.entityLineTypes == Array(repeating: "PDF_7400_3700", count: 12))
        #expect(fitted.dashedEllipses.map(\.entities) == [0..<12])
        #expect(fitted.dashedArcs.isEmpty)
    }

    @Test("dashes that are even along the curve, not round its circle, are an ELLIPSE too")
    func evenAlongTheCurve() throws {
        let oval = Oval()
        // Sixteen dashes and sixteen gaps half as long: the whole way round.
        let period = oval.perimeter / 16
        let content = Self.strokes(
            Array(repeating: period * 2 / 3, count: 16), gaps: [period / 3], byLength: true)
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.ellipse == 1)
        #expect(fitted.dashedArcs.isEmpty)
        if let found = fitted.dashedEllipses.first {
            #expect(found.spacing == .length && found.dashes.count == 16)
            #expect(abs(found.gap - period / 3 * Self.millimetres) < 0.02)
            #expect(abs(found.semiMinor - 30 * Self.millimetres) < 1e-5)
        } else {
            Issue.record("no report")
        }
    }

    @Test("six dashes are an ellipse and five are not, and the bound is the caller's to set")
    func fewDashes() throws {
        #expect(PDF.DashRecovery().minimumEllipseDashes == 6)
        // Three quarters as high as it is wide: with so few dashes a flatter one has gaps
        // along it that differ by more than a run's may (`EllipseDashRun.gapGrowth`).
        let oval = Oval(major: 60, minor: 45, turn: 20)
        func ellipses(_ count: Int, least: Int? = nil) throws -> Int {
            let each = 360 / Double(count)
            let content = Self.strokes(
                Array(repeating: each * 2 / 3, count: count), gaps: [each / 3], on: oval,
                chords: 12)
            var recovery = PDF.DashRecovery.merged
            if let least { recovery.minimumEllipseDashes = least }
            return try FittedDrawingTests.page(content)
                .fittedDrawing(PDF.ArcFitting(dashedLines: recovery)).dashedEllipses.count
        }
        #expect(try ellipses(6) == 1)
        #expect(try ellipses(5) == 0)
        #expect(try ellipses(6, least: 7) == 0)
        #expect(try ellipses(5, least: 5) == 1)
    }

    @Test("a stroke of no length where the ellipse began is its end, and part of it")
    func closingPoint() throws {
        let start = Oval().point(0)
        let at = "\(FittedDrawingTests.number(start.x)) \(FittedDrawingTests.number(start.y))"
        let page = try FittedDrawingTests.page(Self.ellipse + "\(at) m \(at) l S\n")
        #expect(page.fittedDrawing().drawing.entities.count == 13)
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.ellipse == 1)
        #expect(fitted.drawing.counts.line == 0)
        if let found = fitted.dashedEllipses.first {
            #expect(found.strokes.count == 13 && found.dashes.count == 12)
            #expect(found.pattern == [7.4, 3.7])
        } else {
            Issue.record("no report")
        }
        let marked = page.fittedDrawing(Self.marked)
        #expect(marked.drawing.entityLineTypes == Array(repeating: "PDF_7400_3700", count: 13))
        // As up to 0.7.0, the point stays a line of no length beside the ellipse.
        let without = page.fittedDrawing(
            PDF.ArcFitting(
                dashedLines: PDF.DashRecovery(mode: .merged, zeroLengthStrokes: false)))
        #expect(without.drawing.entities.count == 2 && without.drawing.counts.ellipse == 1)
        #expect(without.dashedEllipses.first?.strokes.count == 12)
        // A point off both ends of the dashes is not the ellipse's.
        let off = Oval().point(355)
        let other = "\(FittedDrawingTests.number(off.x)) \(FittedDrawingTests.number(off.y))"
        let apart = try FittedDrawingTests.page(Self.ellipse + "\(other) m \(other) l S\n")
            .fittedDrawing(Self.merged)
        #expect(apart.drawing.entities.count == 2 && apart.drawing.counts.ellipse == 1)
        #expect(apart.dashedEllipses.first?.strokes.count == 12)
    }

    // MARK: Not recovered

    @Test("off unless dashes are recovered, and off by the option: no ELLIPSE, no report")
    func off() throws {
        let page = try FittedDrawingTests.page(Self.ellipse)
        #expect(PDF.DashRecovery.merged.ellipses && PDF.DashRecovery().ellipses)
        #expect(page.fittedDrawing().dashedEllipses.isEmpty)
        #expect(page.fittedDrawing().drawing.counts.ellipse == 0)
        let recoveries = [
            PDF.DashRecovery(mode: .merged, ellipses: false),
            PDF.DashRecovery(mode: .merged, arcs: false),
        ]
        for recovery in recoveries {
            let fitted = page.fittedDrawing(PDF.ArcFitting(dashedLines: recovery))
            #expect(fitted.dashedEllipses.isEmpty && fitted.drawing.counts.ellipse == 0)
        }
    }

    @Test("dashes round half an ellipse are not an ELLIPSE: an arc of one is not taken")
    func halfAnEllipse() throws {
        // Six of the twelve dashes: from 0 to 170 degrees of the parameter.
        let content = Self.strokes(Array(repeating: 20, count: 6), gaps: [10])
        for options in [Self.merged, Self.marked] {
            let fitted = try FittedDrawingTests.page(content).fittedDrawing(options)
            #expect(fitted.dashedEllipses.isEmpty && fitted.drawing.counts.ellipse == 0)
            // And no one circle is near them.
            #expect(fitted.dashedArcs.isEmpty)
        }
    }

    @Test("a dashed circle is a CIRCLE and a dashed arc an ARC with the ellipses looked for")
    func circlesStay() throws {
        #expect(Self.merged.dashedLines.ellipses)
        let circle = try FittedDrawingTests.page(DashedArcTests.circle).fittedDrawing(Self.merged)
        #expect(circle.drawing.counts.circle == 1 && circle.drawing.counts.ellipse == 0)
        #expect(circle.dashedArcs.map(\.shape) == [.circle] && circle.dashedEllipses.isEmpty)
        let arc = try FittedDrawingTests.page(
            DashedArcTests.strokes([30, 5, 30, 5, 30], gaps: [5], from: 30)
        ).fittedDrawing(Self.merged)
        #expect(arc.drawing.counts.arc == 1 && arc.drawing.counts.ellipse == 0)
        #expect(arc.dashedArcs.map(\.shape) == [.arc] && arc.dashedEllipses.isEmpty)
    }

    @Test("dashes along a piece of an ellipse that one circle fits are dashes, and no ARC")
    func pieceOfAnEllipse() throws {
        let page = try FittedDrawingTests.page(Self.flatSide)
        let plain = page.fittedDrawing().drawing
        #expect(plain.entities.count == 6)
        // Without the test of the circle against an ellipse the six dashes are one ARC, of a
        // circle that is not in the drawing.
        let before = page.fittedDrawing(Self.circlesOnly)
        #expect(before.drawing.entities.count == 1 && before.drawing.counts.arc == 1)
        #expect(before.dashedArcs.count == 1)
        if let arc = before.dashedArcs.first {
            #expect(arc.maxResidual > 0.005 && arc.maxResidual < 0.02)
        }
        // With it they stay six strokes, in either mode, each with the line type, and are
        // reported as dashes with no shape (`DashedStrokesTests`).
        for options in [Self.merged, Self.marked] {
            let fitted = page.fittedDrawing(options)
            #expect(fitted.dashedStrokes.map(\.entities) == [0..<6])
            #expect(fitted.dashedArcs.isEmpty && fitted.dashedEllipses.isEmpty)
            #expect(fitted.dashedLines.isEmpty)
            #expect(fitted.drawing.counts.arc == 0 && fitted.drawing.counts.ellipse == 0)
            #expect(
                FittedDrawingTests.described(fitted.drawing)
                    == FittedDrawingTests.described(plain))
            let names = Set(DashedLineTests.lineTypes(fitted.drawing))
            #expect(names.count == 1 && names.first != PDF.continuousLineType)
            #expect(names.first == before.dashedArcs.first?.lineType)
        }
    }

    /// The strokes of `content` as the searches see them, and the page's entities.
    static func searched(_ content: String) throws -> [ArcDashStroke?] {
        let drawing = try FittedDrawingTests.page(content).fittedDrawing().drawing
        return drawing.entities.indices.map {
            ArcDashStroke(drawing.entities[$0], index: $0, width: 0.1)
        }
    }

    @Test("a circle is refused for an ellipse only where the page's noise lets one be told")
    func circleAgainstEllipse() throws {
        func vertices(_ run: ArcDashRun) -> [P] {
            DistinctPoints.of(run.dashes.flatMap(\.points)).points
        }
        // The flat side of an ellipse, to six decimals: the ellipse fits and the circle does
        // not, by far more than the least noise there is.
        let flat = try #require(
            ArcDashRun.find(try Self.searched(Self.flatSide), tolerance: 0.02, options: .merged)
                .first)
        #expect(flat.count == 6)
        #expect(flat.isBetterAnEllipse(vertices(flat), sigma: CoordinateNoise.floor))
        // The same strokes on a page whose coordinates are rounded to 0.05 mm: what the
        // circle leaves is within what the grid moves a vertex by, and the circle stands.
        #expect(!flat.isBetterAnEllipse(vertices(flat), sigma: 0.05 / 12.0.squareRoot()))
        // Vertices that zigzag 0.003 mm about the ellipse are further from it than the least
        // noise lets them be: nothing says what they lie on, and the circle stands. Where
        // the page is known to be that rough, the ellipse is told again.
        let rough = vertices(flat).enumerated().map { index, point in
            point + P(0, index % 2 == 0 ? 0.003 : -0.003)
        }
        #expect(!flat.isBetterAnEllipse(rough, sigma: CoordinateNoise.floor))
        #expect(flat.isBetterAnEllipse(rough, sigma: 0.003))
        // An arc of a circle is no better an ellipse, whatever the noise.
        let round = try #require(
            ArcDashRun.find(
                try Self.searched(
                    DashedArcTests.strokes(Array(repeating: 20, count: 6), gaps: [10])),
                tolerance: 0.02, options: .merged
            ).first)
        #expect(!round.isBetterAnEllipse(vertices(round), sigma: CoordinateNoise.floor))
        // Nine vertices are too few to tell: an ellipse has five parameters.
        let few = Array(vertices(flat).prefix(9))
        #expect(ArcDashRun.ellipsePoints == 10)
        #expect(!flat.isBetterAnEllipse(few, sigma: CoordinateNoise.floor))
        #expect(
            flat.isBetterAnEllipse(
                Array(vertices(flat).prefix(10)), sigma: CoordinateNoise.floor))
    }

    @Test("a run on one ellipse: its axes, its sweep, and its dashes in both measures")
    func run() throws {
        let strokes = try Self.searched(Self.ellipse)
        let runs = EllipseDashRun.find(strokes, tolerance: 0.02, options: .merged, least: 6)
        #expect(runs.count == 1)
        if let run = runs.first {
            #expect(run.first == 0 && run.count == 12 && run.dashes.count == 12)
            #expect(abs(run.ellipse.major - 60 * Self.millimetres) < 1e-5)
            #expect(abs(run.ellipse.minor - 30 * Self.millimetres) < 1e-5)
            #expect(abs(run.sweep - 350 * .pi / 180) < 1e-6)
            #expect(run.lengths.allSatisfy { abs($0 - 7.3892) < 1e-3 })
            #expect(run.gaps.count == 11 && run.gaps.allSatisfy { abs($0 - 3.6946) < 1e-3 })
            // Along the strokes the same dashes are half as long at the ends of the major
            // axis as at the ends of the minor.
            let longest = run.curveLengths.max() ?? 0
            let shortest = run.curveLengths.min() ?? 0
            #expect(longest > 1.5 * shortest)
            #expect(abs(run.remainder - 3.6946) < 1e-3)
        }
        // A circle's dashes are no ellipse's: the search for circles has them.
        #expect(
            EllipseDashRun.find(
                try Self.searched(DashedArcTests.circle), tolerance: 0.02, options: .merged,
                least: 6
            ).isEmpty)
        // Nor are a straight dashed line's.
        let line = (0..<8).map { "\($0 * 30 + 100) 100 m \($0 * 30 + 120) 100 l S\n" }.joined()
        #expect(
            EllipseDashRun.find(
                try Self.searched(line), tolerance: 0.02, options: .merged, least: 6
            ).isEmpty)
    }

    @Test("dashes that a circle fits within the tolerance are no ellipse's, though one fits")
    func nearlyACircle() {
        // Eight dashes round an ellipse of 0.90 by 0.86 mm, read with the tolerance of a
        // Distiller page: the circle of 0.88 mm passes within 0.02 mm of every vertex, so
        // the search for circles has the run and the one for ellipses leaves it.
        let oval = Oval(major: 0.9, minor: 0.86, turn: 0, centre: P(10, 20))
        var all: [P] = []
        let strokes = (0..<8).map { index -> ArcDashStroke? in
            let from = Double(index) * 45
            let points = [0.0, 10, 20, 30].map { oval.point(from + $0) }
            all += points
            return ArcDashStroke(
                .polyline(
                    vertices: points.map { DXF.PolyVertex(DXF.Point($0.x, $0.y)) },
                    closed: false, layer: "0", color: 7),
                index: index, width: 0.1)
        }
        let tolerance = PDF.DashRecovery().tolerance(step: 0.0212)
        #expect(abs(tolerance - 0.04664) < 1e-9)
        // The ellipse through the vertices is one the search would take: flat enough, and
        // large enough.
        if let ellipse = Ellipse.fitting(DistinctPoints.of(all).points) {
            #expect(abs(ellipse.ratio - 0.86 / 0.9) < 1e-6)
            #expect(ellipse.ratio < EllipseDashRun.ratios.upperBound)
            #expect(ellipse.minor >= ArcDashRun.leastRadius * tolerance)
        } else {
            Issue.record("no ellipse through the vertices")
        }
        #expect(
            EllipseDashRun.find(strokes, tolerance: tolerance, options: .merged, least: 6)
                .isEmpty)
        #expect(ArcDashRun.find(strokes, tolerance: tolerance, options: .merged).count == 1)
        // With a tolerance the circle does not meet, the same strokes are an ellipse's.
        #expect(
            EllipseDashRun.find(strokes, tolerance: 0.01, options: .merged, least: 6).count
                == 1)
    }

    @Test("an ellipse keeps strokes that arcs lie wholly within, and gives way to one reaching out")
    func settled() throws {
        let oval = try #require(
            EllipseDashRun.find(
                try Self.searched(Self.ellipse), tolerance: 0.02, options: .merged, least: 6
            ).first)
        let arc = try #require(
            ArcDashRun.find(
                try Self.searched(DashedArcTests.circle), tolerance: 0.02, options: .merged
            ).first)
        func taken(_ shape: DashedLineRecovery.Taken.Shape, _ first: Int, _ count: Int)
            -> DashedLineRecovery.Taken
        {
            DashedLineRecovery.Taken(
                shape: shape, pattern: DashPattern(period: [1], gap: 1), first: first,
                count: count)
        }
        // Arcs within the ellipse's strokes, one of them shapeless, are dropped for it.
        let within = DashedLineRecovery.settled(
            [taken(.arc(arc), 0, 4), taken(.dashes(arc), 6, 5), taken(.ellipse(oval), 0, 12)],
            entities: 20)
        #expect(within.count == 1 && within.first?.count == 12)
        // An arc that reaches past the ellipse's last stroke keeps its strokes, and the
        // ellipse goes.
        let reaching = DashedLineRecovery.settled(
            [taken(.arc(arc), 0, 4), taken(.arc(arc), 9, 6), taken(.ellipse(oval), 0, 12)],
            entities: 20)
        #expect(reaching.map(\.first) == [0, 9] && reaching.map(\.count) == [4, 6])
    }

    @Test(
        "the search for ellipses fits a run once, when it ends, however many strokes it has",
        .timeLimit(CostGrowth.backstop))
    func searchIsLinear() {
        // Strokes round one ellipse, sixteen times as many in the large run as in the small,
        // and the ellipse as much larger: a search that fitted the run again for each stroke
        // would take 256 times as long for them, not sixteen.
        // The sizes are large because a step of this search is costly: a copy of the run for
        // each stroke, which is cheap beside it, is four times the rest of the cost only from
        // about thirty thousand strokes, and shows as growth that is not linear only above that.
        let sizes = (small: 8_000, large: 128_000)
        func oval(_ count: Int) -> Oval {
            Oval(major: Double(count) * 2 / 3, minor: Double(count) / 3, turn: 0, centre: P(0, 0))
        }
        // Each stroke spans `span` of the step from one stroke's start to the next.
        func strokes(_ count: Int, span: Double) -> [ArcDashStroke?] {
            let each = 360 / Double(count)
            let oval = oval(count)
            return (0..<count).map { index -> ArcDashStroke? in
                let a = oval.point(Double(index) * each)
                let b = oval.point((Double(index) + span) * each)
                return ArcDashStroke(
                    .line(a: DXF.Point(a.x, a.y), b: DXF.Point(b.x, b.y), layer: "0", color: 7),
                    index: index, width: 0.1)
            }
        }
        let (growth, runs) = CostGrowth.measure(
            small: sizes.small, large: sizes.large, input: { strokes($0, span: 0.5) },
            work: { EllipseDashRun.find($0, tolerance: 0.02, options: .merged, least: 6) })
        #expect(growth.isLinear, "\(growth)")
        for (found, count) in [(runs.small, sizes.small), (runs.large, sizes.large)] {
            // The large input is not run where the growth to the small one is not linear.
            guard let found else { continue }
            #expect(found.count == 1)
            #expect(found.first?.count == count)
            if let run = found.first {
                #expect(abs(run.ellipse.major - oval(count).major) < 1e-3)
                #expect(abs(run.ellipse.minor - oval(count).minor) < 1e-3)
            }
        }
        // The same ellipse solid, each stroke starting where the one before ended: one dash,
        // so no run, and a dash copied for each stroke it gained would cost as much again.
        let (solid, none) = CostGrowth.measure(
            small: sizes.small, large: sizes.large, input: { strokes($0, span: 1) },
            work: { EllipseDashRun.find($0, tolerance: 0.02, options: .merged, least: 6) })
        #expect(solid.isLinear, "\(solid)")
        #expect(none.small.isEmpty && none.large?.isEmpty != false)
    }

    @Test("the reference's chords round a recovered ellipse are counted, and say it is there")
    func comparison() throws {
        let fitted = try FittedDrawingTests.page(Self.ellipse).fittedDrawing(Self.merged)
        let found = try #require(fitted.dashedEllipses.first)
        // A reference in the paper's millimetres that has the ellipse as 36 chords, as the
        // drawings this was measured on do, and one that has half of it.
        func chords(_ degrees: StrideTo<Double>) -> [DXF.Entity] {
            degrees.map { degree -> DXF.Entity in
                let a = found.point(atParameter: degree * .pi / 180)
                let b = found.point(atParameter: (degree + 10) * .pi / 180)
                return .line(a: a, b: b, layer: "0", color: 7)
            }
        }
        let placement = PDF.Placement(scale: 1, rotationDeg: 0, translationX: 0, translationY: 0)
        let whole = PDF.compareDashedEllipses(
            fitted, with: DXF.Drawing(entities: chords(stride(from: 0, to: 360, by: 10))),
            placedBy: placement)
        #expect(whole.count == 1)
        if let match = whole.first {
            #expect(match.ellipse == 0 && match.ends == 36 && match.isConfirmed)
            #expect(match.maxDistance < 1e-6 && abs(match.widestGapDeg - 10) < 1e-6)
            #expect(match.referenceEllipse == nil)
        }
        let half = PDF.compareDashedEllipses(
            fitted, with: DXF.Drawing(entities: chords(stride(from: 0, to: 180, by: 10))),
            placedBy: placement)
        #expect(half.first?.ends == 19 && half.first?.isConfirmed == false)
        // A line across the ellipse, its ends on it, is no chord: it is longer than one is.
        let across = DXF.Entity.line(
            a: found.point(atParameter: 0), b: found.point(atParameter: .pi), layer: "0",
            color: 7)
        let none = PDF.compareDashedEllipses(
            fitted, with: DXF.Drawing(entities: [across]), placedBy: placement)
        #expect(none.first?.ends == 0 && none.first?.widestGapDeg == 360)
        // The reference's own ELLIPSE is the same ellipse.
        let own = DXF.Entity.ellipse(
            center: found.center, majorAxis: found.majorAxis, ratio: found.ratio, startParam: 0,
            endParam: 2 * .pi, layer: "0", color: 7)
        let same = PDF.compareDashedEllipses(
            fitted, with: DXF.Drawing(entities: [own]), placedBy: placement)
        #expect(same.first?.referenceEllipse == 0 && same.first?.isConfirmed == true)
    }
}
