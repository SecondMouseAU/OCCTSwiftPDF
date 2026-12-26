import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A subpath of curves that closes on itself and that the tolerances cut into arcs is put to
/// the test whole (issue 98): a circle of four grid steps in radius is one `CIRCLE`.
@Suite("Closed curve circle")
struct ClosedCurveCircleTests {
    typealias P = SIMD2<Double>

    /// Distiller's grid, in points and in millimetres on the paper.
    static let stepPoints = 0.06
    static let step = stepPoints * 25.4 / 72
    /// The noise of a coordinate on that grid, and the bound the test holds a point to.
    static let sigma = step / 12.0.squareRoot()

    /// A stroke as its operators after the `m`, each the points it names in grid steps from
    /// the start: three for a `c`, two for a `y`, one for an `l`.
    typealias Stroke = [[(Int, Int)]]

    /// The stroke of `es06.pdf` that starts `296.7 371.16 m`, one of 191: a circle of 7.5 in
    /// the drawing (0.094 mm on the paper, 4.4 steps) in six curves, from the corner by its
    /// right side round the top.
    static let fromCorner: Stroke = [
        [(1, 0), (1, 0), (1, 1)], [(1, 3), (-1, 5), (-3, 5)], [(-6, 5), (-7, 3), (-7, 1)],
        [(-7, 0), (-7, 0)], [(-7, -2), (-6, -3), (-3, -3)], [(-1, -3), (0, -2), (0, 0)],
    ]

    /// The stroke that starts `296.28 338.88 m`, one of 193: the same six curves from the
    /// left side round the bottom.
    static let fromLeft: Stroke = [
        [(0, -2), (1, -3), (4, -3)], [(6, -3), (7, -2), (7, 0)], [(8, 0), (8, 0), (8, 1)],
        [(8, 3), (6, 5), (4, 5)], [(1, 5), (0, 3), (0, 1)], [(0, 0), (0, 0)],
    ]

    /// The stroke that starts `296.46 168.66 m`, one of 225: the same symbol in four curves,
    /// with its top vertex written twice, which the tolerances take as a circle.
    static let fourCurves: Stroke = [
        [(-2, 0), (-3, -2), (-3, -4)], [(-3, -6), (-2, -7), (0, -7)], [(0, -7)],
        [(2, -7), (4, -6), (4, -4)], [(4, -2), (2, 0), (0, 0)],
    ]

    /// Two half circles of `radius` steps, `apart` steps apart, joined by two straight
    /// curves: an obround of twice the radius by twice the radius and `apart`.
    static func obround(radius r: Int, handle k: Int, apart s: Int) -> Stroke {
        [
            [(k, 0), (r, r - k), (r, r)], [(r, r + k), (k, 2 * r), (0, 2 * r)],
            [(-s, 2 * r), (-s, 2 * r)],
            [(-s - k, 2 * r), (-s - r, r + k), (-s - r, r)],
            [(-s - r, r - k), (-s - k, 0), (-s, 0)], [(0, 0), (0, 0)],
        ]
    }

    /// A circle of five steps in radius in four curves from its right side, with its top
    /// vertex two steps to the left and one up: 0.8 of a step from the best circle.
    static let dented: Stroke = [
        [(0, 3), (-4, 6), (-7, 6)], [(-10, 6), (-10, 3), (-10, 0)],
        [(-10, -3), (-8, -5), (-5, -5)], [(-2, -5), (0, -3), (0, 0)],
    ]

    /// A stroke of `ec11.pdf`, one of two that start so: a circle of 65 steps in radius as two
    /// halves with a curve of a step or two between them, from the first of those curves.
    static let fromHook: Stroke = [
        [(0, -1), (0, -1), (0, 1)], [(0, 36), (-30, 66), (-65, 66)],
        [(-101, 66), (-130, 36), (-130, 1)], [(-130, -1), (-130, -1), (-130, 0)],
        [(-130, -36), (-101, -64), (-65, -64)], [(-30, -64), (-1, -36), (0, 0)],
    ]

    /// A square of ten steps with corners of three, its sides curves that are straight: half
    /// a step from its best circle (the review of issue 98).
    static let roundedSquare: Stroke = [
        [(1, 0), (3, 0), (4, 0)], [(6, 0), (7, 1), (7, 3)], [(7, 4), (7, 6), (7, 7)],
        [(7, 9), (6, 10), (4, 10)], [(3, 10), (1, 10), (0, 10)], [(-2, 10), (-3, 9), (-3, 7)],
        [(-3, 6), (-3, 4), (-3, 3)], [(-3, 1), (-2, 0), (0, 0)],
    ]

