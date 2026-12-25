import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Where the run of a dashed ellipse starts and ends among the strokes about it, and what
/// becomes of the runs that share strokes with it.
///
/// The search for ellipses takes a stroke into its run by the gap before it alone, so a run
/// can start on a stroke that is not the ellipse's and go on past its last dash; and the
/// strokes of an ellipse are also taken, a few at a time, by the searches for arcs and for
/// lines.
@Suite("The run of a dashed ellipse among other strokes")
struct DashedEllipseRunTests {
    typealias P = ArcShapes.P
    typealias Oval = DashedEllipseTests.Oval
    typealias Taken = DashedLineRecovery.Taken

    /// The content of one straight stroke from `a` to `b`.
    static func stroke(_ a: P, _ b: P) -> String {
        "\(FittedDrawingTests.number(a.x)) \(FittedDrawingTests.number(a.y)) m "
            + "\(FittedDrawingTests.number(b.x)) \(FittedDrawingTests.number(b.y)) l S\n"
    }

    /// The dashed ellipses of `content`, merged, with the drawing they are in.
    static func ellipses(_ content: String) throws -> (found: [PDF.DashedEllipse], DXF.Drawing) {
        let fitted = try FittedDrawingTests.page(content)
            .fittedDrawing(DashedEllipseTests.merged)
        return (fitted.dashedEllipses, fitted.drawing)
    }

    // MARK: No stroke in two runs

    /// A run of each shape, to make runs of any strokes from.
    struct Shapes {
        let line: Taken.Shape
        let arc: Taken.Shape
        let ellipse: Taken.Shape

