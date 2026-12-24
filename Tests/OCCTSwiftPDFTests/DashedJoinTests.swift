import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Arcs are joined only within one stroke style: a circle drawn partly dashed (hidden) and partly
/// solid (visible) is not one circle, and each arc's fit says how it was dashed.
@Suite("Joining and dash patterns")
struct DashedJoinTests {
    typealias P = ArcShapes.P

    static let centre = P(300, 400)
    static let radius = 62.0
    /// Where the circle changes between visible and hidden, in degrees.
    static let cuts = (272.7, 320.4)
    static let millimetres = 25.4 / 72

    /// One circle as three strokes: 0 to the first cut, between the cuts, and on to 360, each
    /// after the dash operator given for it.
    static func page(dashes: [String], cuts: (Double, Double) = cuts) throws -> PDF.Page {
        let spans = [(0.0, cuts.0, 4), (cuts.0, cuts.1, 1), (cuts.1, 360.0, 1)]
        var content = ""
        for (span, dash) in zip(spans, dashes) {
            let arc = ArcShapes.bezierArc(
                centre: centre, radius: radius, from: span.0, sweep: span.1 - span.0,
                curves: span.2)
            content += "\(dash) d \(FittedDrawingTests.operators(arc)) S\n"
        }
        return try FittedDrawingTests.page(content)
    }

    /// The fit whose arc starts nearest `degrees`.
    static func fit(startingAt degrees: Double, in fitted: PDF.FittedDrawing) -> PDF.ArcFit? {
        fitted.fits.first { $0.shape == .arc && abs($0.startDeg - degrees) < 0.05 }
    }

    @Test("a solid arc, a dashed arc and a solid arc on one circle are not one circle")
    func dashedPartStaysApart() throws {
        let page = try Self.page(dashes: ["[] 0", "[3 2] 0", "[] 0"])
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 0 && fitted.drawing.counts.spline == 0)
        // The two solid strokes meet at 0 degrees in one style, so they are one arc; the dashed
        // stroke is an arc of its own.
        #expect(fitted.drawing.counts.arc == 2 && fitted.fits.count == 2)
        let hidden = try #require(Self.fit(startingAt: Self.cuts.0, in: fitted))
        #expect(abs(hidden.endDeg - Self.cuts.1) < 0.05)
        #expect(hidden.sources.count == 1 && hidden.segments == 1)
        #expect(hidden.dash.count == 2)
        if hidden.dash.count == 2 {
            #expect(abs(hidden.dash[0] - 3 * Self.millimetres) < 1e-9)
            #expect(abs(hidden.dash[1] - 2 * Self.millimetres) < 1e-9)
        }
        let visible = try #require(Self.fit(startingAt: Self.cuts.1, in: fitted))
        #expect(abs(visible.endDeg - Self.cuts.0) < 0.05)
        #expect(visible.sources.count == 2 && visible.segments == 5 && visible.dash.isEmpty)
        for fit in fitted.fits {
            #expect(abs(fit.radius - Self.radius * Self.millimetres) < 0.005)
            if case .arc = fitted.drawing.entities[fit.entityIndex] {
            } else {
                Issue.record("the fit's entity is not an arc")
            }
        }
    }

    @Test("three solid strokes on one circle are still one circle")
    func solidStrokesJoin() throws {
        let page = try Self.page(dashes: ["[] 0", "[] 0", "[] 0"])
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 1 && fitted.drawing.counts.arc == 0)
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle && fit.sources.count == 3 && fit.dash.isEmpty)
    }

    @Test("strokes of one dash pattern on one circle are one circle, with the pattern in its fit")
    func oneDashPatternJoins() throws {
        // `[3]` is `[3 3]`, and an array of zeros draws a solid line.
        let page = try Self.page(dashes: ["[3 3] 0", "[3] 0", "[3 3] 1"])
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 1 && fitted.drawing.counts.arc == 0)
        let fit = try #require(fitted.fits.first)
        #expect(fit.dash.count == 2 && fit.sources.count == 3)
        let solid = try Self.page(dashes: ["[] 0", "[0] 0", "[0 0] 0"]).fittedDrawing()
        #expect(solid.drawing.counts.circle == 1 && solid.fits.first?.dash.isEmpty == true)
    }

    @Test("strokes of two dash patterns on one circle stay apart")
    func twoDashPatternsStayApart() throws {
        let page = try Self.page(dashes: ["[3 2] 0", "[6 2 1 2] 0", "[3 2] 0"])
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 0 && fitted.drawing.counts.arc == 2)
        let chain = try #require(Self.fit(startingAt: Self.cuts.0, in: fitted))
        #expect(chain.dash.count == 4 && chain.sources.count == 1)
    }

    @Test("a dashed piece too short to be an arc alone is one beside the rest of its circle")
    func shortDashedPiece() throws {
        // 15 degrees, under the 25 a run of curves needs: the whole circle is what is measured.
        let cuts = (272.7, 287.7)
        let page = try Self.page(dashes: ["[] 0", "[3 2] 0", "[] 0"], cuts: cuts)
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 0 && fitted.drawing.counts.arc == 2)
        #expect(fitted.drawing.counts.spline == 0)
        let hidden = try #require(Self.fit(startingAt: cuts.0, in: fitted))
        #expect(abs(hidden.endDeg - cuts.1) < 0.05 && hidden.dash.count == 2)
        #expect(abs(hidden.radius - Self.radius * Self.millimetres) < 0.01)
        // The same piece with nothing beside it stays a curve, as before.
        let alone = ArcShapes.bezierArc(
            centre: Self.centre, radius: Self.radius, from: cuts.0, sweep: 15, curves: 1)
        let lone = try FittedDrawingTests.page(
            "[3 2] 0 d \(FittedDrawingTests.operators(alone)) S"
        ).fittedDrawing()
        #expect(lone.fits.isEmpty && lone.drawing.counts.spline == 1)
    }

    @Test("the style of a stroke is its layer, colour and dash pattern, not its width")
    func styleKey() {
        func path(dash: [Double], width: Double = 1, colour: PDF.Colour = .black) -> PDF.Path {
            PDF.Path(
                subpaths: [], paint: .stroke, evenOdd: false, lineWidth: width, dash: dash,
                strokeColour: colour, fillColour: .black, layer: nil,
                source: PDF.Source(page: 1, operatorIndex: 0))
        }
        let solid = StrokeStyle(of: path(dash: []))
        #expect(solid == StrokeStyle(of: path(dash: [0, 0])))
        #expect(solid == StrokeStyle(of: path(dash: [], width: 3)))
        #expect(solid != StrokeStyle(of: path(dash: [3, 2])))
        #expect(
            solid != StrokeStyle(of: path(dash: [], colour: PDF.Colour(red: 1, green: 0, blue: 0))))
        #expect(StrokeStyle(of: path(dash: [3])) == StrokeStyle(of: path(dash: [3, 3])))
        #expect(StrokeStyle(of: path(dash: [3, 2])) != StrokeStyle(of: path(dash: [2, 3])))
        #expect(solid.key != StrokeStyle(of: path(dash: [3, 2])).key)
    }
}
