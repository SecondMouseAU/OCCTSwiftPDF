import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A circle drawn as two half strokes that meet exactly, one of them with a piece of curve one
/// device step long at each end, is one `CIRCLE` and not an `ARC` a step short of the turn
/// (issue 148).
@Suite("Bridged circle")
struct BridgedCircleTests {
    /// The half strokes of `ec41.pdf` that start `158.28 174.111 m` and `158.28 172.611 m`, as
    /// the file has them in one path: the right halves of two circles about one centre, each
    /// with a `c` of one step of 0.06 point at its start and at its end.
    static let rightHalves = """
        158.28 174.111 m
        158.28 174.111 158.28 174.111 158.34 174.111 c
        159.18 174.111 159.9 174.771 159.9 175.671 c
        159.9 176.511 159.18 177.231 158.34 177.231 c
        158.28 177.231 158.28 177.231 158.28 177.231 c
        158.28 172.611 m
        158.28 172.611 158.28 172.611 158.34 172.611 c
        160.02 172.611 161.4 173.931 161.4 175.671 c
        161.4 177.351 160.02 178.731 158.34 178.731 c
        158.28 178.731 158.28 178.731 158.28 178.731 c
        S
        """

    /// The left halves, from another path of the file: each starts where its right half ends
    /// and ends where that one starts.
    static let leftHalves = """
        158.28 177.231 m
        157.44 177.171 156.78 176.511 156.78 175.671 c
        156.78 174.771 157.44 174.111 158.28 174.111 c
        158.28 178.731 m
        156.6 178.671 155.28 177.351 155.28 175.671 c
        155.28 173.991 156.6 172.611 158.28 172.611 c
        S
        """

    /// The smaller of the two circles alone, its two halves in two strokes.
    static let small = """
        158.28 174.111 m
        158.28 174.111 158.28 174.111 158.34 174.111 c
        159.18 174.111 159.9 174.771 159.9 175.671 c
        159.9 176.511 159.18 177.231 158.34 177.231 c
        158.28 177.231 158.28 177.231 158.28 177.231 c
        S
        158.28 177.231 m
        157.44 177.171 156.78 176.511 156.78 175.671 c
        156.78 174.771 157.44 174.111 158.28 174.111 c
        S
        """

    /// The strokes of `ec39.pdf` that start `315.96 897.148 m` and `315.96 904.708 m`: the
    /// pieces of one step have a control point one step past an end, along the chord's line.
    static let pastTheEnd = """
        315.96 897.148 m
        315.9 897.148 315.96 897.148 316.02 897.148 c
        318.06 897.148 319.8 898.828 319.8 900.928 c
        319.8 902.968 318.06 904.708 316.02 904.708 c
        315.96 904.708 315.9 904.708 315.96 904.708 c
        315.96 904.708 m
        313.86 904.648 312.24 902.968 312.24 900.928 c
        312.24 898.828 313.86 897.148 315.96 897.148 c
        S
        """

    /// The strokes of `es08.pdf` that start `435.54 231.028 m` and `429.66 231.028 m`: the
    /// halves are the upper and the lower, and the pieces of one step run along y.
    static let upright = """
        435.54 231.028 m
        435.54 231.028 435.54 231.028 435.54 231.088 c
        435.54 232.708 434.22 234.028 432.6 234.028 c
        430.98 234.028 429.66 232.708 429.66 231.088 c
        429.66 231.028 429.66 231.028 429.66 231.028 c
        S
        429.66 231.028 m
        429.66 229.408 430.98 228.148 432.6 228.148 c
        434.16 228.148 435.48 229.408 435.54 231.028 c
        S
        """

    /// Strokes of one line each on steps of 0.06 point, the y of each `offset` off: the rest
    /// of a sheet, which shows the page's grid.
    static func lines(offset: Double) -> String {
        (0..<20).map { index -> String in
            let x = Double(1700 + index * 7) * 0.06
            let y = Double(2500 + index * 3) * 0.06 + offset
            return String(format: "%.3f %.3f m %.3f %.3f l S", x, y, x + 1.5, y + 0.66)
        }.joined(separator: "\n")
    }

