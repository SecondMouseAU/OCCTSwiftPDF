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
        #expect(fit.sources.count == 3)
        // The lengths are those of the stroke drawn first, in millimetres.
        #expect(fit.dash == [3 * Self.millimetres, 3 * Self.millimetres])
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

    @Test("an odd array of three lengths is the pattern of six it draws")
    func oddArrayOfThree() throws {
        let page = try Self.page(dashes: ["[3 2 1] 0", "[3 2 1 3 2 1] 0", "[3 2 1] 0"])
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 1 && fitted.drawing.counts.arc == 0)
        let fit = try #require(fitted.fits.first)
        #expect(fit.sources.count == 3)
        #expect(fit.dash == [3, 2, 1, 3, 2, 1].map { $0 * Self.millimetres })
        // The same lengths in another order are another pattern.
        let other = try Self.page(dashes: ["[3 2 1] 0", "[3 1 2] 0", "[3 2 1] 0"])
        #expect(other.fittedDrawing().drawing.counts.circle == 0)
    }

    @Test("a dash array that repeats its period, or has no gap, is read as what it draws")
    func whatAnArrayDraws() throws {
        #expect(StrokeStyle.pattern(of: [3, 2, 3, 2]) == [3, 2])
        #expect(StrokeStyle.pattern(of: [3, 3, 3]) == [3, 3])
        #expect(StrokeStyle.pattern(of: [3]) == [3, 3])
        #expect(StrokeStyle.pattern(of: [3, 2, 1]) == [3, 2, 1, 3, 2, 1])
        #expect(StrokeStyle.pattern(of: [3, 2, 3, 1]) == [3, 2, 3, 1])
        // No gap: a solid line, as are no dash at all and lengths that are not lengths.
        #expect(StrokeStyle.pattern(of: [3, 0]).isEmpty)
        #expect(StrokeStyle.pattern(of: [3, 0, 2, 0]).isEmpty)
        #expect(StrokeStyle.pattern(of: [0, 0]).isEmpty && StrokeStyle.pattern(of: []).isEmpty)
        #expect(StrokeStyle.pattern(of: [3, -2]).isEmpty)
        #expect(StrokeStyle.pattern(of: [3, .infinity]).isEmpty)
        #expect(StrokeStyle.pattern(of: [.nan, 2]).isEmpty)
        #expect(StrokeStyle.pattern(of: [1e20, 2]).isEmpty)
        // A gap with nothing drawn is still a pattern.
        #expect(StrokeStyle.pattern(of: [0, 3]) == [0, 3])
        // On the page: strokes that draw the same line join, whatever their arrays.
        let same = try Self.page(dashes: ["[3 2] 0", "[3 2 3 2] 0", "[3 2 3 2 3 2] 0"])
        #expect(same.fittedDrawing().drawing.counts.circle == 1)
        let solid = try Self.page(dashes: ["[] 0", "[3 0] 0", "[5 0 2 0] 0"]).fittedDrawing()
        #expect(solid.drawing.counts.circle == 1 && solid.fits.first?.dash.isEmpty == true)
    }

    @Test("a dash length too long to number is a solid line, and the page is still read")
    func hugeDash() throws {
        let page = try Self.page(
            dashes: ["[] 0", "[99999999999999999999] 0", "[99999999999999999999 2] 0"])
        #expect(page.paths.count == 3)
        let fitted = page.fittedDrawing()
        #expect(fitted.drawing.counts.circle == 1 && fitted.fits.first?.dash.isEmpty == true)
    }

    @Test("one pattern under two transforms is one class, however its lengths round")
    func roundingOfAPattern() {
        var classes = DashClasses()
        #expect(classes.index(of: []) == 0)
        let first = classes.index(of: [3.0005, 2])
        #expect(first == 1)
        // A half step of a thousandth apart, which rounded lengths would tell apart.
        #expect(classes.index(of: [3.0005 * (1 + 1e-12), 2]) == first)
        #expect(classes.index(of: [3.000_499_999_9, 2 * (1 - 1e-9)]) == first)
        #expect(classes.index(of: [3.01, 2]) == 2)
        #expect(classes.index(of: [3.0005, 2, 3.0005, 1]) == 3)
        #expect(classes.index(of: []) == 0 && classes.index(of: [3.0005, 2]) == first)
        #expect(
            StrokeStyle.samePattern([3, 2], [3, 2]) && !StrokeStyle.samePattern([3, 2], [2, 3]))
        #expect(!StrokeStyle.samePattern([3, 2], []) && StrokeStyle.samePattern([], []))
    }

    @Test("arcs whose ends are too far out to number, or not numbers, join nothing")
    func endsOutOfRange() {
        let runs = (0..<2).map {
            ArcShapes.bezierArc(
                centre: Self.centre, radius: 20, from: Double($0) * 90, sweep: 90, curves: 1)
        }
        let arcs = ArcRecoveryTests.arcs(runs)
        #expect(arcs.count == 2)
        #expect(ArcJoining.join(arcs, keys: ["", ""], ArcRecoveryTests.options).count == 1)
        for shift in [1e300, Double.infinity, Double.nan, -1e19] {
            let moved = arcs.map { arc in
                var arc = arc
                arc.points = arc.points.map { $0 + SIMD2(shift, shift) }
                return arc
            }
            #expect(ArcJoining.join(moved, keys: ["", ""], ArcRecoveryTests.options).isEmpty)
            #expect(
                ArcJoining.wholeSweeps(moved, keys: ["", ""], ArcRecoveryTests.options).count == 2)
        }
    }

    // MARK: With a curve that carries an arc on

    /// Two arcs of 15 degrees on one circle, each stroked after its dash operator.
    ///
    /// The first is from 330 to 345 degrees and the second on to 0, where a curve leaves the
    /// circle with its tangent and curvature: the second is a piece of that curve.
    static func carriedOn(
        dashes: (String, String), _ options: PDF.ArcFitting
    ) throws -> PDF.FittedDrawing {
        let radius = 40.0
        let first = ArcShapes.bezierArc(
            centre: CurveContinuationTests.centre, radius: radius, from: 330, sweep: 15, curves: 1)
        let second = ArcShapes.bezierArc(
            centre: CurveContinuationTests.centre, radius: radius, from: 345, sweep: 15, curves: 1)
        let leaving = CurveContinuationTests.leaving(radius: radius)
        let content =
            "\(dashes.0) d \(FittedDrawingTests.operators(first)) S\n"
            + "\(dashes.1) d \(FittedDrawingTests.operators(second)) S\n"
            + "\(dashes.1) d \(FittedDrawingTests.operators(leaving)) S\n"
        return try FittedDrawingTests.page(content).fittedDrawing(options)
    }

    /// The fits that lie between 330 and 360 degrees of the circle the two arcs are on.
    static func onTheCircle(_ fitted: PDF.FittedDrawing) -> [PDF.ArcFit] {
        fitted.fits.filter {
            $0.shape == .arc && $0.startDeg > 329 && $0.sweepDeg < 31
                && abs($0.radius - 40 * millimetres) < 0.05
        }
    }

    @Test("a part beside a piece of a longer curve is judged without it, whichever is dashed")
    func wholeWithoutAPiece() throws {
        let always = PDF.ArcFitting(curveContinuation: .always)
        for dashes in [("[3 2] 0", "[] 0"), ("[] 0", "[3 2] 0")] {
            // Without the rule the two parts make 30 degrees, so each is an arc.
            let before = try Self.carriedOn(dashes: dashes, PDF.ArcFitting())
            #expect(Self.onTheCircle(before).count == 2)
            // With it the second is given back, and the first is 15 degrees alone: no arc.
            let after = try Self.carriedOn(dashes: dashes, always)
            #expect(Self.onTheCircle(after).isEmpty)
        }
        // In one pattern the two are one run, and the same holds, as it did.
        let joined = try Self.carriedOn(dashes: ("[] 0", "[] 0"), always)
        #expect(Self.onTheCircle(joined).isEmpty)
    }

    @Test("the style of a stroke is its layer, colour and dash pattern, not its width")
    func styleKey() {
        func style(dash: [Double], width: Double = 1, colour: PDF.Colour = .black) -> String {
            let path = PDF.Path(
                subpaths: [], paint: .stroke, evenOdd: false, lineWidth: width, dash: dash,
                strokeColour: colour, fillColour: .black, layer: nil,
                source: PDF.Source(page: 1, operatorIndex: 0))
            let style = StrokeStyle(of: path)
            return style.key(dashClass: style.dash.isEmpty ? 0 : 1)
        }
        let solid = style(dash: [])
        #expect(solid == style(dash: [0, 0]) && solid == style(dash: [3, 0]))
        #expect(solid == style(dash: [], width: 3))
        #expect(solid != style(dash: [3, 2]))
        #expect(solid != style(dash: [], colour: PDF.Colour(red: 1, green: 0, blue: 0)))
    }
}
