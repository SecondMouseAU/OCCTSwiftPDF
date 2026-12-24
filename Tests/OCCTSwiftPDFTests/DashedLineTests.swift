import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Dashed lines that a writer draws dash by dash.
///
/// A writer that does not use the dash operator draws each dash as a short solid stroke. The
/// typed read can take such a run for the one dashed line it is, and must not
/// take a row of separate short lines for one.
@Suite("Dashed lines drawn as strokes")
struct DashedLineTests {
    typealias P = ArcShapes.P

    static let millimetres = 25.4 / 72
    static let merged = PDF.ArcFitting(dashedLines: .merged)
    static let marked = PDF.ArcFitting(dashedLines: .marked)

    /// The content of strokes along one line from `origin` at `angleDeg`.
    ///
    /// `dashes` are their lengths in points, and `gaps` what is skipped after each (one gap for
    /// all of them, or one for each but the last). Each stroke is a path of its own unless `onePath`, where they are the subpaths of
    /// one path, as Distiller writes them.
    static func strokes(
        _ dashes: [Double], gaps: [Double], from origin: P = P(100, 300), angleDeg: Double = 0,
        onePath: Bool = false, lift: [Double] = []
    ) -> String {
        let u = P(cos(angleDeg * .pi / 180), sin(angleDeg * .pi / 180))
        let normal = P(-u.y, u.x)
        var at = 0.0
        var out = ""
        for (index, dash) in dashes.enumerated() {
            let off = index < lift.count ? lift[index] : 0
            let a = origin + u * at + normal * off
            let b = origin + u * (at + dash) + normal * off
            out += "\(FittedDrawingTests.number(a.x)) \(FittedDrawingTests.number(a.y)) m "
            out += "\(FittedDrawingTests.number(b.x)) \(FittedDrawingTests.number(b.y)) l "
            if !onePath { out += "S\n" }
            at += dash + (gaps.count == 1 ? gaps[0] : (index < gaps.count ? gaps[index] : 0))
        }
        return out + (onePath ? "S\n" : "")
    }

    /// The line type of each entity, as the drawing resolves it.
    static func lineTypes(_ drawing: DXF.Drawing) -> [String] {
        drawing.entities.indices.map { drawing.effectiveLineType(ofEntityAt: $0) }
    }

    /// Checks that `content` is `count` solid entities under `options`, with nothing recovered.
    static func expectSolid(
        _ content: String, entities count: Int, _ options: PDF.ArcFitting = merged
    ) throws {
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing(options)
        #expect(fitted.dashedLines.isEmpty)
        #expect(fitted.drawing.entities.count == count)
        #expect(lineTypes(fitted.drawing).allSatisfy { $0 == PDF.continuousLineType })
        #expect(fitted.drawing.lineTypes.map(\.name) == [PDF.continuousLineType])
    }

    // MARK: Recovered