    /// The operators of a stroke whose steps are `scale` of Distiller's, written to `digits`
    /// decimals: with three and a scale that is no whole number, the numbers of a file that
    /// keeps more than Distiller does.
    static func operators(
        _ stroke: Stroke, from start: (Double, Double) = (296.7, 371.16), scale: Double = 1,
        digits: Int = 2
    ) -> String {
        func place(_ point: (Int, Int)) -> String {
            String(
                format: "%.\(digits)f %.\(digits)f",
                start.0 + Double(point.0) * stepPoints * scale,
                start.1 + Double(point.1) * stepPoints * scale)
        }
        var out = String(format: "%.2f %.2f m", start.0, start.1)
        for points in stroke {
            let name = points.count == 3 ? "c" : points.count == 2 ? "y" : "l"
            out += " " + points.map(place).joined(separator: " ") + " " + name
        }
        return out
    }

    static func page(_ stroke: Stroke, scale: Double = 1, digits: Int = 2) throws -> PDF.Page {
        try FittedDrawingTests.page(
            "0.36 w " + operators(stroke, scale: scale, digits: digits) + " S")
    }

    /// One stroke as the read meets it: its elements in millimetres on the paper, the grid
    /// they show and the noise the page gives a coordinate of it.
    struct Read {
        var page: PDF.Page
        var elements: [ArcElement]
        var grid: Double
        var sigma: Double

        /// The stroke's points once round, as the whole is asked: without those that close it.
        var once: [SIMD2<Double>] {
            let points = CurveClassifier.samples(elements.filter { !$0.isPoint }).points
            var count = points.count
            while count > 1,
                ArcRecovery.distance(points[count - 1], points[0]) <= DistinctPoints.coincidence
            {
                count -= 1
            }
            return DistinctPoints.of(Array(points[..<count])).points
        }

        /// How far the stroke is from its best circle, and the chi square of the harmonics.
        func asked() throws -> (worst: Double, chiSquare: Double) {
            let points = once
            let circle = try #require(Circle.fitting(points))
            let chiSquare = try #require(
                TurnHarmonics.chiSquare(of: points, about: circle, sigma: sigma))
            return (ArcRecovery.residuals(of: points, about: circle).worst, chiSquare)
        }

