import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A closed stroke of curves that is asked whole is a circle only where it is cut as a circle
/// is cut (issue 125): curves of one sweep, and no more than the two hooks of a step that a
/// driver puts between two halves.
@Suite("Closed curve pieces")
struct ClosedCurvePiecesTests {
    typealias P = SIMD2<Double>
    typealias Shapes = ClosedCurveCircleTests

    /// A square of seven steps with corners of three: its four sides are one step each.
    static let squareOfSeven: Shapes.Stroke = [
        [(0, 0), (1, 0), (1, 0)], [(3, 0), (4, 1), (4, 3)], [(4, 3), (4, 4), (4, 4)],
        [(4, 6), (3, 7), (1, 7)], [(1, 7), (0, 7), (0, 7)], [(-2, 7), (-3, 6), (-3, 4)],
        [(-3, 4), (-3, 3), (-3, 3)], [(-3, 1), (-2, 0), (0, 0)],
    ]

    /// A hexagon of 24 steps across with corners of 0.8 of its inradius, as the rounding of
    /// one placement left it: its six sides are about three steps each.
    static let hexagon: Shapes.Stroke = [
        [(0, 3), (-2, 7), (-5, 8)], [(-6, 9), (-6, 9), (-7, 10)],
        [(-10, 11), (-14, 11), (-17, 10)], [(-18, 9), (-18, 9), (-19, 8)],
        [(-22, 7), (-24, 3), (-24, 0)], [(-24, -1), (-24, -2), (-24, -3)],
        [(-24, -6), (-22, -9), (-19, -11)], [(-18, -12), (-18, -12), (-17, -13)],
        [(-14, -14), (-10, -14), (-7, -13)], [(-6, -12), (-6, -12), (-5, -11)],
        [(-2, -9), (0, -6), (0, -3)], [(0, -2), (0, -1), (0, 0)],
    ]

    /// The pieces of a stroke as the rule reads them, and the bound it holds a point to.
    static func pieces(_ read: Shapes.Read) throws -> (pieces: ClosedCurvePieces, bound: Double) {
        let options = PDF.ArcFitting()
        let circle = try #require(Circle.fitting(read.once))
        let bound = max(
            options.tolerance, options.relativeTolerance * circle.radius, 3.5 * read.sigma)
        let pieces = ClosedCurvePieces(
            read.elements.filter { !$0.isPoint }, about: circle,
            step: read.sigma * 12.0.squareRoot(), tolerance: options.tolerance)
        return (pieces, bound)
    }

    // MARK: The circles of the sheets

