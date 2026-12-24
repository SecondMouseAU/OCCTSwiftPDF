import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Every entity of a page's drawing says how it was stroked: the dash pattern of its path as a
/// line type, named from the pattern alone, with a record of the pattern in the drawing's table.
@Suite("Line types")
struct LineTypeTests {
    typealias P = ArcShapes.P

    static let millimetres = 25.4 / 72
    /// `[3 2] 0 d`: 3 points drawn and 2 skipped are 1.058 mm and 0.706 mm.
    static let dashed = "PDF_1058_706"
    /// `[12 3 2 3] 0 d`: a long dash, a gap, a short dash, a gap.
    static let chain = "PDF_4233_1058_706_1058"

    /// The line type of each entity, as the drawing resolves it.
    static func lineTypes(_ drawing: DXF.Drawing) -> [String] {
        drawing.entities.indices.map { drawing.effectiveLineType(ofEntityAt: $0) }
    }

    /// The record of the line type called `name`, checked against the points of its dash array.
    static func expectRecord(_ drawing: DXF.Drawing, _ name: String, points: [Double]) {
        let record = drawing.lineType(named: name)
        #expect(record != nil)
        guard let record else { return }
        #expect(record.pattern.count == points.count && !record.isContinuous)
        for (index, length) in zip(points.indices, points) where index < record.pattern.count {
            // A dash is positive and a gap negative, in millimetres on the paper, each a whole
            // number of micrometres.
            let rounded = (length * millimetres * 1000).rounded() / 1000
            #expect(record.pattern[index] == (index % 2 == 0 ? rounded : -rounded))
        }
        let period = points.reduce(0) { $0 + ($1 * millimetres * 1000).rounded() / 1000 }
        #expect(abs(record.patternLength - period) < 1e-12)
        // A gap of no length would be a negative zero, which a DXF reads as a dot.
        #expect(!record.pattern.contains { $0 == 0 && $0.sign == .minus })
        #expect(record.identity.locator == "LTYPE:\(name)")
    }

    @Test("a dashed line carries its pattern as a line type, in drawing() and in fittedDrawing()")
    func dashedLine() throws {
        let page = try FittedDrawingTests.page("[3 2] 0 d 100 100 m 300 100 l S")
        for drawing in [page.drawing(), page.fittedDrawing().drawing] {
            #expect(drawing.counts.line == 1 && drawing.entities.count == 1)
            #expect(drawing.entityLineTypes == [Self.dashed])
            #expect(Self.lineTypes(drawing) == [Self.dashed])
            #expect(drawing.lineTypes.map(\.name) == [PDF.continuousLineType, Self.dashed])
            Self.expectRecord(drawing, Self.dashed, points: [3, 2])
        }
    }

    @Test("a solid line is Continuous, and so is a dash array with no gap in it")
    func solid() throws {
        for dash in ["", "[] 0 d", "[3 0] 0 d", "[0 0] 0 d"] {
            let page = try FittedDrawingTests.page(
                "\(dash) 100 100 m 300 100 l S 100 200 m 200 200 l 200 300 l S")
            for drawing in [page.drawing(), page.fittedDrawing().drawing] {
                #expect(drawing.entities.count == 2)
                #expect(drawing.entityLineTypes == ["Continuous", "Continuous"])
                #expect(drawing.lineTypes.map(\.name) == ["Continuous"])
                #expect(drawing.lineTypes.first?.isContinuous == true)
            }
        }
    }