    /// A page of the strokes of `el39.pdf`, whose grid three decimals split in two along y as
    /// they do on `ec41.pdf`, and `strokes`.
    static func page(_ strokes: String) throws -> PDF.Page {
        try PageGridOffsetTests.page(PageGridOffsetTests.strokes, strokes)
    }

    /// The reads a test of one of the rule's own conditions makes: the default, and the one
    /// that does not ask how the loop is cut (issue 164), which would refuse many of these
    /// strokes by itself and hide a condition that no longer did.
    static var reads: [PDF.ArcFitting] {
        var uncut = PDF.ArcFitting()
        uncut.closedCurvePieces = false
        return [PDF.ArcFitting(), uncut]
    }

    @Test("Two half strokes that close with a piece of one step are one circle")
    func halfStrokes() throws {
        let page = try Self.page(Self.rightHalves + "\n" + Self.leftHalves)
        #expect(abs(PageGridOffsetTests.step(page) - 0.06) < 1e-9)
        let fitted = page.fittedDrawing()
        // The two circles and nothing else of the strokes: no arc, and no piece left over.
        let kinds = GridGapCircleTests.kinds(fitted)
        #expect(kinds.circles == 2 && kinds.arcs == 0 && kinds.others == 0)
        let radii = fitted.fits.map(\.radius).sorted()
        #expect(radii.count == 2)
        if radii.count == 2 {
            // Half the box of each, 3.12 and 6.12 points across.
            #expect(abs(radii[0] - 1.56 * 25.4 / 72) < 0.002)
            #expect(abs(radii[1] - 3.06 * 25.4 / 72) < 0.002)
        }
        for fit in fitted.fits {
            #expect(fit.shape == .circle && fit.input == .curves && fit.segments == 6)
            #expect(fit.sources.count == 2)
        }
    }

    @Test("With the option off the strokes are read as they were")
    func optionOff() throws {
        let page = try Self.page(Self.small)
        #expect(GridGapCircleTests.kinds(page.fittedDrawing()).circles == 1)
        var options = PDF.ArcFitting()
        options.bridgedCircles = false
        #expect(GridGapCircleTests.kinds(page.fittedDrawing(options)).circles == 0)
    }

    @Test("A control point a step past the end of the piece, and a piece along y")
    func otherPieces() throws {
        for strokes in [Self.pastTheEnd, Self.upright] {
            let page = try FittedDrawingTests.page(
                "0.18 w\n" + Self.lines(offset: 0.028) + "\n" + strokes)
            #expect(abs(PageGridOffsetTests.step(page) - 0.06) < 1e-9)
            let fitted = page.fittedDrawing()
            let kinds = GridGapCircleTests.kinds(fitted)
            #expect(kinds.circles == 1 && kinds.arcs == 0 && kinds.others == 0)
            #expect(fitted.fits.count == 1)
        }
    }

    @Test("On a page that shows no grid the strokes stay an arc")
    func noGrid() throws {
        #expect(GridGapCircleTests.kinds(try Self.page(Self.small).fittedDrawing()).circles == 1)
        // The lines of the page at six decimals, each moved by its own share of a point.
        let lines = (0..<20).map { index -> String in
            let at = 100 + Double(index) * 7.003817
            return String(format: "%.6f %.6f m %.6f %.6f l S", at, at / 3, at + 5, at / 3 + 2)
        }.joined(separator: "\n")
        let page = try FittedDrawingTests.page("0.18 w\n" + lines + "\n" + Self.small)
        #expect(PageGridOffsetTests.step(page) == 0)
        let fitted = page.fittedDrawing()
        #expect(!fitted.fits.isEmpty)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc })
    }

    @Test("A loop that is a thousandth of a point open in the file stays an arc")
    func openLoop() throws {
        #expect(GridGapCircleTests.kinds(try Self.page(Self.small).fittedDrawing()).circles == 1)
        // The left half starts a thousandth of a point under where the right half ends, at
        // the other of the two values the page's y has there, so the page keeps its grid.
        // The two strokes are still joined into the one arc of five curves, the piece is
        // still the one segment beside it and still runs between its ends: only the loop
        // is not closed.
        let open = Self.small.replacingOccurrences(
            of: "S\n158.28 177.231 m", with: "S\n158.28 177.230 m")
        #expect(open != Self.small)
        let page = try Self.page(open)
        #expect(abs(PageGridOffsetTests.step(page) - 0.06) < 1e-9)
        for options in Self.reads {
            let fitted = page.fittedDrawing(options)
            #expect(fitted.fits.count == 1)
            #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.segments == 5 })
            let kinds = GridGapCircleTests.kinds(fitted)
            #expect(kinds.arcs == 1 && kinds.others == 1)
        }
    }