    @Test("a driver's circle is four curves of one sweep and two hooks of a step")
    func driversCircle() throws {
        for stroke in [Shapes.fromCorner, Shapes.fromLeft, Shapes.fromHook] {
            let read = try Shapes.read(stroke)
            let (pieces, bound) = try Self.pieces(read)
            #expect(pieces.hooks.count == 2 && pieces.sweeps.count == 4)
            #expect(pieces.longestHook <= 1.5 * read.grid)
            #expect(pieces.sweeps.allSatisfy { $0 > 0 })
            let radius = try #require(Circle.fitting(read.once)).radius
            #expect(pieces.isCut(bound: bound, radius: radius))
            #expect(read.whole != nil)
        }
        // In numbers of three decimals the hooks are a step of the device still, and half
        // of one is what the stroke may be off its circle beyond a fifth of a per cent.
        let finer = try Shapes.read(Shapes.fromHook, scale: 1.0031, digits: 3)
        let (pieces, _) = try Self.pieces(finer)
        #expect(pieces.hooks.count == 2)
        let asked = try finer.asked()
        let radius = try #require(Circle.fitting(finer.once)).radius
        #expect(asked.worst > ClosedCurvePieces.roundness * radius + 3.5 * finer.sigma)
        #expect(
            asked.worst
                < ClosedCurvePieces.roundness * radius + 3.5 * finer.sigma
                + pieces.longestHook / 2)
        #expect(finer.whole != nil)
    }

    @Test("one curve of no length is no hook, wherever it is in the stroke")
    func curveOfNoLength() throws {
        for index in [0, 2, 6] {
            var stroke = Shapes.fromCorner
            let at = index == 0 ? (0, 0) : stroke[index - 1][stroke[index - 1].count - 1]
            stroke.insert([at, at, at], at: index)
            let read = try Shapes.read(stroke)
            #expect(read.elements.count == 7)
            #expect(try Self.pieces(read).pieces.hooks.count == 2)
            #expect(RepeatedPointTests.kinds(read.page.fittedDrawing().drawing) == ["CIRCLE"])
        }
    }

    // MARK: What is no circle

    @Test("a square of seven steps with sides of one step has four hooks, and is its pieces")
    func fourHooks() throws {
        for scale in [1.0, 4.0] {
            let read = try Shapes.read(Self.squareOfSeven, scale: scale)
            #expect(abs(read.grid - scale * Shapes.step) < 1e-9)
            // Within the noise of its best circle, with harmonics no larger than a rounded
            // circle's: it is the cut that says what it is.
            let asked = try read.asked()
            #expect(asked.worst < 3.5 * read.sigma)
            #expect(asked.chiSquare < TurnHarmonics.chiSquareLimit)
            let (pieces, _) = try Self.pieces(read)
            #expect(pieces.hooks.count == 4 && pieces.sweeps.count == 4)
            #expect(read.whole == nil)
            let fitted = read.page.fittedDrawing()
            let kinds = RepeatedPointTests.kinds(fitted.drawing)
            #expect(!kinds.contains("CIRCLE") && kinds.contains("ARC"))
            #expect(kinds.allSatisfy { $0 == "ARC" || $0 == "SPLINE" })
            #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.decidedBy == .gates })
        }
    }

    @Test("a hexagon of 24 steps with sides of three has curves of two sweeps, and is its pieces")
    func twoSweeps() throws {
        let read = try Shapes.read(Self.hexagon, scale: 4)
        // 0.41 of a step from its best circle and harmonics of 14.1, where 23.21 is the limit.
        let asked = try read.asked()
        #expect(asked.worst < 0.5 * read.grid)
        #expect(asked.chiSquare < TurnHarmonics.chiSquareLimit)
        let (pieces, bound) = try Self.pieces(read)
        // Sides of three steps are no hooks: they are curves of the cut, of 13 degrees where
        // the corners have 47, and two ends moved by the noise add 9.5 to a sweep.
        #expect(pieces.hooks.isEmpty && pieces.sweeps.count == 12)
        let radius = try #require(Circle.fitting(read.once)).radius
        let mean = pieces.sweeps.reduce(0, +) / 12
        #expect(abs(mean - .pi / 6) < 1e-9)
        #expect(pieces.sweeps.allSatisfy { abs($0 - mean) > 2 * bound / radius })
        #expect(!pieces.isCut(bound: bound, radius: radius))
        #expect(read.whole == nil)
        let fitted = read.page.fittedDrawing()
        let kinds = RepeatedPointTests.kinds(fitted.drawing)
        #expect(!kinds.contains("CIRCLE") && kinds.contains("ARC"))
        #expect(kinds.allSatisfy { $0 == "ARC" || $0 == "SPLINE" })
    }

    /// A hexagon of `inradius` millimetres with corners of `corner` of it, its sides curves
    /// that are straight, and a stroke of four curves through the ends of two axes of
    /// `inradius` with handles of `handle` of it, each written to five decimals.
    static func exact(inradius: Double, corner: Double? = nil, handle: Double = 0.5523) throws
        -> Shapes.Read
    {
        let centre = P(40, 40)
        var elements: [ArcElement] = []
        if let corner {
            let half = Double.pi / 6
            func middle(_ index: Int) -> P {
                let angle = 2 * half * Double(index) + half
                return centre + inradius * (1 - corner) / cos(half) * P(cos(angle), sin(angle))
            }
            for index in 0..<6 {
                let arc = ArcShapes.bezierArc(
                    centre: middle(index), radius: inradius * corner,
                    from: 60 * Double(index), sweep: 60, curves: 1)
                let next = ArcShapes.point(
                    middle(index + 1), inradius * corner, 60 * Double(index + 1))
                let end = arc[0].end
                elements += arc
                let third = (next - end) / 3
                elements.append(.curve(end, end + third, end + 2 * third, next))
            }
        } else {
            let a = inradius
            let k = handle * inradius
            let ends = [P(a, 0), P(0, a), P(-a, 0), P(0, -a), P(a, 0)]
            let arms = [P(0, k), P(-k, 0), P(0, -k), P(k, 0), P(0, k)]
            for index in 0..<4 {
                elements.append(
                    .curve(
                        centre + ends[index], centre + ends[index] + arms[index],
                        centre + ends[index + 1] - arms[index + 1], centre + ends[index + 1]))
            }
        }
        func text(_ point: P) -> String {
            String(format: "%.5f %.5f", point.x * 72 / 25.4, point.y * 72 / 25.4)
        }
        var content = "0.36 w " + text(elements[0].start) + " m"
        for (index, element) in elements.enumerated() {
            guard case .curve(_, let b, let c, let d) = element else { continue }
            let end = index == elements.count - 1 ? elements[0].start : d
            content += " " + text(b) + " " + text(c) + " " + text(end) + " c"
        }
        let page = try FittedDrawingTests.page(content + " S")
        let subpath = try #require(page.paths.first?.subpaths.first)
        let grids = page.subpathGrids()
        let noise = page.coordinateNoise(
            PDF.ArcFitting(), grids: grids, searched: page.searchedSubpaths())
        return Shapes.Read(
            page: page, elements: page.elements(of: subpath), grid: grids[0][0],
            sigma: noise.sigma(grid: grids[0][0]).value)
    }

    @Test("in exact numbers a hexagon with rounded corners within the tolerance is its pieces")
    func exactHexagon() throws {
        let read = try Self.exact(inradius: 0.3, corner: 0.6)
        // 0.010 mm from its best circle at most, which is the tolerance, and 3 per cent of
        // the radius; the numbers are finer than that, so the harmonics are not asked.
        let asked = try read.asked()
        #expect(asked.worst <= PDF.ArcFitting().tolerance)
        #expect(3.5 * read.sigma < PDF.ArcFitting().tolerance)
        let (pieces, bound) = try Self.pieces(read)
        let radius = try #require(Circle.fitting(read.once)).radius
        #expect(pieces.hooks.isEmpty && pieces.sweeps.count == 12)
        #expect(!pieces.isCut(bound: bound, radius: radius))
        #expect(read.whole == nil)
        let fitted = read.page.fittedDrawing()
        let kinds = RepeatedPointTests.kinds(fitted.drawing)
        #expect(!kinds.contains("CIRCLE"))
        #expect(kinds.contains("ARC") && kinds.allSatisfy { $0 == "ARC" || $0 == "SPLINE" })
    }

    @Test("in exact numbers four curves with long handles within the tolerance are no circle")
    func exactSquircle() throws {
        let read = try Self.exact(inradius: 0.2, handle: 0.70)
        let asked = try read.asked()
        let radius = try #require(Circle.fitting(read.once)).radius
        // Cut as a circle is, and within the tolerance: 4 per cent of the radius off, which
        // nothing in a file of exact numbers explains.
        #expect(asked.worst <= PDF.ArcFitting().tolerance)
        let (pieces, bound) = try Self.pieces(read)
        #expect(pieces.hooks.isEmpty && pieces.isCut(bound: bound, radius: radius))
        #expect(asked.worst > ClosedCurvePieces.roundness * radius + 3.5 * read.sigma)
        #expect(read.whole == nil)
        #expect(!RepeatedPointTests.kinds(read.page.fittedDrawing().drawing).contains("CIRCLE"))
        // The same four curves with a circle's handles are one, by the tolerances.
        let circle = try Self.exact(inradius: 0.2)
        #expect(RepeatedPointTests.kinds(circle.page.fittedDrawing().drawing) == ["CIRCLE"])
    }

    // MARK: Sides the rounding left nothing of (issue 160)

    // Three hand-built polygons with rounded corners, sides written as lines, in steps of 0.24
    // point. Every side rounded to no length, so the stroke is curves and repeated points, and
    // each was a CIRCLE by the rule.

    /// A square with corners of 0.8 of its half-width of 0.1 mm: four curves of 90 degrees.
    static let pointedSquare: Shapes.Stroke = [
        [(0, 1), (0, 1), (-1, 1)], [(-1, 1)], [(-2, 1), (-2, 1), (-2, 0)], [(-2, 0)],
        [(-2, -1), (-2, -1), (-1, -1)], [(-1, -1)], [(0, -1), (0, -1), (0, 0)], [(0, 0)],
    ]

    /// A triangle with corners of 0.8 of its inradius of 0.1 mm: three repeated points, which
    /// is one more than a circle's two hooks.
    static let pointedTriangle: Shapes.Stroke = [
        [(0, 1), (-1, 1), (-1, 1)], [(-1, 1), (-1, 1), (-2, 1)], [(-2, 1)],
        [(-3, 1), (-3, 0), (-3, 0)], [(-3, 0), (-3, -1), (-2, -1)], [(-2, -1)],
        [(-1, -1), (-1, -1), (-1, -1)], [(-1, -1), (0, -1), (0, 0)], [(0, 0)],
    ]

    /// An octagon with corners of 0.8 of its inradius of 0.15 mm.
    static let pointedOctagon: Shapes.Stroke = [
        [(0, 1), (0, 1), (-1, 1)], [(-1, 1)], [(-1, 2), (-2, 2), (-2, 2)], [(-2, 2)],
        [(-3, 2), (-3, 2), (-3, 1)], [(-3, 1)], [(-4, 1), (-4, 1), (-4, 0)], [(-4, 0)],
        [(-4, 0), (-4, -1), (-3, -1)], [(-3, -1)], [(-3, -2), (-3, -2), (-2, -2)], [(-2, -2)],
        [(-2, -2), (-1, -2), (-1, -1)], [(-1, -1)], [(0, -1), (0, 0), (0, 0)], [(0, 0)],
    ]

    @Test(
        "a polygon whose sides are lines of no length is read as with the rule off",
        arguments: [pointedSquare, pointedTriangle, pointedOctagon])
    func sidesOfNoLength(stroke: Shapes.Stroke) throws {
        let read = try Shapes.read(stroke, scale: 4)
        #expect(read.elements.contains { $0.isPoint })
        #expect(read.elements.allSatisfy { $0.isPoint || $0.isCurve })
        #expect(read.whole == nil)
        let fitted = read.page.fittedDrawing()
        let off = read.page.fittedDrawing(PDF.ArcFitting(closedCurveCircles: false))
        let kinds = RepeatedPointTests.kinds(fitted.drawing)
        #expect(!kinds.contains("CIRCLE") && kinds.contains("ARC"))
        #expect(
            FittedDrawingTests.described(fitted.drawing)
                == FittedDrawingTests.described(off.drawing))
        #expect(fitted.fits == off.fits)
    }

    @Test("a circle of four curves that repeats its point at two joints is one circle still")
    func twoRepeatedPoints() throws {
        // Hand-built, 0.254 mm in radius on a grid of 0.085 mm: two arcs without the rule.
        let circle: Shapes.Stroke = [
            [(1, -1), (2, -2), (4, -1)], [(5, 0), (6, 2), (5, 3)], [(5, 3)],
            [(5, 5), (3, 5), (1, 4)], [(0, 4), (-1, 2), (0, 0)], [(0, 0)],
        ]
        let read = try Shapes.read(circle, scale: 4)
        #expect(read.elements.filter { $0.isPoint }.count == 2)
        #expect(read.whole != nil)
        let page = read.page
        #expect(RepeatedPointTests.kinds(page.fittedDrawing().drawing) == ["CIRCLE"])
        let off = page.fittedDrawing(PDF.ArcFitting(closedCurveCircles: false))
        #expect(!RepeatedPointTests.kinds(off.drawing).contains("CIRCLE"))
    }

    /// The pieces of a ring of four curves of 90 degrees, in a file rounded to 0.5, with a
    /// line of no length before the curve at each of `joints`, 4 being after the last.
    static func pieces(repeatingAt joints: [Int]) -> ClosedCurvePieces {
        let ring = Self.ring([90, 90, 90, 90])
        var elements = ring.curves
        for joint in joints.sorted(by: >) {
            let point = joint < ring.curves.count ? ring.curves[joint].start : ring.curves[0].start
            elements.insert(.line(point, point), at: joint)
        }
        return ClosedCurvePieces(elements, about: ring.circle, step: 0.5, tolerance: 0.01)
    }

    @Test("a repeated point is a hook at its joint: two are a circle's and three are not")
    func repeatedPointHooks() {
        let two = Self.pieces(repeatingAt: [1, 2])
        #expect(two.hooks == [0, 0] && two.sweeps.count == 4)
        #expect(two.isCut(bound: 0.5, radius: 10))
        let three = Self.pieces(repeatingAt: [1, 2, 3])
        #expect(three.hooks.count == 3 && three.sweeps.count == 4)
        #expect(!three.isCut(bound: 0.5, radius: 10))
    }

    @Test("points repeated at one joint are one hook, also where that joint is the stroke's end")
    func oneJoint() {
        #expect(Self.pieces(repeatingAt: [2, 2, 2]).hooks.count == 1)
        // Before the first curve and after the last one is one joint.
        #expect(Self.pieces(repeatingAt: [0]).hooks.count == 1)
        #expect(Self.pieces(repeatingAt: [4]).hooks.count == 1)
        #expect(Self.pieces(repeatingAt: [0, 4]).hooks.count == 1)
    }

    // MARK: The bounds

    /// A ring of arcs of the `sweeps` given, in degrees, end to end about the origin at a
    /// radius of 10, each one curve; a sweep of 0 is a curve of no length.
    static func ring(_ sweeps: [Double]) -> (curves: [ArcElement], circle: Circle) {
        var curves: [ArcElement] = []
        var from = 0.0
        for sweep in sweeps {
            if sweep == 0 {
                let at = ArcShapes.point(P(0, 0), 10, from)
                curves.append(.curve(at, at, at, at))
            } else {
                curves += ArcShapes.bezierArc(
                    centre: P(0, 0), radius: 10, from: from, sweep: sweep, curves: 1)
            }
            from += sweep
        }
        return (curves, Circle(centre: P(0, 0), radius: 10))
    }

    /// The pieces of `ring(sweeps)` in a file rounded to `step`.
    static func pieces(of sweeps: [Double], step: Double) -> ClosedCurvePieces {
        let ring = Self.ring(sweeps)
        return ClosedCurvePieces(ring.curves, about: ring.circle, step: step, tolerance: 0.01)
    }

    @Test("two hooks are a circle's and a third is not, on the same four curves")
    func thirdHook() {
        // A hook of 4 degrees has a chord of 0.70, under 1.5 steps of 0.5.
        let two = Self.pieces(of: [4, 88, 88, 4, 88, 88], step: 0.5)
        #expect(two.hooks.count == 2 && two.sweeps.count == 4)
        #expect(two.isCut(bound: 0.5, radius: 10))
        let three = Self.pieces(of: [4, 87, 87, 4, 87, 4, 87], step: 0.5)
        #expect(three.hooks.count == 3 && three.sweeps.count == 4)
        // The four curves are of one sweep, so it is the third hook that refuses it.
        let mean = three.sweeps.reduce(0, +) / 4
        #expect(three.sweeps.allSatisfy { abs($0 - mean) < 1e-9 })
        #expect(!three.isCut(bound: 0.5, radius: 10))
    }

    @Test("the first curve of no length is passed over and the second is a hook")
    func secondCurveOfNoLength() {
        let one = Self.pieces(of: [4, 88, 0, 88, 4, 88, 88], step: 0.5)
        #expect(one.hooks.count == 2 && one.sweeps.count == 4)
        #expect(one.isCut(bound: 0.5, radius: 10))
        let two = Self.pieces(of: [4, 88, 0, 88, 4, 88, 0, 88], step: 0.5)
        #expect(two.hooks.count == 3 && two.sweeps.count == 4)
        #expect(two.hooks.filter { $0 == 0 }.count == 1)
        #expect(!two.isCut(bound: 0.5, radius: 10))
    }

    @Test("a piece under a third of the longest chord is a hook, and one over it is a curve")
    func hookShare() {
        // A step of 100, so that the share alone decides. Chords of 4.414 and 4.482 where
        // the longest are 13.334 and 13.321: 0.3310 and 0.3365 of them.
        func chord(_ sweep: Double) -> Double { 20 * sin(sweep / 2 * .pi / 180) }
        let under = Self.pieces(of: [25.5, 83.625, 83.625, 83.625, 83.625], step: 100)
        #expect(chord(25.5) / chord(83.625) < ClosedCurvePieces.hookShare)
        #expect(chord(25.5) / chord(83.625) > 0.33)
        #expect(under.hooks.count == 1 && under.sweeps.count == 4)
        let over = Self.pieces(of: [25.9, 83.525, 83.525, 83.525, 83.525], step: 100)
        #expect(chord(25.9) / chord(83.525) > ClosedCurvePieces.hookShare)
        #expect(chord(25.9) / chord(83.525) < 0.337)
        #expect(over.hooks.isEmpty && over.sweeps.count == 5)
    }

    // MARK: The option

    @Test("the option is on by default and takes nothing from a driver's circle")
    func option() throws {
        #expect(PDF.ArcFitting().closedCurvePieces)
        var off = PDF.ArcFitting()
        off.closedCurvePieces = false
        for stroke in [Shapes.fromCorner, Shapes.fromLeft, Shapes.fromHook] {
            let page = try Shapes.page(stroke)
            let fits = page.fittedDrawing().fits
            #expect(fits.map(\.shape) == [.circle])
            #expect(fits == page.fittedDrawing(off).fits)
        }
    }

    // MARK: The sheets

    @Test(
        "the circles the rule reads on five sheets of finer numbers are circles still",
        .enabled(
            if: ["en49", "en01", "el18", "el34", "el31"].allSatisfy {
                CorpusTests.exists("tecs-pairs/\($0).pdf")
            }),
        arguments: [
            ("en49", 0.2536, 1), ("en01", 0.3383, 1), ("el18", 1.0998, 1), ("el34", 1.6716, 1),
            ("el31", 2.2854, 1), ("en01", 0.0848, 21),
        ])
    func sheets(name: String, radius: Double, count: Int) throws {
        let page = try #require(
            try PDF.read(contentsOf: CorpusTests.file("tecs-pairs/\(name).pdf"), maximumPages: 1)
                .pages.first)
        let whole = page.fittedDrawing().fits.filter {
            $0.shape == .circle && $0.segments == 6 && $0.decidedBy == .test
                && abs($0.radius - radius) < 0.0002
        }
        #expect(whole.count == count)
    }
}
