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
