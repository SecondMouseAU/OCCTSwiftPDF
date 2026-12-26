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

    static func operators(_ stroke: Stroke, from start: (Double, Double) = (296.7, 371.16))
        -> String
    {
        func place(_ point: (Int, Int)) -> String {
            String(
                format: "%.2f %.2f", start.0 + Double(point.0) * stepPoints,
                start.1 + Double(point.1) * stepPoints)
        }
        var out = String(format: "%.2f %.2f m", start.0, start.1)
        for points in stroke {
            let name = points.count == 3 ? "c" : points.count == 2 ? "y" : "l"
            out += " " + points.map(place).joined(separator: " ") + " " + name
        }
        return out
    }

    static func page(_ stroke: Stroke) throws -> PDF.Page {
        try FittedDrawingTests.page("0.36 w " + operators(stroke) + " S")
    }

    /// The stroke's elements in millimetres on the paper and the grid they show.
    static func elements(_ stroke: Stroke) throws -> (elements: [ArcElement], grid: Double) {
        let page = try page(stroke)
        let subpath = try #require(page.paths.first?.subpaths.first)
        return (page.elements(of: subpath), page.subpathGrids()[0][0])
    }

    /// The read with the calibrated test off, which is the read before the rule.
    static func pieces(_ stroke: Stroke) throws -> [PDF.ArcFit] {
        var options = PDF.ArcFitting()
        options.chainCircles = false
        return try page(stroke).fittedDrawing(options).fits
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

    @Test("the test takes the stroke from every joint")
    func everyJoint() throws {
        let (elements, grid) = try Self.elements(Self.fromCorner)
        let sigma = grid / 12.0.squareRoot()
        var chiSquares: [Double] = []
        for start in elements.indices {
            let turned = Array(elements[start...] + elements[..<start])
            let (points, positions) = CurveClassifier.samples(turned)
            let test = try #require(
                CircleTest.run(
                    points: Array(points.dropLast()), positions: Array(positions.dropLast()),
                    length: positions[positions.count - 1], sigma: sigma))
            #expect(test.isCircular && test.chiSquare < CircleTest.chiSquareLimit)
            chiSquares.append(test.chiSquare)
        }
        // From its own start, with the vertex furthest from the circle at both ends of the
        // stretch, it is nearest the limit of 9.21; from the others 0.4 to 4.6.
        #expect(chiSquares.count == 6)
        if chiSquares.count == 6 {
            #expect(abs(chiSquares[0] - 8.7) < 0.1)
            #expect(chiSquares.dropFirst().allSatisfy { $0 < 5 })
        }
        let found = try #require(
            CurveClassifier.closedCurveCircle(
                elements, sigma: sigma, grid: grid, PDF.ArcFitting()))
        #expect(found.arc.isCircle && found.arc.curves == 6 && found.arc.range == 0..<6)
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

    // MARK: What is no circle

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

    @Test("a stroke that goes twice round is the arcs it was")
    func twiceRound() throws {
        let twice = Self.fromCorner + Self.fromCorner
        let fitted = try Self.page(twice).fittedDrawing()
        #expect(fitted.fits.map(\.segments) == [4, 1, 4, 1])
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
        let (elements, grid) = try Self.elements(twice)
        #expect(elements.count == 12 && elements[0].start == elements[11].end)
        let points = [elements[0].start] + elements.flatMap(\.samples)
        let circle = try #require(Circle.fitting(points))
        #expect(abs(abs(ArcRecovery.walk(points, about: circle).total) - 4 * .pi) < 1e-9)
        #expect(
            CurveClassifier.closedCurveCircle(
                elements, sigma: Self.sigma, grid: grid, PDF.ArcFitting()) == nil)
    }

    @Test("an obround of eight steps by thirteen is further from a circle than the noise")
    func obroundTooFar() throws {
        let stroke = Self.obround(radius: 4, handle: 2, apart: 5)
        let fitted = try Self.page(stroke).fittedDrawing()
        // Its two half circles are arcs by the tolerances, so the whole is asked.
        #expect(fitted.fits.count == 2)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.segments == 2 })
        #expect(fitted.fits.allSatisfy { abs($0.gridStep - Self.step) < 1e-9 })
        let (elements, _) = try Self.elements(stroke)
        let points = [elements[0].start] + elements.flatMap(\.samples)
        let circle = try #require(Circle.fitting(points))
        #expect(ArcRecovery.residuals(of: points, about: circle).worst > 3.5 * Self.sigma)
    }

    @Test("an obround of ten steps by thirteen is within the noise, and the test refuses it")
    func obroundRefused() throws {
        let stroke = Self.obround(radius: 5, handle: 3, apart: 3)
        let fitted = try Self.page(stroke).fittedDrawing()
        // The tolerances take arcs of it, so the whole is asked.
        #expect(!fitted.fits.isEmpty)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
        #expect(fitted.fits.allSatisfy { abs($0.gridStep - Self.step) < 1e-9 })
        let (elements, grid) = try Self.elements(stroke)
        let (points, positions) = CurveClassifier.samples(elements)
        let circle = try #require(Circle.fitting(points))
        // 0.79 of a step from the best circle, where 1.01 is allowed.
        #expect(ArcRecovery.residuals(of: points, about: circle).worst < 3.5 * Self.sigma)
        let test = try #require(
            CircleTest.run(
                points: Array(points.dropLast()), positions: Array(positions.dropLast()),
                length: positions[positions.count - 1], sigma: grid / 12.0.squareRoot()))
        #expect(!test.isCircular && test.chiSquare > 3 * CircleTest.chiSquareLimit)
    }

    @Test("an obround of four steps by five of a coarser grid is refused from its second joint")
    func coarserGrid() throws {
        // Every coordinate of this stroke is even, so its grid is 0.042 mm and its noise twice
        // Distiller's: the test takes it from its own start and not from the next joint.
        let stroke = Self.obround(radius: 4, handle: 2, apart: 2)
        let fitted = try Self.page(stroke).fittedDrawing()
        #expect(!fitted.fits.isEmpty)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
        #expect(fitted.fits.allSatisfy { abs($0.gridStep - 2 * Self.step) < 1e-9 })
        let (elements, grid) = try Self.elements(stroke)
        let sigma = grid / 12.0.squareRoot()
        var verdicts: [Bool] = []
        for start in elements.indices {
            let turned = Array(elements[start...] + elements[..<start])
            let (points, positions) = CurveClassifier.samples(turned)
            let test = try #require(
                CircleTest.run(
                    points: Array(points.dropLast()), positions: Array(positions.dropLast()),
                    length: positions[positions.count - 1], sigma: sigma))
            #expect(test.maxResidual < 3.5 * sigma)
            verdicts.append(test.isCircular)
        }
        #expect(verdicts.first == true && verdicts.dropFirst().first == false)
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

    @Test("a stroke the test takes from its start and not from another joint is no circle")
    func anotherJoint() throws {
        let (elements, grid) = try Self.elements(Self.dented)
        let sigma = grid / 12.0.squareRoot()
        var verdicts: [Bool] = []
        for start in elements.indices {
            let turned = Array(elements[start...] + elements[..<start])
            let (points, positions) = CurveClassifier.samples(turned)
            let test = try #require(
                CircleTest.run(
                    points: Array(points.dropLast()), positions: Array(positions.dropLast()),
                    length: positions[positions.count - 1], sigma: sigma))
            #expect(test.maxResidual < 3.5 * sigma)
            verdicts.append(test.isCircular)
        }
        // From the start, with the dent a quarter of the way along, the chi square is 3.9;
        // from the next joint, with the dent at the end, 28.7.
        #expect(verdicts == [true, false, false, true])
        #expect(
            CurveClassifier.closedCurveCircle(elements, sigma: sigma, grid: grid, PDF.ArcFitting())
                == nil)
        // The tolerances take its lower half, so the whole is asked.
        let fitted = try Self.page(Self.dented).fittedDrawing()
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
}