    @Test("A notch or a spur of three pieces of one step between the ends is left as read")
    func notch() throws {
        #expect(GridGapCircleTests.kinds(try Self.page(Self.small).fittedDrawing()).circles == 1)
        let start = "158.28 174.111"
        let end = "158.34 174.111"
        // Each piece a `c` of one step with its control points on its end, as the file's.
        func pieces(_ points: [String]) -> String {
            zip(points, points.dropFirst()).map { "\($0) \($1) \($1) c" }.joined(separator: "\n")
        }
        let routes = [
            // Out of the circle, across and back: a notch one step deep.
            [start, "158.28 174.051", "158.34 174.051", end],
            // Into the circle.
            [start, "158.28 174.171", "158.34 174.171", end],
            // Out and back along one line, then across: a spur.
            [start, "158.28 174.051", start, end],
        ]
        for route in routes {
            let strokes = Self.small.replacingOccurrences(
                of: "158.28 174.111 158.28 174.111 158.34 174.111 c", with: pieces(route))
            #expect(strokes != Self.small)
            let page = try Self.page(strokes)
            for options in Self.reads {
                let fitted = page.fittedDrawing(options)
                // The arc of five curves, and the three pieces beside it.
                #expect(fitted.fits.count == 1)
                #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.segments == 5 })
                let kinds = GridGapCircleTests.kinds(fitted)
                #expect(kinds.circles == 0 && kinds.arcs == 1 && kinds.others == 3)
            }
        }
    }

    /// The strokes of a loop through the eight points of the grid that lie on one circle of
    /// 2.55 steps in radius, in steps of 0.12 point: two of the points are one step apart,
    /// and the piece between them subtends 22.6 degrees.
    static let tiny: String = {
        func point(_ x: Int, _ y: Int) -> String {
            String(format: "%.2f %.2f", Double(417 + x) * 0.12, Double(834 + y) * 0.12)
        }
        return """
            \(point(0, -2)) m
            \(point(0, -2)) \(point(0, -2)) \(point(1, -2)) c
            \(point(2, -2)) \(point(3, 0)) \(point(3, 1)) c
            \(point(3, 2)) \(point(1, 3)) \(point(0, 3)) c
            S
            \(point(0, 3)) m
            \(point(-1, 3)) \(point(-2, 1)) \(point(-2, 0)) c
            \(point(-2, -1)) \(point(-1, -2)) \(point(0, -2)) c
            S
            """
    }()

    @Test("A loop so small that one step is over 20 degrees of it stays an arc")
    func smallLoop() throws {
        let lines = (0..<20).map { index -> String in
            let x = Double(170 + index * 7) * 0.12
            let y = Double(250 + index * 3) * 0.12
            return String(format: "%.2f %.2f m %.2f %.2f l S", x, y, x + 3, y + 1.32)
        }.joined(separator: "\n")
        let page = try FittedDrawingTests.page("0.18 w\n" + lines + "\n" + Self.tiny)
        #expect(abs(PageGridOffsetTests.step(page) - 0.12) < 1e-9)
        let fitted = page.fittedDrawing()
        // One arc of the four curves, over `minimumRadius`, and the piece beside it.
        #expect(fitted.fits.count == 1)
        #expect(fitted.fits.allSatisfy { $0.shape == .arc && $0.segments == 4 })
        #expect(fitted.fits.allSatisfy { $0.radius > 0.1 && $0.radius < 0.11 })
        let kinds = GridGapCircleTests.kinds(fitted)
        #expect(kinds.circles == 0 && kinds.arcs == 1 && kinds.others == 1)
    }