        /// The circle the whole stroke is, by the rule.
        var whole: CurveCircle? {
            CurveClassifier.closedCurveCircle(
                elements, sigma: sigma, grid: grid, PDF.ArcFitting())
        }
    }

    static func read(_ stroke: Stroke, scale: Double = 1, digits: Int = 2) throws -> Read {
        let page = try page(stroke, scale: scale, digits: digits)
        let subpath = try #require(page.paths.first?.subpaths.first)
        let grids = page.subpathGrids()
        let noise = page.coordinateNoise(
            PDF.ArcFitting(), grids: grids, searched: page.searchedSubpaths())
        return Read(
            page: page, elements: page.elements(of: subpath), grid: grids[0][0],
            sigma: noise.sigma(grid: grids[0][0]).value)
    }

    /// The stroke's elements in millimetres on the paper and the grid they show.
    static func elements(_ stroke: Stroke) throws -> (elements: [ArcElement], grid: Double) {
        let read = try read(stroke)
        return (read.elements, read.grid)
    }

    /// The read with the calibrated test off, which is the read before the rule.
    static func pieces(_ stroke: Stroke, scale: Double = 1, digits: Int = 2) throws -> [PDF.ArcFit]
    {
        var options = PDF.ArcFitting()
        options.chainCircles = false
        return try page(stroke, scale: scale, digits: digits).fittedDrawing(options).fits
    }

    // MARK: The circle

    @Test("six curves four grid steps in radius are one circle, from either joint")
    func oneCircle() throws {
        var radii: [Double] = []
        for stroke in [Self.fromCorner, Self.fromLeft] {
            let page = try Self.page(stroke)
            let fitted = page.fittedDrawing()
            #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
            #expect(fitted.fits.count == 1 && fitted.curvesReplaced == 6)
            let fit = try #require(fitted.fits.first)
            #expect(fit.shape == .circle && fit.segments == 6 && fit.decidedBy == .test)
            #expect(abs(fit.gridStep - Self.step) < 1e-9)
            // Four steps, where the drawing has 4.4: the writer's rounding, not the fit's.
            #expect(abs(fit.radius - 0.0848) < 0.0002)
            // Further from the circle than the tolerance, which is what cut it, and within
            // the noise.
            #expect(fit.maxResidual > PDF.ArcFitting().tolerance)
            #expect(fit.maxResidual < 3.5 * Self.sigma)
            radii.append(fit.radius)
            // The unrecovered read is the six curves still.
            #expect(RepeatedPointTests.kinds(page.drawing()).count == 6)
        }
        // One shape, so one circle, wherever the writer started it.
        #expect(radii.count == 2)
        if radii.count == 2 { #expect(abs(radii[0] - radii[1]) < 1e-9) }
    }

    @Test("the pieces the search made of it are what the read was, and is with the test off")
    func piecesBefore() throws {
        // From the corner: four curves over 270 degrees and one over 106 of a smaller circle,
        // 376 degrees of a stroke that goes once round.
        let corner = try Self.pieces(Self.fromCorner)
        #expect(corner.map(\.segments) == [4, 1])
        #expect(corner.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
        if corner.count == 2 {
            #expect(abs(corner[0].sweepDeg - 269.6) < 0.1 && abs(corner[0].radius - 0.0864) < 1e-4)
            #expect(abs(corner[1].sweepDeg - 105.5) < 0.1 && abs(corner[1].radius - 0.0560) < 1e-4)
        }
        // From the left: two over 165 and three over 195.
        let left = try Self.pieces(Self.fromLeft)
        #expect(left.map(\.segments) == [2, 3])
        if left.count == 2 {
            #expect(abs(left[0].sweepDeg - 165.0) < 0.1 && abs(left[0].radius - 0.0778) < 1e-4)
            #expect(abs(left[1].sweepDeg - 194.6) < 0.1 && abs(left[1].radius - 0.0848) < 1e-4)
        }
    }

    @Test("the stroke goes once round and is further from its circle than the tolerance")
    func cause() throws {
        let (elements, grid) = try Self.elements(Self.fromCorner)
        #expect(elements.count == 6 && elements.allSatisfy(\.isCurve))
        #expect(elements[0].start == elements[5].end)
        let options = PDF.ArcFitting()
        let samples = elements.map(\.samples)
        // The whole is no run of the search: 0.0135 mm from the best circle, where 0.01 is
        // allowed.
        guard case .infeasible = ArcRecovery.evaluate(elements, samples, 0..<6, grid, options)
        else {
            Issue.record("the whole stroke fits within the tolerance")
            return
        }
        let points = [elements[0].start] + samples.flatMap { $0 }
        let circle = try #require(Circle.fitting(points))
        let worst = ArcRecovery.residuals(of: points, about: circle).worst
        #expect(worst > options.tolerance && abs(worst - 0.0135) < 0.0005)
        // It is not drawn past its start: one turn exactly.
        let turn = ArcRecovery.walk(points, about: circle).total
        #expect(abs(abs(turn) - 2 * .pi) < 1e-9)
        // Nor is any run from its first curve, a corner of one step: the search goes on from
        // the second.
        for end in 1...6 {
            guard case .infeasible = ArcRecovery.evaluate(elements, samples, 0..<end, grid, options)
            else {
                Issue.record("a run of \(end) from the first curve fits")
                continue
            }
        }
        guard
            case .feasible(let run) = ArcRecovery.evaluate(elements, samples, 1..<5, grid, options)
        else {
            Issue.record("the four curves from the second do not fit")
            return
        }
        #expect(!run.isCircle && abs(abs(run.sweep) * 180 / .pi - 269.6) < 0.1)
    }

    @Test("the stroke is asked one question, with one answer, wherever it starts")
    func whereverItStarts() throws {
        let corner = try Self.read(Self.fromCorner)
        #expect(abs(corner.sigma - Self.sigma) < 1e-12)
        var chiSquares: [Double] = []
        for start in corner.elements.indices {
            var turned = corner
            turned.elements = Array(corner.elements[start...] + corner.elements[..<start])
            chiSquares.append(try turned.asked().chiSquare)
            let found = try #require(turned.whole)
            #expect(found.arc.isCircle && found.arc.curves == 6 && found.arc.range == 0..<6)
        }
        chiSquares.append(try Self.read(Self.fromLeft).asked().chiSquare)
        // 14.8 where 23.21 is the limit. The test of chains, which reads the residual against
        // the length from the start, gives this stroke 8.7 from one joint and 0.4 from
        // another, where 9.21 is its limit.
        #expect(chiSquares.count == 7)
        #expect(chiSquares.allSatisfy { abs($0 - 14.77) < 0.01 })
        #expect(TurnHarmonics.chiSquareLimit == 23.21)
    }

    @Test(
        "the 384 strokes of the sheet are circles, each on a circle of its DXF",
        .enabled(if: CorpusTests.exists("tecs-pairs/es06.pdf")))
    func sheet() throws {
        let page = try #require(
            try PDF.read(contentsOf: CorpusTests.file("tecs-pairs/es06.pdf"), maximumPages: 1)
                .pages.first)
        let fitted = page.fittedDrawing()
        let whole = fitted.fits.indices.filter {
            let fit = fitted.fits[$0]
            return fit.shape == .circle && fit.segments == 6 && fit.decidedBy == .test
        }
        // 191 from the corner and 193 from the left.
        #expect(whole.count == 384)
        #expect(whole.allSatisfy { abs(fitted.fits[$0].radius - 0.0848) < 0.0002 })
        // None is left as the arc of one curve the search made of its last quarter.
        #expect(!fitted.fits.contains { $0.shape == .arc && abs($0.radius - 0.0560) < 0.0002 })
        // The DXF draws each as two halves, which is a circle for a circle to be paired with.
        let reference = try PDF.readReference(at: CorpusTests.file("tecs-pairs/es06_dxf.zip"))
        let placement = try #require(PDF.compare(page.drawing(), with: reference))
        let result = PDF.compareArcs(fitted, with: reference, placedBy: placement.placement)
        let paired = result.matches.filter { whole.contains($0.fit) }
        #expect(paired.count == 384 && paired.allSatisfy(\.referenceIsCircle))
    }

    @Test("a stroke that starts on the curve of a step between two halves is one circle")
    func fromTheHook() throws {
        // The search cannot start on a curve too small to be an arc, so the five curves from
        // the second were an arc a degree short of the turn and the first a spline.
        let pieces = try Self.pieces(Self.fromHook)
        #expect(pieces.map(\.segments) == [5])
        if let arc = pieces.first {
            #expect(arc.shape == .arc && abs(arc.sweepDeg - 359.1) < 0.1)
        }
        let fitted = try Self.page(Self.fromHook).fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle && fit.segments == 6 && fit.decidedBy == .test)
        #expect(abs(fit.radius - 1.3753) < 0.0002)
        // Within the tolerance, and the harmonics are asked all the same on this grid.
        let read = try Self.read(Self.fromHook)
        let asked = try read.asked()
        #expect(asked.worst < PDF.ArcFitting().tolerance)
        #expect(3.5 * read.sigma > PDF.ArcFitting().tolerance)
        #expect(asked.chiSquare < TurnHarmonics.chiSquareLimit)
    }

    @Test("in a file of finer numbers than the tolerance, the tolerance is what is asked")
    func finerNumbers() throws {
        // The same stroke a third of a per cent larger, written to three decimals: its
        // numbers are on no grid a writer rounds to, and the noise is the floor.
        let read = try Self.read(Self.fromHook, scale: 1.0031, digits: 3)
        #expect(read.grid < 0.001 && 3.5 * read.sigma < PDF.ArcFitting().tolerance)
        let asked = try read.asked()
        // 0.006 mm from its circle: every harmonic of points known that well is significant.
        #expect(asked.worst < PDF.ArcFitting().tolerance && asked.worst > 3.5 * read.sigma)
        #expect(asked.chiSquare > 10 * TurnHarmonics.chiSquareLimit)
        #expect(read.whole != nil)
        let fitted = read.page.fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        #expect(fitted.fits.first?.segments == 6)
        #expect(try Self.pieces(Self.fromHook, scale: 1.0031, digits: 3).map(\.segments) == [5])
    }

    @Test("with the rule's own option off the read is what 0.16.0 gave, and the rest is as it was")
    func optionOff() throws {
        #expect(PDF.ArcFitting().closedCurveCircles)
        let off = PDF.ArcFitting(closedCurveCircles: false)
        #expect(off.chainCircles && off.splineChains && off.ellipses)
        for (stroke, segments) in [(Self.fromCorner, [4, 1]), (Self.fromLeft, [2, 3])] {
            let page = try Self.page(stroke)
            let fits = page.fittedDrawing(off).fits
            #expect(fits.map(\.segments) == segments)
            #expect(fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
            // The arcs of 0.16.0, which are those of the read with the whole test off.
            let before = try Self.pieces(stroke)
            #expect(fits.map(\.sweepDeg) == before.map(\.sweepDeg))
            #expect(fits.map(\.radius) == before.map(\.radius))
            #expect(page.fittedDrawing().fits.map(\.shape) == [.circle])
        }
        // The option turns off this rule alone: a circle the tolerances take is one still.
        let chain = try Self.page(Self.fourCurves).fittedDrawing(off)
        #expect(chain.fits.map(\.shape) == [.circle])
        // And the whole test off turns the rule off too, whatever the option says.
        let neither = PDF.ArcFitting(chainCircles: false, closedCurveCircles: true)
        #expect(
            try Self.page(Self.fromCorner).fittedDrawing(neither).fits.map(\.segments) == [4, 1])
    }

    // MARK: Circles rounded to a grid

    /// Circles of `radius` grid steps, each in `count` curves of equal sweep, their stored
    /// points rounded to a grid of `gridPoints`: `placements` of them, each at its own place
    /// between the grid's lines, from its own angle and up to three tenths larger.
    static func rounded(
        curves count: Int, radius: Double, gridPoints: Double, placements: Int
    ) throws -> (page: PDF.Page, circles: [Circle]) {
        func part(_ value: Double) -> Double { value - value.rounded(.down) }
        var content = "0.36 w"
        var circles: [Circle] = []
        let millimetres = gridPoints * 25.4 / 72
        for placement in 1...placements {
            let size = radius * (1 + 0.3 * part(Double(placement) * 0.3247179572))
            let turn = 2 * Double.pi * part(Double(placement) * 0.5698402910)
            let centre = P(
                Double(placement % 8 + 1) * 6 * radius + part(Double(placement) * 0.6180339887),
                Double(placement / 8 + 1) * 6 * radius + part(Double(placement) * 0.7548776662))
            circles.append(Circle(centre: centre * millimetres, radius: size * millimetres))
            func text(_ point: P) -> String {
                String(
                    format: "%.2f %.2f", (centre.x + point.x).rounded() * gridPoints,
                    (centre.y + point.y).rounded() * gridPoints)
            }
            let step = 2 * Double.pi / Double(count)
            let handle = 4.0 / 3.0 * tan(step / 4) * size
            func on(_ angle: Double) -> P { size * P(cos(angle), sin(angle)) }
            func along(_ angle: Double) -> P { handle * P(-sin(angle), cos(angle)) }
            content += " " + text(on(turn)) + " m"
            for index in 0..<count {
                let from = turn + Double(index) * step
                let to = index == count - 1 ? turn : from + step
                content +=
                    " " + text(on(from) + along(from)) + " " + text(on(to) - along(to)) + " "
                    + text(on(to)) + " c"
            }
            content += " S"
        }
        return (try FittedDrawingTests.page(content), circles)
    }

    /// The circle among `fits` that is `circle`, to within `steps` of `grid` in its centre and
    /// its radius.
    static func found(_ circle: Circle, in fits: [PDF.ArcFit], grid: Double, steps: Double = 1)
        -> PDF.ArcFit?
    {
        fits.first {
            $0.shape == .circle
                && hypot($0.center.x - circle.centre.x, $0.center.y - circle.centre.y)
                    < steps * grid
                && abs($0.radius - circle.radius) < steps * grid
        }
    }

    @Test("on a grid of 0.085 mm a circle in four curves is one circle, where it was arcs")
    func coarseGrid() throws {
        let coarse = 0.24 * 25.4 / 72
        let (page, circles) = try Self.rounded(
            curves: 4, radius: 5, gridPoints: 0.24, placements: 40)
        let fitted = page.fittedDrawing()
        let before = page.fittedDrawing(PDF.ArcFitting(closedCurveCircles: false))
        #expect(circles.count == 40)
        var gained = 0
        for circle in circles {
            let fit = try #require(Self.found(circle, in: fitted.fits, grid: coarse))
            #expect(abs(fit.gridStep - coarse) < 1e-9 && fit.segments == 4)
            if Self.found(circle, in: before.fits, grid: coarse) == nil {
                gained += 1
                #expect(fit.decidedBy == .test)
            }
        }
        // Without the rule most are arcs of two circles: the tolerance is an eighth of a step
        // of this grid.
        #expect(gained > 20)
        #expect(fitted.fits.count == 40)
        // The symbol of the sheet at four times its size is on this grid too.
        let symbol = try Self.page(Self.fromCorner, scale: 4).fittedDrawing()
        #expect(symbol.fits.map(\.shape) == [.circle])
        if let fit = symbol.fits.first {
            #expect(abs(fit.gridStep - coarse) < 1e-9 && abs(fit.radius - 4 * 0.0848) < 0.0008)
            #expect(fit.decidedBy == .test)
        }
    }

    @Test("a circle in many curves is the true circle where the rule takes it, and no fewer are")
    func manyCurves() throws {
        // The harmonics are asked at a level that is nominal: the points sampled along a
        // curve share its few stored points, and the more curves the more often a true
        // circle is refused and stays the arcs it was. What must hold is that the rule
        // takes nothing from the read and that what it gives is the circle.
        for (count, gridPoints) in [(12, 0.06), (16, 0.06), (12, 0.24), (32, 0.24)] {
            let grid = gridPoints * 25.4 / 72
            let (page, circles) = try Self.rounded(
                curves: count, radius: 12, gridPoints: gridPoints, placements: 40)
            let fitted = page.fittedDrawing()
            let before = page.fittedDrawing(PDF.ArcFitting(closedCurveCircles: false))
            var was = 0
            var now = 0
            for circle in circles {
                let old = Self.found(circle, in: before.fits, grid: grid)
                let new = Self.found(circle, in: fitted.fits, grid: grid)
                was += old == nil ? 0 : 1
                now += new == nil ? 0 : 1
                // A circle the read had is a circle still.
                if old != nil { #expect(new != nil) }
                if let new, old == nil {
                    #expect(new.decidedBy == .test && new.segments == count)
                    #expect(new.maxResidual <= 3.5 * grid / 12.0.squareRoot())
                }
            }
            // No circle of the read is anything but one of the forty, within a step.
            #expect(fitted.fits.filter { $0.shape == .circle }.count == now)
            #expect(now > was, "\(count) curves on \(gridPoints): \(was) before, \(now) now")
        }
    }

    // MARK: What is no circle

    @Test("in a file of finer numbers, a stroke further from its circle than the tolerance is not")
    func finerNumbersTooFar() throws {
        // The sheet's stroke with numbers of three decimals: 0.014 mm from its circle is no
        // rounding of such a file's.
        let read = try Self.read(Self.fromCorner, scale: 1.0031, digits: 3)
        #expect(read.grid < 0.001 && 3.5 * read.sigma < PDF.ArcFitting().tolerance)
        #expect(try read.asked().worst > PDF.ArcFitting().tolerance)
        #expect(read.whole == nil)
        let fitted = read.page.fittedDrawing()
        #expect(fitted.fits.map(\.segments) == [4, 1])
        #expect(fitted.fits.allSatisfy { $0.shape == .arc })
    }

    @Test("a square of ten steps with rounded corners is the arcs it was, on either grid")
    func roundedSquare() throws {
        for scale in [1.0, 4.0] {
            let read = try Self.read(Self.roundedSquare, scale: scale)
            #expect(abs(read.grid - scale * Self.step) < 1e-9)
            // Half a step from its best circle, where the noise allows one: nearer than the
            // sheet's circle is to its own. It is the fourth harmonic that says what it is.
            let asked = try read.asked()
            #expect(abs(asked.worst / read.grid - 0.543) < 0.001)
            #expect(asked.worst < 3.5 * read.sigma)
            #expect(abs(asked.chiSquare - 99.6) < 0.1)
            #expect(read.whole == nil)
            let fitted = read.page.fittedDrawing()
            // The tolerances take its corners, so the whole is asked.
            #expect(fitted.fits.count >= 4)
            #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
            #expect(!RepeatedPointTests.kinds(fitted.drawing).contains("CIRCLE"))
        }
        // With its sides written as lines it has chords, and is not asked.
        var lined = Self.roundedSquare
        for side in [0, 2, 4, 6] { lined[side] = [lined[side][2]] }
        let fitted = try Self.page(lined).fittedDrawing()
        #expect(
            RepeatedPointTests.kinds(fitted.drawing)
                == ["LINE", "ARC", "LINE", "ARC", "LINE", "ARC", "LINE", "ARC"])
    }

    @Test("a stroke that backs up and draws a quarter again is the arcs it was")
    func backsUp() throws {
        // The sheet's stroke with its second curve drawn forwards, backwards and forwards.
        var stroke = Self.fromCorner
        stroke.insert(contentsOf: [[(-1, 5), (1, 3), (1, 1)], Self.fromCorner[1]], at: 2)
        let read = try Self.read(stroke)
        // It is as near its circle as the stroke that does not back up, and each step back
        // along a curve of 90 degrees is smaller than the noise of two points.
        let asked = try read.asked()
        #expect(asked.worst < 3.5 * read.sigma)
        #expect(asked.chiSquare < TurnHarmonics.chiSquareLimit)
        #expect(read.whole == nil)
        let fitted = read.page.fittedDrawing()
        #expect(fitted.fits.map(\.segments) == [6, 1])
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
    }

    @Test("a stroke that stops a curve short of its start is the arcs it was")
    func stopsShort() throws {
        // Five of the six curves, 289 degrees: within the noise of a circle and not closed.
        let open = Array(Self.fromCorner.dropLast())
        let fitted = try Self.page(open).fittedDrawing()
        #expect(fitted.fits.map(\.segments) == [4])
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
        #expect(!RepeatedPointTests.kinds(fitted.drawing).contains("CIRCLE"))
        let (elements, grid) = try Self.elements(open)
        #expect(elements.count == 5)
        #expect(
            CurveClassifier.closedCurveCircle(
                elements, sigma: Self.sigma, grid: grid, PDF.ArcFitting()) == nil)
    }

    @Test("a stroke that goes twice round is not asked for one turn")
    func twiceRound() throws {
        // The stroke of 65 steps twice over: it is as near its circle as once, and its
        // harmonics are not significant, so it is the turn that refuses it.
        let twice = Self.fromHook + Self.fromHook
        let read = try Self.read(twice)
        #expect(read.elements.count == 12 && read.elements[0].start == read.elements[11].end)
        let asked = try read.asked()
        #expect(asked.worst < PDF.ArcFitting().tolerance)
        #expect(asked.chiSquare < TurnHarmonics.chiSquareLimit)
        let points = [read.elements[0].start] + read.elements.flatMap(\.samples)
        let circle = try #require(Circle.fitting(points))
        #expect(abs(abs(ArcRecovery.walk(points, about: circle).total) - 4 * .pi) < 1e-9)
        #expect(read.whole == nil)
        let fitted = read.page.fittedDrawing()
        // The read is the tolerances' own, as it was: a circle of the six curves from the
        // second, and an arc of the last five.
        #expect(fitted.fits.map(\.segments) == [6, 5])
        #expect(fitted.fits.allSatisfy { $0.decidedBy == .gates })
    }

    @Test("an obround of eight steps by thirteen is further from a circle than the noise")
    func obroundTooFar() throws {
        let stroke = Self.obround(radius: 4, handle: 2, apart: 5)
        let read = try Self.read(stroke)
        #expect(abs(read.grid - Self.step) < 1e-9)
        #expect(try read.asked().worst > 3.5 * read.sigma)
        #expect(read.whole == nil)
        // Its two half circles are arcs by the tolerances, so the whole is asked.
        let fitted = read.page.fittedDrawing()
        #expect(fitted.fits.count == 2)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.segments == 2 })
    }

    @Test("an obround of ten steps by thirteen is within the noise, and its harmonics refuse it")
    func obroundRefused() throws {
        let stroke = Self.obround(radius: 5, handle: 3, apart: 3)
        let read = try Self.read(stroke)
        #expect(abs(read.grid - Self.step) < 1e-9)
        // 0.79 of a step from the best circle, where 1.01 is allowed.
        let asked = try read.asked()
        #expect(asked.worst < 3.5 * read.sigma && asked.worst > 0.75 * read.grid)
        #expect(asked.chiSquare > 5 * TurnHarmonics.chiSquareLimit)
        #expect(read.whole == nil)
        // The tolerances take arcs of it, so the whole is asked.
        let fitted = read.page.fittedDrawing()
        #expect(!fitted.fits.isEmpty)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
    }

    @Test("a stroke the tolerances took no arc of is left to the search of chains")
    func noArcOfIt() throws {
        // With no tolerance to pass, nothing is an arc by the tolerances: the stroke is the
        // one stretch of curves it was, which the test of chains refuses from its start.
        var options = PDF.ArcFitting()
        options.tolerance = 0
        options.relativeTolerance = 0
        let fitted = try Self.page(Self.fromCorner).fittedDrawing(options)
        #expect(fitted.fits.isEmpty)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["SPLINE"])
        // The whole would be taken: it is the arcs that are missing.
        let (elements, grid) = try Self.elements(Self.fromCorner)
        #expect(
            CurveClassifier.closedCurveCircle(
                elements, sigma: grid / 12.0.squareRoot(), grid: grid, options) != nil)
    }

    @Test("a circle of five steps with one vertex moved two steps is refused")
    func dentedCircle() throws {
        let read = try Self.read(Self.dented)
        // 0.80 of a step from its best circle, within the noise.
        let asked = try read.asked()
        #expect(asked.worst < 3.5 * read.sigma && asked.worst > 0.75 * read.grid)
        #expect(asked.chiSquare > 2 * TurnHarmonics.chiSquareLimit)
        #expect(read.whole == nil)
        // The tolerances take its lower half, so the whole is asked.
        let fitted = read.page.fittedDrawing()
        #expect(!fitted.fits.isEmpty && fitted.fits.allSatisfy { $0.shape == .arc })
    }

    @Test("a stroke with a chord in it is not asked")
    func withAChord() throws {
        // The straight curve of one step written as a line.
        var stroke = Self.fromCorner
        stroke[3] = [(-7, 0)]
        let fitted = try Self.page(stroke).fittedDrawing()
        #expect(!fitted.fits.isEmpty && fitted.fits.allSatisfy { $0.shape == .arc })
        let (elements, grid) = try Self.elements(stroke)
        #expect(elements.count == 6 && elements.filter(\.isCurve).count == 5)
        #expect(
            CurveClassifier.closedCurveCircle(
                elements, sigma: Self.sigma, grid: grid, PDF.ArcFitting()) == nil)
    }

    @Test("a circle the tolerances took is left as they read it")
    func circleAlready() throws {
        let fitted = try Self.page(Self.fourCurves).fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle && fit.segments == 4 && fit.decidedBy == .gates)
        #expect(abs(fit.radius - 0.0748) < 0.0002)
    }

    // MARK: The stroke as it is written

    @Test("a curve of no length at the end of the stroke changes nothing of the circle")
    func curveOfNoLength() throws {
        let plain = try #require(try Self.page(Self.fromCorner).fittedDrawing().fits.first)
        // Four equal points: a curve, and no point the subpath repeats.
        let stroke = Self.fromCorner + [[(0, 0), (0, 0), (0, 0)]]
        let read = try Self.read(stroke)
        #expect(read.elements.count == 7 && read.elements.allSatisfy(\.isCurve))
        let fitted = read.page.fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle && fit.segments == 7)
        // The points that close the stroke are its first again, however many: counted, they
        // would pull the circle to that vertex (0.0845 mm).
        #expect(abs(fit.radius - plain.radius) < 1e-9)
        #expect(abs(fit.maxResidual - plain.maxResidual) < 1e-9)
    }

    // MARK: What the stroke's pieces are

    /// The plan of a page of one stroke as the rule meets it: the arcs the tolerances took
    /// and nothing else planned.
    static func planned(_ stroke: Stroke) throws -> (
        page: PDF.Page, work: PDF.Page.SubpathWork, arcs: PDF.Page.ArcPlan, plan: PDF.Page.CurvePlan
    ) {
        let read = try read(stroke)
        let page = read.page
        let options = PDF.ArcFitting()
        let grids = page.subpathGrids()
        let searched = page.searchedSubpaths()
        let noise = page.coordinateNoise(options, grids: grids, searched: searched)
        let arcs = page.arcPlan(options, grids: grids, searched: searched, noise: noise)
        var plan = PDF.Page.CurvePlan()
        plan.items = [[[:]]]
        let work = PDF.Page.SubpathWork(
            path: page.paths[0], pathIndex: 0, subpathIndex: 0, elements: read.elements,
            grid: read.grid, sigma: read.sigma, jointGrid: noise.jointGrid(grid: read.grid))
        return (page, work, arcs, plan)
    }

    @Test("the arcs of the stroke give way to the circle")
    func arcsGiveWay() throws {
        let planned = try Self.planned(Self.fromLeft)
        var arcs = planned.arcs
        #expect(arcs.arcs.map(\.segments) == [2, 3])
        #expect(arcs.owner[0][0] == [0, 0, -1, 1, 1, 1])
        planned.page.planClosedCurveCircle(planned.work, PDF.ArcFitting(), &arcs, planned.plan)
        #expect(arcs.arcs.count == 3 && arcs.owner[0][0] == [2, 2, 2, 2, 2, 2])
        if let circle = arcs.arcs.last { #expect(circle.arc.isCircle && circle.segments == 6) }
    }

    @Test("a stroke of which an ellipse or a spline took a part is left as it is")
    func partTaken() throws {
        let planned = try Self.planned(Self.fromLeft)
        let work = planned.work
        var arcs = planned.arcs
        var plan = planned.plan
        // The curve the arcs left, planned as something else.
        let spline = try #require(
            CurveClassifier.spline(
                work.elements, range: 1..<3, sigma: work.sigma, grid: work.grid, PDF.ArcFitting()))
        plan.items[0][0][2] = .spline(
            PDF.Page.SplinePlaced(
                range: 2..<3, spline: spline.spline,
                report: PDF.CurveChain(
                    entityIndex: 0, curves: 1, controlPoints: spline.spline.control.count,
                    sources: [work.path.source])))
        planned.page.planClosedCurveCircle(work, PDF.ArcFitting(), &arcs, plan)
        #expect(arcs.arcs.count == 2 && arcs.owner[0][0] == [0, 0, -1, 1, 1, 1])
    }

    @Test("a stroke with an arc that goes on in another subpath is left as it is")
    func arcGoesOn() throws {
        let planned = try Self.planned(Self.fromLeft)
        var arcs = planned.arcs
        // As joining leaves an arc that takes a segment of another stroke as well: it
        // replaces more segments than it has here.
        arcs.arcs[1].segments += 1
        planned.page.planClosedCurveCircle(planned.work, PDF.ArcFitting(), &arcs, planned.plan)
        #expect(arcs.arcs.count == 2 && arcs.owner[0][0] == [0, 0, -1, 1, 1, 1])
    }

    // MARK: Cost

    /// A circle of 50 mm in `count` equal curves, as elements.
    static func circle(curves count: Int) -> [ArcElement] {
        let radius = 50.0
        let step = 2 * Double.pi / Double(count)
        let handle = 4.0 / 3.0 * tan(step / 4) * radius
        func point(_ index: Int) -> P {
            index % count == 0
                ? P(radius, 0) : radius * P(cos(Double(index) * step), sin(Double(index) * step))
        }
        func along(_ index: Int) -> P {
            P(-sin(Double(index) * step), cos(Double(index) * step))
        }
        return (0..<count).map {
            .curve(
                point($0), point($0) + handle * along($0), point($0 + 1) - handle * along($0 + 1),
                point($0 + 1))
        }
    }

    @Test(
        "asking a stroke whole costs as its curves, not as their square",
        .timeLimit(CostGrowth.backstop))
    func linear() {
        // Asking the stroke again from each of its joints, as the rule first did, is the
        // square: with that put back 1,000 curves take 39 s (the cost from 62 grows as the
        // size to the 1.98) and the 16,000 are not run.
        let (growth, results) = CostGrowth.measure(
            small: 1_000, large: 16_000, input: { Self.circle(curves: $0) },
            work: {
                CurveClassifier.closedCurveCircle(
                    $0, sigma: Self.sigma, grid: Self.step, PDF.ArcFitting())
            })
        #expect(growth.isLinear, "\(growth)")
        for (result, count) in [(results.small, 1_000), (results.large, 16_000)] {
            if let found = result ?? nil {
                #expect(found.arc.isCircle && found.arc.curves == count)
            } else {
                Issue.record("no circle of \(count) curves")
            }
        }
    }
}
