import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Runs of dashes that take a line type and no shape.
///
/// A run that one circle fits and an ellipse fits markedly better is no circular arc, and an arc
/// of an ellipse is not recovered, so its strokes stay strokes with the run's line type. The
/// run is reported all the same: without the report a caller cannot tell that line type from
/// one the file states, nor which strokes are one run.
@Suite("Dashes with a line type and no shape")
struct DashedStrokesTests {
    typealias P = ArcShapes.P
    typealias Oval = DashedEllipseTests.Oval

    static let millimetres = 25.4 / 72
    static let merged = PDF.ArcFitting(dashedLines: .merged)
    static let marked = PDF.ArcFitting(dashedLines: .marked)

    /// The flat side of an ellipse of 60 by 40 about `centre`: six dashes that one circle
    /// fits, and an ellipse fits better.
    static func flatSide(about centre: P = DashedEllipseTests.centre) -> String {
        DashedEllipseTests.strokes(
            Array(repeating: 8, count: 6), gaps: [2.58],
            on: Oval(major: 60, minor: 40, turn: 0, centre: centre), from: 60, byLength: true,
            chords: 4)
    }

    /// Where the last dash of ``flatSide(about:)`` ends.
    static func flatSideEnd(about centre: P = DashedEllipseTests.centre) -> P {
        let oval = Oval(major: 60, minor: 40, turn: 0, centre: centre)
        var at = 60.0
        var end = at
        for _ in 0..<6 {
            end = oval.parameter(8, pastDegrees: at)
            at = oval.parameter(2.58, pastDegrees: end)
        }
        return oval.point(end)
    }

    /// The entities each report of dashes names, one range for each report.
    static func reported(_ fitted: PDF.FittedDrawing) -> [Range<Int>] {
        fitted.dashedLines.map(\.entities) + fitted.dashedArcs.map(\.entities)
            + fitted.dashedEllipses.map(\.entities) + fitted.dashedStrokes.map(\.entities)
    }

    /// Checks the rule a caller reads the line types by: an entity of `fitted` whose line
    /// type is not what `plain`, the read with nothing recovered from dashes, gives the
    /// entity of its identity is in one report and one only, and an entity in a report has
    /// that report's line type.
    static func expectEveryInferredLineTypeReported(
        _ fitted: PDF.FittedDrawing, plain: DXF.Drawing
    ) {
        var stated: [String: String] = [:]
        for index in plain.entities.indices {
            stated[plain.identity(ofEntityAt: index).id] =
                plain.effectiveLineType(ofEntityAt: index)
        }
        var reports = [Int](repeating: 0, count: fitted.drawing.entities.count)
        for range in reported(fitted) {
            for index in range { reports[index] += 1 }
        }
        for index in fitted.drawing.entities.indices {
            let id = fitted.drawing.identity(ofEntityAt: index).id
            let inferred = stated[id] != fitted.drawing.effectiveLineType(ofEntityAt: index)
            #expect(
                reports[index] == (inferred ? 1 : 0),
                "entity \(index) (\(id)) is in \(reports[index]) reports")
        }
        func names(_ range: Range<Int>) -> Set<String> {
            Set(range.map { fitted.drawing.effectiveLineType(ofEntityAt: $0) })
        }
        for line in fitted.dashedLines { #expect(names(line.entities) == [line.lineType]) }
        for arc in fitted.dashedArcs { #expect(names(arc.entities) == [arc.lineType]) }
        for oval in fitted.dashedEllipses { #expect(names(oval.entities) == [oval.lineType]) }
        for run in fitted.dashedStrokes { #expect(names(run.entities) == [run.lineType]) }
    }

    @Test("a circular arc refused for an ellipse is reported: its strokes, pattern and why")
    func report() throws {
        let page = try FittedDrawingTests.page(Self.flatSide())
        let plain = page.fittedDrawing().drawing
        #expect(plain.entities.count == 6)
        // What the run was up to 0.8.0: one arc, whose circle and pattern the report keeps.
        let before = try #require(
            page.fittedDrawing(DashedEllipseTests.circlesOnly).dashedArcs.first)
        for options in [Self.marked, Self.merged] {
            let fitted = page.fittedDrawing(options)
            #expect(fitted.dashedArcs.isEmpty && fitted.dashedEllipses.isEmpty)
            #expect(fitted.dashedLines.isEmpty)
            // The strokes are the entities they were, in either mode.
            #expect(
                FittedDrawingTests.described(fitted.drawing)
                    == FittedDrawingTests.described(plain))
            #expect(fitted.dashedStrokes.count == 1)
            guard let run = fitted.dashedStrokes.first else { continue }
            #expect(run.entities == 0..<6 && run.strokes == plain.identities)
            #expect(run.reason == .ellipseFitsBetter)
            #expect(run.lineType != PDF.continuousLineType && run.lineType == before.lineType)
            #expect(
                DashedLineTests.lineTypes(fitted.drawing)
                    == Array(repeating: run.lineType, count: 6))
            #expect(run.lineType == PDF.lineTypeName(ofDash: run.pattern))
            #expect(run.pattern == before.pattern && run.measured == before.measured)
            #expect(run.dashes == before.dashes && run.dashes.count == 6)
            #expect(run.gap == before.gap && run.lineWidth == before.lineWidth)
            // The circle refused is the one the arc had, and it is not the ellipse's.
            #expect(run.circleCenter == before.center && run.circleRadius == before.radius)
            #expect(run.circleResidual == before.maxResidual && run.circleResidual > 0.005)
            Self.expectEveryInferredLineTypeReported(fitted, plain: plain)
        }
    }