    @Test("a chain line drawn as five strokes is one LINE with the pattern's line type")
    func chainLine() throws {
        // A long dash, a short one, a long one: 12 and 3 points, 3 points apart.
        let content = Self.strokes([12, 3, 12, 3, 12], gaps: [3])
        let page = try FittedDrawingTests.page(content)
        let fitted = page.fittedDrawing(Self.merged)
        let drawing = fitted.drawing
        // 12 points are 4.233 mm and 3 are 1.058: to two figures 4.2 and 1.1.
        let name = "PDF_4200_1100_1100_1100"
        #expect(drawing.entities.count == 1 && drawing.counts.line == 1)
        #expect(drawing.entityLineTypes == [name])
        #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType, name])
        #expect(drawing.lineType(named: name)?.pattern == [4.2, -1.1, 1.1, -1.1])
        // The line is named after its first stroke, and the report lists them all, as the
        // drawing names them without the recovery.
        let plain = page.fittedDrawing().drawing
        #expect(plain.identities.count == 5)
        #expect(
            drawing.identity(ofEntityAt: 0).locator
                == plain.identity(ofEntityAt: 0).locator + ":FITTED")
        #expect(drawing.identity(ofEntityAt: 0).locator.hasSuffix(":0:FITTED"))
        if case .line(let a, let b, let layer, _) = drawing.entities[0] {
            #expect(abs(a.x - 100 * Self.millimetres) < 1e-9)
            #expect(abs(b.x - 154 * Self.millimetres) < 1e-9)
            #expect(abs(a.y - 300 * Self.millimetres) < 1e-9 && abs(b.y - a.y) < 1e-9)
            #expect(layer == "0")
        } else {
            Issue.record("the run did not become a LINE")
        }
        #expect(fitted.dashedLines.count == 1)
        if let line = fitted.dashedLines.first {
            #expect(line.entities == 0..<1)
            #expect(line.lineType == name && line.pattern == [4.2, 1.1, 1.1, 1.1])
            #expect(line.strokes == plain.identities)
            #expect(Set(line.strokes.map(\.locator)).count == 5)
            #expect(line.dashes.count == 5 && abs(line.dashes[0] - 12 * Self.millimetres) < 1e-9)
            #expect(abs(line.gap - 3 * Self.millimetres) < 1e-9)
            #expect(abs(line.length - 54 * Self.millimetres) < 1e-9)
            #expect(line.measured.count == 4)
            #expect(abs(line.measured[0] - 12 * Self.millimetres) < 1e-9)
            #expect(abs(line.measured[2] - 3 * Self.millimetres) < 1e-9)
        }
    }

    @Test("drawing() and the default fittedDrawing() leave the strokes as they are")
    func offByDefault() throws {
        let page = try FittedDrawingTests.page(Self.strokes([12, 3, 12, 3, 12], gaps: [3]))
        #expect(PDF.ArcFitting().dashedLines == .off)
        for drawing in [page.drawing(), page.fittedDrawing().drawing] {
            #expect(drawing.entities.count == 5 && drawing.counts.line == 5)
            #expect(Self.lineTypes(drawing).allSatisfy { $0 == PDF.continuousLineType })
            #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType])
        }
        #expect(page.fittedDrawing().dashedLines.isEmpty)
        // The recovery changes nothing of drawing().
        let before = FittedDrawingTests.described(page.drawing())
        _ = page.fittedDrawing(Self.merged)
        #expect(FittedDrawingTests.described(page.drawing()) == before)
    }

    @Test("marked: the strokes keep their entities and identities and take the line type")
    func markedStrokes() throws {
        let page = try FittedDrawingTests.page(Self.strokes([12, 3, 12, 3, 12], gaps: [3]))
        let plain = page.fittedDrawing().drawing
        let fitted = page.fittedDrawing(Self.marked)
        let name = "PDF_4200_1100_1100_1100"
        #expect(
            FittedDrawingTests.described(fitted.drawing) == FittedDrawingTests.described(plain))
        #expect(fitted.drawing.identities == plain.identities)
        #expect(fitted.drawing.counts == plain.counts)
        #expect(fitted.drawing.entityLineTypes == Array(repeating: name, count: 5))
        #expect(fitted.drawing.lineTypes.map(\.name) == [PDF.continuousLineType, name])
        #expect(fitted.dashedLines.map(\.entities) == [0..<5])
        #expect(fitted.dashedLines.first?.strokes == plain.identities)
    }

    @Test("plain dashes with a cut one at each end are a dashed line of two lengths")
    func plainDashes() throws {
        let content = Self.strokes([2, 6, 6, 6, 6, 4], gaps: [4])
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        // 6 points are 2.117 mm and 4 are 1.411.
        #expect(fitted.drawing.entityLineTypes == ["PDF_2100_1400"])
        #expect(fitted.dashedLines.first?.strokes.count == 6)
    }

    @Test("a long dash and two short ones, three or four strokes, are a two-dot chain line")
    func twoDotChain() throws {
        for dashes in [[9.0, 4, 4, 9], [9, 4, 4], [4, 4, 9]] {
            let content = Self.strokes(dashes, gaps: [5])
            let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
            // 9, 4 and 5 points: 3.175, 1.411 and 1.764 mm.
            #expect(fitted.drawing.entityLineTypes == ["PDF_3200_1800_1400_1800_1400_1800"])
            #expect(fitted.drawing.entities.count == 1)
        }
    }

    @Test("three strokes are a line type as L s L and as three alike")
    func threeStrokes() throws {
        for dashes in [[12.0, 3, 12], [6, 6, 6]] {
            let fitted = try FittedDrawingTests.page(Self.strokes(dashes, gaps: [3]))
                .fittedDrawing(Self.merged)
            #expect(fitted.drawing.entities.count == 1 && fitted.dashedLines.count == 1)
        }
    }

    @Test("the subpaths of one path are dashes as separate paths are")
    func onePath() throws {
        let content = Self.strokes([12, 3, 12, 3, 12], gaps: [3], onePath: true)
        let page = try FittedDrawingTests.page(content)
        let plain = page.fittedDrawing().drawing
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 1)
        // The five pieces of the one path, `:0` to `:4`.
        let pieces = plain.identities.map { $0.locator.split(separator: ":").last.map(String.init) }
        #expect(pieces == ["0", "1", "2", "3", "4"])
        #expect(
            fitted.drawing.identity(ofEntityAt: 0).locator
                == plain.identity(ofEntityAt: 0).locator + ":FITTED")
        #expect(fitted.dashedLines.first?.strokes == plain.identities)
    }

    @Test("a last dash drawn as a polyline that ends on a doubled point is still a dash")
    func lastDashPolyline() throws {
        let content =
            Self.strokes([12, 3, 12, 3], gaps: [3]) + "142 300 m 154 300 l 154 300 l S\n"
        let page = try FittedDrawingTests.page(content)
        #expect(page.fittedDrawing().drawing.counts.polyline == 1)
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 1)
        #expect(fitted.drawing.counts.line == 1 && fitted.drawing.counts.polyline == 0)
        #expect(fitted.dashedLines.first?.strokes.count == 5)
    }

    @Test("a dashed line at an angle, drawn towards its start, is recovered end to end")
    func slanted() throws {
        let content = Self.strokes(
            [12, 3, 12, 3, 12], gaps: [3], from: P(300, 500), angleDeg: 213)
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 1)
        if let line = fitted.dashedLines.first {
            #expect(abs(line.length - 54 * Self.millimetres) < 1e-6)
            #expect(abs(line.start.x - 300 * Self.millimetres) < 1e-6)
        }
    }

    @Test("two dashed lines one after the other on one line, a wider gap between, are two")
    func twoLines() throws {
        let content =
            Self.strokes([12, 3, 12], gaps: [3])
            + Self.strokes([12, 3, 12], gaps: [3], from: P(140, 300))
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 2 && fitted.dashedLines.count == 2)
        #expect(fitted.dashedLines.map(\.entities) == [0..<1, 1..<2])
        #expect(Set(fitted.drawing.entityLineTypes) == ["PDF_4200_1100_1100_1100"])
    }

    @Test("a solid line under the dashes, along them, does not stop the recovery")
    func overSolidLine() throws {
        let content = "90 300 m 170 300 l S\n" + Self.strokes([12, 3, 12, 3, 12], gaps: [3])
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 2 && fitted.dashedLines.count == 1)
        #expect(
            fitted.drawing.entityLineTypes == [PDF.continuousLineType, "PDF_4200_1100_1100_1100"])
    }

    @Test("a circle after a merged line keeps its fit, at its new entity index")
    func fitsMove() throws {
        let circle = ArcShapes.bezierArc(
            centre: P(300, 500), radius: 40, from: 0, sweep: 360, curves: 4)
        let content =
            Self.strokes([12, 3, 12, 3, 12], gaps: [3])
            + "\(FittedDrawingTests.operators(circle)) S\n"
        let fitted = try FittedDrawingTests.page(content).fittedDrawing(Self.merged)
        #expect(fitted.drawing.entities.count == 2 && fitted.fits.count == 1)
        #expect(fitted.fits.first?.entityIndex == 1)
        #expect(fitted.fit(atEntity: 1)?.shape == .circle)
        if case .circle = fitted.drawing.entities[1] {} else { Issue.record("no circle at 1") }
    }

    @Test("a line stroked with a dash array is left alone, and has its own name")
    func dashOperator() throws {
        let page = try FittedDrawingTests.page("[3 2] 0 d 100 100 m 300 100 l S")
        let fitted = page.fittedDrawing(Self.merged)
        #expect(fitted.dashedLines.isEmpty)
        #expect(fitted.drawing.entityLineTypes == ["PDF_1058_706"])
    }

    // MARK: Not dashed lines

    @Test("unequal gaps: a row of short lines is not a dashed line")
    func unequalGaps() throws {
        try Self.expectSolid(Self.strokes([6, 6, 6, 6], gaps: [3, 5, 4]), entities: 4)
        try Self.expectSolid(Self.strokes([12, 3, 12], gaps: [3, 3.4]), entities: 3)
    }

    @Test("a short stroke each side of a long one is a line broken twice")
    func brokenTwice() throws {
        try Self.expectSolid(Self.strokes([3, 12, 3], gaps: [3]), entities: 3)
    }

    @Test("three strokes of three lengths with equal gaps show no pattern")
    func threeLengths() throws {
        try Self.expectSolid(Self.strokes([12, 5, 8], gaps: [3]), entities: 3)
        try Self.expectSolid(Self.strokes([5, 8, 12], gaps: [3]), entities: 3)
        // Four strokes of four lengths: equal gaps alone, and no length seen twice.
        try Self.expectSolid(Self.strokes([7, 8, 12, 5], gaps: [3]), entities: 4)
        // One whole dash between two cut ones repeats nothing either.
        try Self.expectSolid(Self.strokes([4, 6, 5], gaps: [3]), entities: 3)
    }

    @Test("long lines with a small break between them are not dashes")
    func gapTooSmall() throws {
        try Self.expectSolid(Self.strokes([60, 60, 60, 60], gaps: [4]), entities: 4)
    }

    @Test("tick marks far apart along one line are not dashes")
    func gapTooWide() throws {
        try Self.expectSolid(Self.strokes([3, 3, 3, 3, 3], gaps: [9]), entities: 5)
    }

    @Test("the pieces of a line broken where others cross it are not dashes: their ends are met")
    func endsMet() throws {
        // The rungs of a ladder laid on its side: four pieces along one line, and at every end
        // inside the row a line that crosses it.
        var content = Self.strokes([6, 6, 6, 6], gaps: [4])
        for x in [106.0, 110, 116, 120, 126, 130] {
            content += "\(x) 290 m \(x) 310 l S\n"
        }
        try Self.expectSolid(content, entities: 10)
        // Without the crossing lines the same four are a dashed line.
        let alone = try FittedDrawingTests.page(Self.strokes([6, 6, 6, 6], gaps: [4]))
        #expect(alone.fittedDrawing(Self.merged).dashedLines.count == 1)
    }

    @Test("strokes with something else drawn between them are not one run")
    func notInOrder() throws {
        var content = ""
        for (index, x) in [100.0, 109, 118, 127].enumerated() {
            content += "\(x) 300 m \(x + 6) 300 l S\n"
            content += "400 \(500 + 10 * index) m 406 \(500 + 10 * index) l S\n"
        }
        try Self.expectSolid(content, entities: 8)
    }

    @Test("strokes in two widths or two colours are not one run")
    func differentStyle() throws {
        let dashes = Self.strokes([6, 6], gaps: [3])
        let more = Self.strokes([6, 6], gaps: [3], from: P(118, 300))
        try Self.expectSolid(dashes + "2 w\n" + more, entities: 4)
        try Self.expectSolid(dashes + "1 0 0 RG\n" + more, entities: 4)
        // In one style the four are a dashed line.
        let page = try FittedDrawingTests.page(dashes + more)
        #expect(page.fittedDrawing(Self.merged).dashedLines.count == 1)
    }

    @Test("two strokes are not enough")
    func twoStrokes() throws {
        try Self.expectSolid(Self.strokes([6, 6], gaps: [3]), entities: 2)
    }

    @Test("strokes side by side, or stepping off the line, are not one run")
    func notOnOneLine() throws {
        // Hatching: equal lines one above the other.
        var hatch = ""
        for y in [300.0, 303, 306, 309] { hatch += "100 \(y) m 106 \(y) l S\n" }
        try Self.expectSolid(hatch, entities: 4)
        // A staircase: each piece a little off the line of the others.
        try Self.expectSolid(
            Self.strokes([6, 6, 6, 6], gaps: [3], lift: [0, 0.5, 1, 1.5]), entities: 4)
        // Strokes that touch end to start have no gap.
        try Self.expectSolid(Self.strokes([6, 6, 6, 6], gaps: [0]), entities: 4)
    }

    @Test("a curved stroke between dashes ends the run")
    func curveBetween() throws {
        // Four dashes evenly spaced, with a curve drawn elsewhere between the second and third.
        let content =
            Self.strokes([6, 6], gaps: [3]) + "118 400 m 120 402 122 402 124 400 c S\n"
            + Self.strokes([6, 6], gaps: [3], from: P(118, 300))
        try Self.expectSolid(content, entities: 5)
    }

    // MARK: The pattern alone

    @Test("the pattern of a run is read from its lengths")
    func patterns() {
        let options = PDF.DashRecovery.merged
        func read(_ dashes: [Double], _ gap: Double) -> DashPattern? {
            DashPattern.read(
                dashes: dashes, gaps: Array(repeating: gap, count: dashes.count - 1),
                tolerance: 0.02, options: options)
        }
        #expect(read([4, 1, 4], 1)?.period == [4, 1])
        #expect(read([4, 1, 1, 4], 1)?.period == [4, 1, 1])
        #expect(read([2, 1, 4, 1, 4, 1, 3], 1)?.period == [4, 1])
        #expect(read([1, 2, 2, 2, 0.5], 1.5)?.period == [2])
        #expect(read([4, 1, 4], 1)?.measured == [4, 1, 1, 1])
        // The dashes of one length are given one length: their mean.
        #expect(read([4, 1.01, 0.99, 4.02], 1)?.period == [4.02, 1, 1])
        #expect(read([2, 2.01, 2.02, 2.03], 1)?.period == [2.02])
        // Three lengths in a period are no line type.
        #expect(read([4, 2, 1, 4, 2, 1], 1) == nil)
        #expect(read([1, 4, 1], 1) == nil)
        #expect(read([4, 2.5, 1], 1) == nil)
        #expect(read([4, 4], 1) == nil)
    }

    @Test("a measured length is named to two significant figures")
    func twoFigures() {
        #expect(DashPattern.twoFigures(3.1962) == 3.2)
        #expect(DashPattern.twoFigures(0.635) == 0.64)
        #expect(DashPattern.twoFigures(10.477) == 10)
        #expect(DashPattern.twoFigures(0.0212) == 0.021)
        #expect(DashPattern.twoFigures(0.0004) == 0)
        #expect(
            PDF.lineTypeName(ofDash: DashPattern(period: [0.9313, 0.4022], gap: 0.5292).rounded)
                == "PDF_930_530_400_530")
    }

    @Test("the tolerance grows with the grid the page is rounded to")
    func gridTolerance() {
        let options = PDF.DashRecovery.merged
        #expect(options.tolerance(step: 0.0017) == 0.02)
        #expect(abs(options.tolerance(step: 0.0847) - 2.2 * 0.0847) < 1e-12)
        #expect(options.tolerance(step: .nan) == 0.02)
    }
}