    @Test("a dashed arc is an ARC of the pattern's line type, beside a solid one")
    func dashedArc() throws {
        let hidden = ArcShapes.bezierArc(
            centre: P(300, 400), radius: 62, from: 10, sweep: 90, curves: 1)
        let visible = ArcShapes.bezierArc(
            centre: P(300, 400), radius: 62, from: 180, sweep: 90, curves: 1)
        let page = try FittedDrawingTests.page(
            "[3 2] 0 d \(FittedDrawingTests.operators(hidden)) S "
                + "[] 0 d \(FittedDrawingTests.operators(visible)) S")
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.arc == 2 && fitted.fits.count == 2)
        #expect(fitted.drawing.entityLineTypes == [Self.dashed, "Continuous"])
        for fit in fitted.fits {
            #expect(
                fitted.drawing.entityLineTypes[fit.entityIndex]
                    == PDF.lineTypeName(ofDash: fit.dash))
        }
        Self.expectRecord(fitted.drawing, Self.dashed, points: [3, 2])
        // The unrecovered read has the same line types on its splines.
        #expect(page.drawing().entityLineTypes == [Self.dashed, "Continuous"])
    }

    @Test("a dashed ellipse is an ELLIPSE of the pattern's line type, and its fit has the dash")
    func dashedEllipse() throws {
        let curves = ArcShapes.ellipseCurves(centre: P(300, 400), a: 90, b: 54)
        let page = try FittedDrawingTests.page(
            "[3 2] 0 d \(FittedDrawingTests.operators(curves)) S")
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.ellipse == 1 && fitted.drawing.entities.count == 1)
        #expect(fitted.drawing.entityLineTypes == [Self.dashed])
        let fit = try #require(fitted.ellipses.first)
        #expect(fit.dash.count == 2 && PDF.lineTypeName(ofDash: fit.dash) == Self.dashed)
        if fit.dash.count == 2 {
            #expect(abs(fit.dash[0] - 3 * Self.millimetres) < 1e-9)
            #expect(abs(fit.dash[1] - 2 * Self.millimetres) < 1e-9)
        }
        // A solid one reports no dash.
        let plain = try FittedDrawingTests.page(FittedDrawingTests.operators(curves) + " S")
            .fittedDrawing()
        #expect(plain.ellipses.first?.dash == [] && plain.drawing.entityLineTypes == ["Continuous"])
    }

    @Test("a dashed chain of curves is one spline of the pattern's line type")
    func dashedSplineChain() throws {
        let wave = ArcShapes.waveCurves(
            origin: P(200, 200), wavelength: 200, amplitude: 40, count: 4)
        let page = try FittedDrawingTests.page("[3 2] 0 d \(FittedDrawingTests.operators(wave)) S")
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.spline == 1 && fitted.drawing.entities.count == 1)
        #expect(fitted.drawing.entityLineTypes == [Self.dashed])
        let chain = try #require(fitted.chains.first)
        #expect(chain.input == .curves && PDF.lineTypeName(ofDash: chain.dash) == Self.dashed)
        // drawing() has a spline for each curve, each of the same line type.
        #expect(page.drawing().entityLineTypes == Array(repeating: Self.dashed, count: 4))
    }

    @Test("dashed chords smoothed to one spline keep the pattern's line type")
    func dashedSmoothedChords() throws {
        let chords = ChordStandOffTests.flattenedWave(amplitude: 8, wavelength: 30, waves: 1.5)
        let page = try FittedDrawingTests.page(
            "[3 2] 0 d \(FittedDrawingTests.operators(chords)) S")
        let fitted = page.fittedDrawing()
        let chain = try #require(fitted.chains.first)
        #expect(fitted.chains.count == 1 && chain.input == .lines)
        #expect(PDF.lineTypeName(ofDash: chain.dash) == Self.dashed)
        #expect(fitted.drawing.entityLineTypes[chain.entityIndex] == Self.dashed)
        #expect(fitted.drawing.entityLineTypes.allSatisfy { $0 == Self.dashed })
    }

    @Test("a chord circle that is dashed is a CIRCLE of the pattern's line type")
    func dashedChordCircle() throws {
        let chords = ArcShapes.flattened(centre: P(300, 400), radius: 62, segments: 48)
        let page = try FittedDrawingTests.page(
            "[3 2] 0 d \(FittedDrawingTests.operators(chords)) S")
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 1 && fitted.drawing.entities.count == 1)
        #expect(fitted.drawing.entityLineTypes == [Self.dashed])
        #expect(fitted.fits.first.map { PDF.lineTypeName(ofDash: $0.dash) } == Self.dashed)
    }

    @Test("a chain-dashed centre line has a pattern of four, named from its longest dash")
    func centreLine() throws {
        let page = try FittedDrawingTests.page(
            "[12 3 2 3] 0 d 100 100 m 300 100 l S [2 3 12 3] 0 d 100 200 m 300 200 l S "
                + "[3 2] 0 d 100 300 m 300 300 l S")
        let drawing = page.drawing()
        // The second line draws the same pattern from its short dash: the phase is not read, so
        // where a period starts says nothing, and the two are one line type.
        #expect(drawing.entityLineTypes == [Self.chain, Self.chain, Self.dashed])
        #expect(drawing.lineTypes.map(\.name) == ["Continuous", Self.chain, Self.dashed])
        Self.expectRecord(drawing, Self.chain, points: [12, 3, 2, 3])
        #expect(page.fittedDrawing().drawing.entityLineTypes == drawing.entityLineTypes)
    }

    @Test("an odd dash array is gone through twice, and a period written twice is one period")
    func oddArray() throws {
        let page = try FittedDrawingTests.page(
            "[3] 0 d 100 100 m 300 100 l S [1 2 3] 0 d 100 200 m 300 200 l S "
                + "[3 2 3 2] 0 d 100 300 m 300 300 l S")
        let drawing = page.drawing()
        let odd = "PDF_1058_353_706_1058_353_706"
        #expect(drawing.entityLineTypes == ["PDF_1058_1058", odd, Self.dashed])
        Self.expectRecord(drawing, "PDF_1058_1058", points: [3, 3])
        // 1 2 3 1 2 3 from its longest dash.
        Self.expectRecord(drawing, odd, points: [3, 1, 2, 3, 1, 2])
        Self.expectRecord(drawing, Self.dashed, points: [3, 2])
    }

    @Test("the same pattern has one name on two pages, under another transform too")
    func twoPages() throws {
        var pdf = MiniPDF(content: "[3 2] 0 d 100 100 m 300 100 l S")
        pdf.morePages = [
            // The dash is in the units of the transform in force when the path is stroked.
            MiniPDF.MorePage(
                content: "0.24 0 0 0.24 0 0 cm [12.5 8.33333333] 0 d 100 100 m 900 100 l S"),
            MiniPDF.MorePage(content: "100 100 m 300 100 l S"),
        ]
        let document = try PDF.read(contentsOf: try pdf.file())
        #expect(document.pages.count == 3)
        let drawings = document.pages.map { $0.drawing() }
        #expect(drawings.map(\.entityLineTypes) == [[Self.dashed], [Self.dashed], ["Continuous"]])
        #expect(drawings[0].lineTypes.map(\.name) == drawings[1].lineTypes.map(\.name))
        // A second read gives the same names.
        let again = try PDF.read(contentsOf: try pdf.file()).pages.map { $0.drawing() }
        #expect(again.map(\.entityLineTypes) == drawings.map(\.entityLineTypes))
    }

    @Test("line types line up with the entities: a text has none, and only those in use are listed")
    func alignment() throws {
        var pdf = MiniPDF(
            content: "100 100 m 300 100 l S BT /F1 10 Tf 100 150 Td (HIDDEN) Tj ET "
                + "[3 2] 0 d 100 200 m 300 200 l 300 300 l S "
                + "[9 9] 0 d 0 0 m 612 0 l 612 792 l 0 792 l h S")
        pdf.objects = [MiniPDF.helvetica]
        pdf.resources = "<< /Font << /F1 {1} >> >>"
        let page = try #require(try PDF.read(contentsOf: try pdf.file()).pages.first)
        for drawing in [page.drawing(), page.fittedDrawing().drawing] {
            #expect(drawing.entities.count == 3)
            #expect(drawing.entityLineTypes.count == drawing.entities.count)
            #expect(drawing.identities.count == drawing.entities.count)
            // The line, the polyline, then the text, which has no stroke and so no line type of
            // its own: it resolves to its layer's.
            #expect(drawing.entityLineTypes == ["Continuous", Self.dashed, nil])
            #expect(Self.lineTypes(drawing) == ["Continuous", Self.dashed, "Continuous"])
            // The page border is not drawn, so its pattern is in no record.
            #expect(drawing.skipped["PAGE BORDER"] == 1)
            #expect(drawing.lineTypes.map(\.name) == ["Continuous", Self.dashed])
        }
    }

    @Test("a name is the pattern in whole micrometres, whatever the order it was met in")
    func names() {
        #expect(PDF.lineTypeName(ofDash: []) == "Continuous")
        #expect(PDF.lineTypeName(ofDash: [3, 1.5]) == "PDF_3000_1500")
        #expect(PDF.lineTypeName(ofDash: [3.0004, 1.4996]) == "PDF_3000_1500")
        #expect(PDF.lineTypeName(ofDash: [0, 2]) == "PDF_0_2000")
        #expect(PDF.lineTypeName(ofDash: [1, 1, 6, 1]) == "PDF_6000_1000_1000_1000")
        #expect(PDF.lineTypeName(ofDash: [6, 1, 1, 1]) == "PDF_6000_1000_1000_1000")
        // Two dashes of one length: the longer gap after it decides.
        #expect(PDF.lineTypePattern(ofDash: [2, 1, 2, 3]) == [2, 3, 2, 1])
        // No pattern at all is the solid line.
        #expect(PDF.lineTypeName(ofDash: [3]) == "Continuous")
        #expect(PDF.lineTypeName(ofDash: [3, -1]) == "Continuous")
        #expect(PDF.lineTypeName(ofDash: [3, .infinity]) == "Continuous")
        #expect(PDF.lineTypeName(ofDash: [1e30, 1]).hasPrefix("PDF_"))
        // Only letters, digits and the underscore.
        let allowed = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
        #expect(PDF.lineTypeName(ofDash: [0.3528, 0.7056]).allSatisfy { allowed.contains($0) })
    }

    @Test("strokes of two patterns in one path's place stay entities of their own patterns")
    func neverMerged() throws {
        // A line drawn in two strokes that meet end to end, one dashed: two lines, not a polyline.
        let page = try FittedDrawingTests.page(
            "100 100 m 200 100 l S [3 2] 0 d 200 100 m 300 100 l S")
        for drawing in [page.drawing(), page.fittedDrawing().drawing] {
            #expect(drawing.counts.line == 2 && drawing.entities.count == 2)
            #expect(drawing.entityLineTypes == ["Continuous", Self.dashed])
        }
        // An ellipse drawn as two strokes of different patterns is no one ELLIPSE.
        let curves = ArcShapes.ellipseCurves(centre: P(300, 400), a: 90, b: 54)
        let halves = try FittedDrawingTests.page(
            "\(FittedDrawingTests.operators(Array(curves[..<2]))) S "
                + "[3 2] 0 d \(FittedDrawingTests.operators(Array(curves[2...]))) S"
        ).fittedDrawing()
        #expect(halves.drawing.entities.count == 2)
        #expect(halves.drawing.entityLineTypes == ["Continuous", Self.dashed])
        for fit in halves.ellipses {
            #expect(
                halves.drawing.entityLineTypes[fit.entityIndex]
                    == PDF.lineTypeName(ofDash: fit.dash))
        }
    }

    @Test("a period that repeats to the micrometre is one period, and the record is the name's")
    func canonical() throws {
        // The second dash is longer by less than a tenth of a micrometre: the same line.
        let page = try FittedDrawingTests.page(
            "[3 2 3.0002 2] 0 d 100 100 m 300 100 l S [3.0001 2] 0 d 100 200 m 300 200 l S "
                + "[3 2] 0 d 100 300 m 300 300 l S")
        let drawing = page.drawing()
        #expect(drawing.entityLineTypes == [Self.dashed, Self.dashed, Self.dashed])
        #expect(drawing.lineTypes.count == 2)
        // The record is the rounded pattern, whichever stroke came first.
        #expect(drawing.lineType(named: Self.dashed)?.pattern == [1.058, -0.706])
        let other = try FittedDrawingTests.page("[3 2] 0 d 100 300 m 300 300 l S").drawing()
        #expect(other.lineTypes == drawing.lineTypes)
        #expect(PDF.lineTypeName(ofDash: [3, 1.5, 3.0002, 1.5]) == "PDF_3000_1500")
        #expect(PDF.lineTypePattern(ofDash: [3.0004, 1.4996]) == [3, 1.5])
        // 4.5 points is 1587.5 micrometres: a half goes up, whichever side arithmetic left it.
        let half = 4.5 * 25.4 / 72
        for noise in [1 - 1e-13, 1, 1 + 1e-13] {
            #expect(PDF.lineTypeName(ofDash: [12 * 25.4 / 72, half * noise]) == "PDF_4233_1588")
        }
        let scaled = try FittedDrawingTests.page(
            "[12 4.5] 0 d 100 100 m 300 100 l S q 0.24 0 0 0.24 0 0 cm [50 18.75] 0 d "
                + "400 800 m 1200 800 l S Q"
        ).drawing()
        #expect(scaled.entityLineTypes == ["PDF_4233_1588", "PDF_4233_1588"])
        // A start chosen on the rounded lengths: these differ by less than the rounding.
        #expect(PDF.lineTypeName(ofDash: [3, 1, 3.0003, 2]) == "PDF_3000_2000_3000_1000")
        #expect(PDF.lineTypeName(ofDash: [3.0003, 1, 3, 2]) == "PDF_3000_2000_3000_1000")
    }

    @Test("a gap of no length joins its dashes, and a dash of no length is a dot")
    func zeroLengths() throws {
        let page = try FittedDrawingTests.page(
            "[3 0 2 1] 0 d 100 100 m 300 100 l S [0 2] 0 d 100 200 m 300 200 l S")
        let drawing = page.drawing()
        // 3 and 2 points drawn with nothing between them are 5 points drawn.
        #expect(drawing.entityLineTypes == ["PDF_1764_353", "PDF_0_706"])
        Self.expectRecord(drawing, "PDF_1764_353", points: [5, 1])
        #expect(drawing.lineType(named: "PDF_0_706")?.pattern == [0, -0.706])
        #expect(PDF.lineTypeName(ofDash: [3, 0, 2, 1]) == "PDF_5000_1000")
        #expect(PDF.lineTypeName(ofDash: [2, 1, 3, 0]) == "PDF_5000_1000")
        #expect(PDF.lineTypeName(ofDash: [3, 0.0004, 2, 1]) == "PDF_5000_1000")
        #expect(PDF.lineTypeName(ofDash: [0, 0, 2, 1]) == "PDF_2000_1000")
        // Nothing left to skip, or nothing that can be seen: a solid line.
        #expect(PDF.lineTypeName(ofDash: [3, 0, 2, 0.0004]) == "Continuous")
        #expect(PDF.lineTypeName(ofDash: [0.0002, 0.0003]) == "Continuous")
        #expect(PDF.lineTypePattern(ofDash: [0.0002, 0.0003]).isEmpty)
    }

    @Test("a period too long for an LTYPE record is named by a hash of its lengths")
    func longPeriod() {
        let long = (1...14).map { Double($0) }
        let name = PDF.lineTypeName(ofDash: long)
        #expect(name.hasPrefix("PDF_H") && name.count == 21)
        #expect(name == PDF.lineTypeName(ofDash: long.map { $0 + 0.0002 }))
        #expect(name != PDF.lineTypeName(ofDash: long.reversed()))
        // The record still has every length, from the longest dash.
        #expect(PDF.lineTypePattern(ofDash: long).count == 14)
        #expect(PDF.lineTypePattern(ofDash: long).first == 13)
        // Twelve are named by their lengths, well inside a DXF symbol name.
        let twelve = PDF.lineTypeName(ofDash: (1...12).map { Double($0) * 1e11 })
        #expect(twelve.hasPrefix("PDF_1") && twelve.count < 255)
        let huge = PDF.lineTypeName(
            ofDash: Array(repeating: [1e30, 1e29], count: 6).flatMap { $0 })
        #expect(huge.count < 255)
    }

    @Test("the working drawing of a dimension rebuild keeps its line types beside its entities")
    func arrowheadPoints() throws {
        var sheet = DimensionSheet()
        sheet.column(x: 30, y: 60, count: 6, scale: 2, extensionLines: false, arrowheads: true)
        let page = try sheet.page()
        let plain = page.drawing()
        let working = page.workingDrawing(arrowheads: true)
        #expect(working.counts.point > 0 && working.entities.count > plain.entities.count)
        #expect(working.entityLineTypes.count == working.entities.count)
        #expect(working.identities.count == working.entities.count)
        #expect(
            Array(working.entityLineTypes.prefix(plain.entities.count)) == plain.entityLineTypes)
        // A tip is a point: it has no stroke and no line type.
        #expect(working.entityLineTypes.dropFirst(plain.entities.count).allSatisfy { $0 == nil })
    }
}