    /// The plan of `page` as `fittedDrawing()` has it before the rule, and whether the rule
    /// then makes a circle, asked of the paths of `asked`.
    static func bridged(planOf page: PDF.Page, asked: PDF.Page) -> Bool {
        let fitting = PDF.ArcFitting()
        let grids = page.subpathGrids()
        let searched = page.searchedSubpaths()
        let noise = page.coordinateNoise(fitting, grids: grids, searched: searched)
        let ends = page.subpathEnds(searched: searched)
        var arcs = page.arcPlan(fitting, grids: grids, searched: searched, noise: noise, ends: ends)
        var curves = page.curvePlan(
            fitting, arcs: &arcs, grids: grids, searched: searched, noise: noise, ends: ends)
        let before = arcs.arcs.filter(\.arc.isCircle).count
        asked.planBridgedCircles(fitting, &arcs, curves: &curves)
        return arcs.arcs.filter(\.arc.isCircle).count == before + 1
    }

    @Test("The piece as a straight segment, which arc recovery did not take, is no bridge")
    func straightPiece() throws {
        // A one-step `l` in the file is taken by arc recovery itself where it lies within
        // the tolerance (issue 153), so the rule never sees one there. This asks the rule
        // alone: the plan of the real strokes, in which the piece is free, and the same
        // paths with that piece a straight segment between the same two points, as `l`
        // or a closing `h` leaves it.
        let page = try Self.page(Self.small)
        #expect(Self.bridged(planOf: page, asked: page))
        var straight = page
        var changed = 0
        for path in straight.paths.indices {
            for subpath in straight.paths[path].subpaths.indices {
                let start = straight.paths[path].subpaths[subpath].start
                guard abs(start.x - 158.28) < 1e-6, abs(start.y - 174.111) < 1e-6,
                    case .curve(_, _, let end) = straight.paths[path].subpaths[subpath].segments[0]
                else { continue }
                #expect(abs(end.x - 158.34) < 1e-6 && abs(end.y - 174.111) < 1e-6)
                straight.paths[path].subpaths[subpath].segments[0] = .line(to: end)
                changed += 1
            }
        }
        #expect(changed == 1)
        #expect(!Self.bridged(planOf: page, asked: straight))
    }

    @Test("A piece of two steps, and one with a control point off its chord, are no bridge")
    func longerOrBentPiece() throws {
        #expect(GridGapCircleTests.kinds(try Self.page(Self.small).fittedDrawing()).circles == 1)
        // The two ends of the loop two steps from the quarters: pieces of 0.12 point.
        let longer = """
            158.22 174.111 m
            158.22 174.111 158.22 174.111 158.34 174.111 c
            159.18 174.111 159.9 174.771 159.9 175.671 c
            159.9 176.511 159.18 177.231 158.34 177.231 c
            158.22 177.231 158.22 177.231 158.22 177.231 c
            S
            158.22 177.231 m
            157.44 177.171 156.78 176.511 156.78 175.671 c
            156.78 174.771 157.44 174.111 158.22 174.111 c
            S
            """
        // The piece the arc does not take, the first of the stroke, with a control point a
        // step below its chord: a hook.
        let bent = Self.small.replacingOccurrences(
            of: "158.28 174.111 158.28 174.111 158.34 174.111 c",
            with: "158.28 174.051 158.28 174.111 158.34 174.111 c")
        #expect(bent != Self.small)
        for strokes in [longer, bent] {
            let page = try Self.page(strokes)
            for options in Self.reads {
                let fitted = page.fittedDrawing(options)
                #expect(!fitted.fits.isEmpty)
                #expect(fitted.fits.allSatisfy { $0.shape == .arc })
            }
        }
    }

    @Test("An arc and a flat of one step drawn as a line stay an arc and a line")
    func flat() throws {
        #expect(GridGapCircleTests.kinds(try Self.page(Self.small).fittedDrawing()).circles == 1)
        // The same circle as one stroke of four curves that stops a step short of its start,
        // and the step drawn as a stroke of its own with `l`: a shaft with a flat.
        let arc = """
            158.34 174.111 m
            159.18 174.111 159.9 174.771 159.9 175.671 c
            159.9 176.511 159.18 177.231 158.34 177.231 c
            157.44 177.231 156.78 176.511 156.78 175.671 c
            156.78 174.771 157.44 174.111 158.28 174.111 c
            S
            """
        let shaft = try Self.page(arc + "\n158.28 174.111 m 158.34 174.111 l S").fittedDrawing()
        #expect(shaft.fits.count == 1)
        #expect(shaft.fits.allSatisfy { $0.shape == .arc })
        let lines = shaft.drawing.entities.filter { if case .line = $0 { true } else { false } }
        #expect(lines.count == PageGridOffsetTests.strokes.count + 1)
        // A keyed hole: the arc, and three lines round a slot one step wide in its subpath.
        let slot = arc.replacingOccurrences(
            of: "158.28 174.111 c\nS",
            with: "158.28 174.111 c\n158.28 173.931 l 158.34 173.931 l 158.34 174.111 l\nS")
        #expect(slot != arc)
        let hole = try Self.page(slot).fittedDrawing()
        #expect(hole.fits.count == 1)
        #expect(hole.fits.allSatisfy { $0.shape == .arc })
        #expect(GridGapCircleTests.kinds(hole).others == 1)
    }