        init() throws {
            let oval = try #require(
                EllipseDashRun.find(
                    try DashedEllipseTests.searched(DashedEllipseTests.ellipse), tolerance: 0.02,
                    options: .merged, least: 6
                ).first)
            let arc = try #require(
                ArcDashRun.find(
                    try DashedEllipseTests.searched(DashedArcTests.circle), tolerance: 0.02,
                    options: .merged
                ).first)
            let drawing = try FittedDrawingTests.page(
                DashedLineTests.strokes(Array(repeating: 10, count: 6), gaps: [5])
            ).fittedDrawing().drawing
            let straight = try #require(
                DashRun.find(
                    drawing.entities.indices.map {
                        DashStroke(drawing.entities[$0], index: $0, width: 0.1, tolerance: 0.02)
                    }, tolerance: 0.02, options: .merged
                ).first)
            self.line = .line(straight)
            self.arc = .arc(arc)
            self.ellipse = .ellipse(oval)
        }
    }

    static func taken(_ shape: Taken.Shape, _ range: Range<Int>) -> Taken {
        Taken(
            shape: shape, pattern: DashPattern(period: [1], gap: 1), first: range.lowerBound,
            count: range.count)
    }

    /// The strokes that are in more than one of `runs`.
    static func shared(_ runs: [Taken], entities: Int) -> [Int] {
        var holders = [Int](repeating: 0, count: entities)
        for run in runs {
            for entity in run.entities { holders[entity] += 1 }
        }
        return holders.indices.filter { holders[$0] > 1 }
    }

    @Test("a line across the arcs inside an ellipse goes with them, in whatever order they come")
    func lineAcrossArcs() throws {
        let shapes = try Shapes()
        // The line lies on strokes that two arcs hold between them, so it reaches out of
        // each, and all three lie within the ellipse.
        let runs = [
            Self.taken(shapes.line, 20..<24), Self.taken(shapes.arc, 15..<22),
            Self.taken(shapes.arc, 22..<30), Self.taken(shapes.ellipse, 10..<40),
        ]
        for order in [[0, 1, 2, 3], [3, 2, 1, 0], [1, 2, 0, 3], [2, 3, 0, 1]] {
            let settled = DashedLineRecovery.settled(order.map { runs[$0] }, entities: 50)
            #expect(Self.shared(settled, entities: 50).isEmpty)
            #expect(settled.map(\.entities) == [10..<40])
        }
        // A line that reaches out of the ellipse from under an arc within it: the line
        // stays, and the arc it reaches out of and the ellipse go.
        let reaching = DashedLineRecovery.settled(
            [
                Self.taken(shapes.line, 8..<13), Self.taken(shapes.arc, 10..<18),
                Self.taken(shapes.arc, 22..<30), Self.taken(shapes.ellipse, 10..<40),
            ], entities: 50)
        #expect(reaching.map(\.entities) == [8..<13, 22..<30])
        // An arc the ellipse has taken the strokes of says nothing about the lines.
        let taken = DashedLineRecovery.settled(
            [
                Self.taken(shapes.line, 12..<16), Self.taken(shapes.arc, 14..<20),
                Self.taken(shapes.ellipse, 10..<40),
            ], entities: 50)
        #expect(taken.map(\.entities) == [10..<40])
    }

    @Test("a run that gave way to a run that is not kept itself keeps its strokes")
    func gaveWayToNothing() throws {
        let shapes = try Shapes()
        // The arc reaches out of the ellipse and the line out of the arc. The line and the
        // ellipse share no stroke, so both stand; the arc lies over both and goes.
        let runs = [
            Self.taken(shapes.ellipse, 10..<21), Self.taken(shapes.arc, 18..<25),
            Self.taken(shapes.line, 22..<28),
        ]
        for order in [[0, 1, 2], [2, 1, 0], [1, 0, 2]] {
            let settled = DashedLineRecovery.settled(order.map { runs[$0] }, entities: 40)
            #expect(settled.map(\.entities) == [10..<21, 22..<28])
            #expect(settled.map(\.shape.rank) == [2, 0])
        }
        // Where the line reaches into the ellipse too, the ellipse gives way to it.
        let into = DashedLineRecovery.settled(
            [
                Self.taken(shapes.ellipse, 10..<21), Self.taken(shapes.arc, 18..<25),
                Self.taken(shapes.line, 19..<28),
            ], entities: 40)
        #expect(into.map(\.entities) == [19..<28])
    }

    @Test("no stroke is in two runs, however the lines, arcs and ellipses lie over each other")
    func noStrokeInTwoRuns() throws {
        let shapes = try Shapes()
        let entities = 60
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        // The runs of one shape share no stroke, as each search leaves them; those of
        // different shapes lie anywhere.
        func runs(_ shape: Taken.Shape, least: Int, most: Int) -> [Taken] {
            var out: [Taken] = []
            var at = next(8)
            while true {
                let count = least + next(most - least + 1)
                guard at + count <= entities else { break }
                out.append(Self.taken(shape, at..<(at + count)))
                at += count + next(6)
            }
            return out
        }
        var kept = 0
        for _ in 0..<2000 {
            var found =
                runs(shapes.line, least: 3, most: 7) + runs(shapes.arc, least: 4, most: 12)
                + runs(shapes.ellipse, least: 6, most: 30)
            // In any order.
            for index in found.indices.reversed() where index > 0 {
                found.swapAt(index, next(index + 1))
            }
            let settled = DashedLineRecovery.settled(found, entities: entities)
            let shared = Self.shared(settled, entities: entities)
            #expect(shared.isEmpty)
            if !shared.isEmpty { break }
            // Nothing is made up, and they come in the order of their strokes.
            #expect(
                settled.allSatisfy { run in
                    found.contains {
                        $0.entities == run.entities && $0.shape.rank == run.shape.rank
                    }
                })
            #expect(zip(settled, settled.dropFirst()).allSatisfy { $0.first < $1.first })
            // A run that is not kept shares a stroke with one that is.
            var held = [Bool](repeating: false, count: entities)
            for run in settled { for entity in run.entities { held[entity] = true } }
            #expect(found.allSatisfy { run in run.entities.contains { held[$0] } })
            // A line gives way only to an arc or an ellipse that holds it whole.
            for line in found where line.shape.rank == 0 {
                let stays = settled.contains {
                    $0.shape.rank == 0 && $0.entities == line.entities
                }
                let within = settled.contains {
                    $0.shape.rank > 0 && $0.entities.lowerBound <= line.entities.lowerBound
                        && $0.entities.upperBound >= line.entities.upperBound
                }
                #expect(stays != within)
            }
            kept += settled.count
        }
        #expect(kept > 2000)
    }

    @Test("two runs of one shape on one stroke: the one that starts first stands")
    func oneShapeTwice() throws {
        let shapes = try Shapes()
        for shape in [shapes.line, shapes.arc, shapes.ellipse] {
            let settled = DashedLineRecovery.settled(
                [Self.taken(shape, 8..<16), Self.taken(shape, 2..<10), Self.taken(shape, 16..<20)],
                entities: 30)
            #expect(settled.map(\.entities) == [2..<10, 16..<20])
        }
        // And with the runs of the other shapes over them.
        let mixed = DashedLineRecovery.settled(
            [
                Self.taken(shapes.arc, 8..<16), Self.taken(shapes.arc, 2..<10),
                Self.taken(shapes.line, 3..<6), Self.taken(shapes.line, 14..<18),
                Self.taken(shapes.ellipse, 0..<12), Self.taken(shapes.ellipse, 10..<30),
            ], entities: 30)
        #expect(Self.shared(mixed, entities: 30).isEmpty)
    }

    @Test("an ellipse of two hundred dashes, taken by lines and arcs too, is one ELLIPSE")
    func finelyDashed() throws {
        // Dashes this short lie three at a time along a line and a dozen at a time on a
        // circle, and some of the lines lie across the place where one arc ends and the
        // next starts.
        let oval = Oval(major: 60, minor: 30, turn: 0)
        let content = DashedEllipseTests.strokes(
            Array(repeating: 1.2, count: 200), gaps: [0.6], on: oval, chords: 1)
        let page = try FittedDrawingTests.page(content)
        // Without the search for ellipses the lines have every stroke, as up to 0.8.0.
        let without = page.fittedDrawing(DashedEllipseTests.circlesOnly)
        #expect(without.dashedLines.count > 10 && without.drawing.counts.ellipse == 0)
        let fitted = page.fittedDrawing(DashedEllipseTests.merged)
        #expect(fitted.drawing.entities.count == 1 && fitted.drawing.counts.ellipse == 1)
        #expect(fitted.drawing.counts.line == 0 && fitted.drawing.counts.arc == 0)
        #expect(fitted.dashedLines.isEmpty && fitted.dashedArcs.isEmpty)
        #expect(fitted.dashedEllipses.count == 1)
        #expect(fitted.dashedEllipses.first?.strokes.count == 200)
        // Marked, every stroke is in the one report.
        let marked = page.fittedDrawing(DashedEllipseTests.marked)
        #expect(marked.drawing.entities.count == 200)
        #expect(marked.dashedLines.isEmpty && marked.dashedArcs.isEmpty)
        #expect(marked.dashedEllipses.map(\.entities) == [0..<200])
        #expect(Set(marked.drawing.entityLineTypes).count == 1)
    }

    // MARK: Where the run starts and ends

    @Test("a stray stroke before the first dash, at a gap of its own, costs the ellipse no dash")
    func strayBefore() throws {
        // A short stroke 20 points out from where the first dash starts: within the longest
        // gap a run may have, and three times the gap between the first two dashes.
        let start = Oval().point(0)
        let stray = Self.stroke(start + P(30, 0), start + P(20, 0))
        let (found, drawing) = try Self.ellipses(stray + DashedEllipseTests.ellipse)
        #expect(found.count == 1 && drawing.counts.ellipse == 1)
        #expect(found.first?.strokes.count == 12 && found.first?.entities == 1..<2)
        #expect(drawing.entities.count == 2 && drawing.counts.line == 1)
    }

    /// Six dashes round an ellipse three quarters as high as it is wide.
    static let six = (oval: Oval(major: 60, minor: 45, turn: 20), each: 60.0)

    @Test("six dashes and a stray stroke a gap past the last are an ellipse of six")
    func strayAfterSix() throws {
        let (oval, each) = Self.six
        let content = DashedEllipseTests.strokes(
            Array(repeating: each * 2 / 3, count: 6), gaps: [each / 3], on: oval, chords: 12)
        // The last dash ends 20 degrees short of the first. The stray starts as far from it
        // as the dashes are apart, off the ellipse and leading away from it.
        let end = oval.point(340)
        let gap = DashStroke.distance(
            SIMD2(oval.point(40).x, oval.point(40).y), SIMD2(oval.point(60).x, oval.point(60).y))
        let far = DashStroke.distance(
            SIMD2(end.x, end.y), SIMD2(oval.centre.x, oval.centre.y))
        let out = (end - oval.centre) * (1 / far)
        let stray = Self.stroke(end + out * gap, end + out * (gap + 6))
        #expect(try Self.ellipses(content).found.count == 1)
        let (found, drawing) = try Self.ellipses(content + stray)
        #expect(found.count == 1 && drawing.counts.ellipse == 1)
        #expect(found.first?.strokes.count == 6)
        #expect(drawing.entities.count == 2 && drawing.counts.line == 1)
        // Before it, the same.
        let before = try Self.ellipses(
            Self.stroke(oval.point(0) + out * (gap + 6), oval.point(0) + out * gap) + content)
        #expect(before.found.count == 1 && before.found.first?.strokes.count == 6)
    }

    // MARK: Two ellipses, one after the other

    /// A second ellipse like ``DashedEllipseTests/ellipse``, whose first dash starts `gap`
    /// points from where the last dash of the first ends.
    static func second(gap: Double) -> String {
        let first = Oval()
        let end = first.point(350)
        let far = DashStroke.distance(
            SIMD2(end.x, end.y), SIMD2(first.centre.x, first.centre.y))
        let out = (end - first.centre) * (1 / far)
        var oval = Oval()
        oval.centre = first.centre + (end + out * gap - first.point(0))
        return DashedEllipseTests.strokes(Array(repeating: 20, count: 12), gaps: [10], on: oval)
    }

    @Test(
        "two ellipses drawn one after the other are two, however near the second starts",
        arguments: [200.0, 12, 10.5, 9, 7.4, 6, 5])
    func backToBack(gap: Double) throws {
        let (found, drawing) = try Self.ellipses(
            DashedEllipseTests.ellipse + Self.second(gap: gap))
        #expect(found.count == 2 && drawing.counts.ellipse == 2)
        #expect(found.map(\.strokes.count) == [12, 12])
        #expect(drawing.entities.count == 2)
    }

    @Test("an ellipse and then dashes of a line that start a gap from its end: both are read")
    func ellipseThenLine() throws {
        let end = Oval().point(350)
        let line = DashedLineTests.strokes(
            Array(repeating: 7, count: 8), gaps: [7], from: end + P(5, -5), angleDeg: -30)
        let (found, drawing) = try Self.ellipses(DashedEllipseTests.ellipse + line)
        #expect(found.count == 1 && found.first?.strokes.count == 12)
        #expect(drawing.counts.ellipse == 1 && drawing.counts.line == 1)
        #expect(drawing.entities.count == 2)
    }
}