    @Test("merged: the run is reported where its strokes are after other runs became one entity")
    func afterAMergedLine() throws {
        // Five dashes of a straight line, which become one LINE, and then the flat side.
        let content =
            DashedLineTests.strokes(Array(repeating: 8, count: 5), gaps: [3], from: P(100, 300))
            + Self.flatSide()
        let page = try FittedDrawingTests.page(content)
        let plain = page.fittedDrawing().drawing
        #expect(plain.entities.count == 11)
        let merged = page.fittedDrawing(Self.merged)
        #expect(merged.drawing.entities.count == 7)
        #expect(merged.dashedLines.map(\.entities) == [0..<1])
        #expect(merged.dashedStrokes.map(\.entities) == [1..<7])
        #expect(merged.dashedStrokes.first?.strokes == Array(plain.identities[5...]))
        #expect(
            merged.dashedStrokes.first?.strokes
                == (1..<7).map { merged.drawing.identity(ofEntityAt: $0) })
        Self.expectEveryInferredLineTypeReported(merged, plain: plain)
        let marked = page.fittedDrawing(Self.marked)
        #expect(marked.dashedLines.map(\.entities) == [0..<5])
        #expect(marked.dashedStrokes.map(\.entities) == [5..<11])
        Self.expectEveryInferredLineTypeReported(marked, plain: plain)
    }

    @Test("a stroke of no length on the end of the last dash is a stroke of the run")
    func closingPoint() throws {
        let end = Self.flatSideEnd()
        let point = "\(FittedDrawingTests.number(end.x)) \(FittedDrawingTests.number(end.y))"
        let page = try FittedDrawingTests.page(Self.flatSide() + "\(point) m \(point) l S\n")
        let plain = page.fittedDrawing().drawing
        #expect(plain.entities.count == 7)
        for options in [Self.marked, Self.merged] {
            let fitted = page.fittedDrawing(options)
            #expect(fitted.dashedArcs.isEmpty)
            #expect(fitted.dashedStrokes.map(\.entities) == [0..<7])
            #expect(fitted.dashedStrokes.first?.strokes == plain.identities)
            #expect(fitted.dashedStrokes.first?.dashes.count == 6)
            #expect(fitted.drawing.entities.count == 7)
            Self.expectEveryInferredLineTypeReported(fitted, plain: plain)
        }
    }

    @Test("every line type the recovery writes is in one report, and a stated one in none")
    func everyInferredLineTypeIsReported() throws {
        // A line the file states is dashed, then a line, a circle, an ellipse and the flat
        // side of an ellipse, each drawn dash by dash.
        let content =
            "[6 3] 0 d 100 100 m 200 100 l S [] 0 d\n"
            + DashedLineTests.strokes(Array(repeating: 8, count: 5), gaps: [3], from: P(100, 200))
            + DashedArcTests.strokes(
                Array(repeating: 20, count: 12), gaps: [10], centre: P(150, 600))
            + DashedEllipseTests.ellipse + Self.flatSide(about: P(450, 600))
        let page = try FittedDrawingTests.page(content)
        let plain = page.fittedDrawing().drawing
        #expect(plain.entities.count == 36)
        #expect(plain.effectiveLineType(ofEntityAt: 0) != PDF.continuousLineType)
        for options in [Self.marked, Self.merged] {
            let fitted = page.fittedDrawing(options)
            #expect(fitted.dashedLines.count == 1 && fitted.dashedArcs.count == 1)
            #expect(fitted.dashedEllipses.count == 1 && fitted.dashedStrokes.count == 1)
            #expect(fitted.dashedStrokes.first?.strokes == Array(plain.identities[30...]))
            // The stated line type is in no list, and is what it was.
            #expect(!Self.reported(fitted).contains { $0.contains(0) })
            #expect(
                fitted.drawing.effectiveLineType(ofEntityAt: 0)
                    == plain.effectiveLineType(ofEntityAt: 0))
            Self.expectEveryInferredLineTypeReported(fitted, plain: plain)
        }
    }

    @Test(
        "a sheet of the corpus: both refused runs are reported, and no inferred line type is without a report",
        .enabled(if: CorpusTests.exists("tecs-pairs/es11.pdf")))
    func corpusSheet() throws {
        let document = try PDF.read(
            contentsOf: CorpusTests.file("tecs-pairs/es11.pdf"), maximumPages: 1)
        let page = try #require(document.pages.first)
        let plain = page.fittedDrawing().drawing
        for options in [Self.marked, Self.merged] {
            let fitted = page.fittedDrawing(options)
            #expect(
                fitted.dashedStrokes.map { $0.strokes[0].id } == ["p1:op3306:26", "p1:op3523:23"])
            #expect(fitted.dashedStrokes.map(\.strokes.count) == [5, 4])
            #expect(fitted.dashedStrokes.allSatisfy { $0.entities.count == $0.strokes.count })
            Self.expectEveryInferredLineTypeReported(fitted, plain: plain)
        }
    }

    @Test("nothing is reported with the recovery off, or with the search for ellipses off")
    func off() throws {
        let page = try FittedDrawingTests.page(Self.flatSide())
        #expect(page.fittedDrawing().dashedStrokes.isEmpty)
        let circles = page.fittedDrawing(DashedEllipseTests.circlesOnly)
        #expect(circles.dashedStrokes.isEmpty && circles.dashedArcs.count == 1)
        let lines = page.fittedDrawing(
            PDF.ArcFitting(dashedLines: PDF.DashRecovery(mode: .marked, arcs: false)))
        #expect(lines.dashedStrokes.isEmpty)
    }
}