    // MARK: A loop that is not cut as a circle is (issue 164)

    // Three hand-built polygons with rounded corners, sides written as curves, in steps of 0.06
    // point. Each was a CIRCLE by the rule: arc recovery took all of it but one side of a step.

    /// A hexagon with corners of 0.8 of its half-width of 0.064 mm, with no hook.
    ///
    /// Its six corners sweep 40 to 46 degrees and its six sides 16 to 20, within what two
    /// moved ends add at that radius. But no side is under a third of the longest chord, the
    /// bridge among them, so the bridge is no hook.
    static let hexagon: ClosedCurveCircleTests.Stroke = [
        [(0, 0), (-1, 1), (-1, 2)], [(-2, 2), (-2, 2), (-2, 2)], [(-3, 2), (-4, 2), (-4, 2)],
        [(-5, 2), (-5, 2), (-5, 2)], [(-6, 1), (-6, 0), (-6, 0)], [(-6, -1), (-6, -1), (-6, -1)],
        [(-6, -2), (-6, -3), (-5, -3)], [(-5, -3), (-5, -3), (-4, -3)],
        [(-4, -4), (-3, -4), (-2, -3)], [(-2, -3), (-2, -3), (-1, -3)],
        [(-1, -3), (0, -2), (0, -1)], [(0, -1), (0, -1), (0, 0)],
    ]

    /// A square with corners of 0.8 of its half-width of 0.1 mm, with two sides as hooks.
    ///
    /// The rest are curves of two sweeps, 31 degrees from their mean where 25 are allowed.
    static let square: ClosedCurveCircleTests.Stroke = [
        [(0, 3), (-1, 4), (-3, 4)], [(-4, 4), (-5, 4), (-5, 4)], [(-7, 4), (-9, 3), (-9, 0)],
        [(-9, 0), (-9, -1), (-9, -1)], [(-9, -4), (-7, -5), (-5, -5)],
        [(-5, -5), (-4, -5), (-3, -5)], [(-1, -5), (0, -4), (0, -1)], [(0, -1), (0, 0), (0, 0)],
    ]

    /// An octagon with corners of 0.8 of its half-width of 0.15 mm, with its eight sides as hooks.
    static let octagon: ClosedCurveCircleTests.Stroke = [
        [(0, 1), (-1, 3), (-2, 4)], [(-2, 4), (-2, 4), (-3, 5)], [(-4, 6), (-5, 6), (-7, 6)],
        [(-7, 6), (-7, 6), (-8, 6)], [(-9, 6), (-11, 6), (-12, 5)],
        [(-12, 4), (-12, 4), (-13, 4)], [(-14, 3), (-14, 1), (-14, 0)],
        [(-14, -1), (-14, -1), (-14, -1)], [(-14, -3), (-14, -4), (-13, -5)],
        [(-12, -6), (-12, -6), (-12, -6)], [(-11, -7), (-9, -8), (-8, -8)],
        [(-7, -8), (-7, -8), (-7, -8)], [(-5, -8), (-4, -7), (-3, -6)],
        [(-2, -6), (-2, -6), (-2, -5)], [(-1, -4), (0, -3), (0, -1)], [(0, -1), (0, -1), (0, 0)],
    ]

    /// A page of `strokes` among lines that show its grid of 0.06 point.
    static func gridPage(_ strokes: String) throws -> PDF.Page {
        try FittedDrawingTests.page("0.18 w\n" + lines(offset: 0) + "\n" + strokes)
    }

    @Test(
        "A polygon whose arc is all of it but one side of a step is read as with the rule off",
        arguments: [
            (hexagon, 22.92), (square, 8.82), (octagon, 23.16),
        ])
    func polygon(stroke: ClosedCurveCircleTests.Stroke, x: Double) throws {
        let page = try Self.gridPage(
            ClosedCurveCircleTests.operators(stroke, from: (x, 2.88)) + " S")
        #expect(abs(PageGridOffsetTests.step(page) - 0.06) < 1e-9)
        // The control: without the question the loop is a CIRCLE.
        var unasked = PDF.ArcFitting()
        unasked.closedCurvePieces = false
        #expect(page.fittedDrawing(unasked).fits.map(\.shape) == [.circle])
        var options = PDF.ArcFitting()
        options.bridgedCircles = false
        let off = page.fittedDrawing(options)
        // What the rule was asked of: one arc, and the side it lacks as a spline.
        #expect(off.fits.map(\.shape) == [.arc])
        #expect(GridGapCircleTests.kinds(off).others == 1)
        let fitted = page.fittedDrawing()
        #expect(
            FittedDrawingTests.described(fitted.drawing)
                == FittedDrawingTests.described(off.drawing))
        #expect(fitted.fits == off.fits)
    }

    // MARK: A loop of more than two strokes, and one drawn the other way

    /// A circle of 26 steps of 0.06 point as the driver's half strokes are made, its right half
    /// with a piece of one step at each end, and its left half as two strokes of one quarter.
    static let rightOfThree = """
        158.34 172.44 m
        158.34 172.44 158.34 172.44 158.40 172.44 c
        159.24 172.44 159.96 173.16 159.96 174.00 c
        159.96 174.84 159.24 175.56 158.40 175.56 c
        158.34 175.56 158.34 175.56 158.34 175.56 c
        S
        """

    /// The upper left quarter, drawn on from where the right half ends.
    static let upper = "158.34 175.56 m 157.56 175.56 156.84 174.84 156.84 174.00 c S"
    /// The same quarter drawn the other way.
    static let upperTurned = "156.84 174.00 m 156.84 174.84 157.56 175.56 158.34 175.56 c S"
    /// The lower left quarter, drawn on to where the right half starts.
    static let lower = "156.84 174.00 m 156.84 173.16 157.56 172.44 158.34 172.44 c S"
    /// The same quarter drawn the other way.
    static let lowerTurned = "158.34 172.44 m 157.56 172.44 156.84 173.16 156.84 174.00 c S"

    @Test(
        "A loop of three strokes is a circle whichever way each stroke is drawn",
        arguments: [
            [upper, lower], [lower, upper], [upperTurned, lower], [upper, lowerTurned],
            [upperTurned, lowerTurned],
        ])
    func threeStrokes(others: [String]) throws {
        let page = try Self.gridPage(([Self.rightOfThree] + others).joined(separator: "\n"))
        #expect(abs(PageGridOffsetTests.step(page) - 0.06) < 1e-9)
        let fitted = page.fittedDrawing()
        let kinds = GridGapCircleTests.kinds(fitted)
        #expect(kinds.circles == 1 && kinds.arcs == 0 && kinds.others == 0)
        #expect(fitted.fits.map(\.segments) == [6])
        #expect(fitted.fits.map(\.sources.count) == [3])
    }

    @Test(
        "ec41.pdf: the four circles drawn as half strokes are circles",
        .enabled(if: CorpusTests.exists("tecs-pairs/ec41.pdf")))
    func distillerSheet() throws {
        let document = try PDF.read(
            contentsOf: CorpusTests.file("tecs-pairs/ec41.pdf"), maximumPages: 1)
        let page = try #require(document.pages.first)
        let fits = page.fittedDrawing().fits
        for (x, y) in [(61.9703, 154.0457), (240.3840, 154.0457)] {
            let near = fits.filter { hypot($0.center.x - x, $0.center.y - y) < 0.01 }
            // The reference has two half circles of r 0.5495 and two of r 1.0728 at each.
            #expect(near.map(\.shape) == [.circle, .circle])
            #expect(near.map { ($0.radius * 100).rounded() / 100 }.sorted() == [0.55, 1.08])
        }
    }
}
