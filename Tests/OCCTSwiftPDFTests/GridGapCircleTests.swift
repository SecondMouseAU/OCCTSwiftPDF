import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A circle whose start a driver rounded to the page's grid is one `CIRCLE` (issue 138): the
/// stroke ends half a device unit from its `m`, which no device shows.
@Suite("Grid gap circle")
struct GridGapCircleTests {
    /// The stroke of `dd16.pdf` that starts `315.84 432.24 m`, as the file has it: a circle in
    /// a box of 13 units of 0.24 point (300 to the inch), whose last curve ends at 432.12.
    static let coarse = """
        315.84 432.24 m
        315.84 432.9811 315.1411 433.68 314.28 433.68 c
        313.4189 433.68 312.72 432.9811 312.72 432.12 c
        312.72 431.2589 313.4189 430.56 314.28 430.56 c
        315.1411 430.56 315.84 431.2589 315.84 432.12 c
        S
        """

    /// The stroke of `tk900.pdf` that starts `179.52 235.68 m`, as the file has it: a circle
    /// in a box of 9 units of 0.12 point (600 to the inch), whose last curve ends at 235.62.
    static let fine = """
        179.52 235.68 m
        179.52 235.9181 179.2781 236.16 178.98 236.16 c
        178.6819 236.16 178.44 235.9181 178.44 235.62 c
        178.44 235.3219 178.6819 235.08 178.98 235.08 c
        179.2781 235.08 179.52 235.3219 179.52 235.62 c
        S
        """

    /// Strokes of one line each, twenty unless said, on whole multiples of `unit` points, as
    /// the rest of such a sheet is: what shows the page's grid. `offset` moves each off it by
    /// its own multiple.
    static func lines(unit: Double, offset: Double = 0, count: Int = 20) -> String {
        (0..<count).map { index -> String in
            let x = Double(170 + index * 7) * unit + offset * Double(index + 1)
            let y = Double(250 + index * 3) * unit + offset * Double(index + 2)
            return String(
                format: "%.3f %.3f m %.3f %.3f l S", x, y, x + 25 * unit, y + 11 * unit)
        }.joined(separator: "\n")
    }

    static func page(_ stroke: String, unit: Double, offset: Double = 0) throws -> PDF.Page {
        try FittedDrawingTests.page(
            "0.24 w 1 J 1 j\n" + lines(unit: unit, offset: offset) + "\n" + stroke)
    }

    /// The circles and arcs of a read, and the other entities that are no `LINE`.
    static func kinds(_ fitted: PDF.FittedDrawing) -> (circles: Int, arcs: Int, others: Int) {
        var found = (circles: 0, arcs: 0, others: 0)
        for entity in fitted.drawing.entities {
            switch entity {
            case .circle: found.circles += 1
            case .arc: found.arcs += 1
            case .line: break
            default: found.others += 1
            }
        }
        return found
    }

    /// An arc of curves from `start` round a centre `across` units to its left and `half`
    /// units below it, to the point `2 * half` units below the start: a ring with a gap of
    /// that many units, each curve a quarter turn or less, written to four decimals.
    static func ring(
        from start: CGPoint, across: Double, gap: Double, unit: Double
    ) -> String {
        let centre = CGPoint(x: start.x - across * unit, y: start.y - gap / 2 * unit)
        let radius = hypot(across, gap / 2) * unit
        let first = atan2(gap / 2, across)
        let sweep = 2 * Double.pi - 2 * first
        let pieces = 4
        let step = sweep / Double(pieces)
        let handle = 4.0 / 3.0 * tan(step / 4) * radius
        func on(_ angle: Double) -> CGPoint {
            CGPoint(x: centre.x + radius * cos(angle), y: centre.y + radius * sin(angle))
        }
        func text(_ point: CGPoint) -> String { String(format: "%.4f %.4f", point.x, point.y) }
        var out = String(format: "%.2f %.2f m", start.x, start.y)
        for piece in 0..<pieces {
            let from = first + Double(piece) * step
            let to = from + step
            let a = on(from)
            let b = on(to)
            let one = CGPoint(x: a.x - handle * sin(from), y: a.y + handle * cos(from))
            let two = CGPoint(x: b.x + handle * sin(to), y: b.y - handle * cos(to))
            out += "\n\(text(one)) \(text(two)) \(text(b)) c"
        }
        return out + "\nS"
    }

    /// An arc of four curves from `start` the long way round to `end`, counter-clockwise, on
    /// a circle of `radius` points: the start written to two decimals, the rest to four.
    static func ring(from start: CGPoint, to end: CGPoint, radius: Double) -> String {
        let chord = hypot(end.x - start.x, end.y - start.y)
        let height = (radius * radius - chord * chord / 4).squareRoot()
        // The centre is to the left of the way from the start to the end, so that the short
        // way from the start to the end is clockwise and the long way is not.
        let centre = CGPoint(
            x: (start.x + end.x) / 2 - (end.y - start.y) / chord * height,
            y: (start.y + end.y) / 2 + (end.x - start.x) / chord * height)
        let first = atan2(start.y - centre.y, start.x - centre.x)
        let sweep = 2 * Double.pi - 2 * asin(Double(chord) / (2 * Double(radius)))
        let step = sweep / 4
        let handle = 4.0 / 3.0 * tan(step / 4) * radius
        func on(_ angle: Double) -> CGPoint {
            CGPoint(x: centre.x + radius * cos(angle), y: centre.y + radius * sin(angle))
        }
        func text(_ point: CGPoint) -> String { String(format: "%.4f %.4f", point.x, point.y) }
        var out = String(format: "%.2f %.2f m", start.x, start.y)
        for piece in 0..<4 {
            let from = first + Double(piece) * step
            let to = from + step
            let a = on(from)
            let b = on(to)
            let one = CGPoint(x: a.x - handle * sin(from), y: a.y + handle * cos(from))
            let two = CGPoint(x: b.x + handle * sin(to), y: b.y - handle * cos(to))
            out += "\n\(text(one)) \(text(two)) \(text(b)) c"
        }
        return out + "\nS"
    }

    /// Whether the read of `page` is, entity for entity and fit for fit, the read with the
    /// option off: the rule did nothing there.
    static func untouched(_ page: PDF.Page) -> Bool {
        let on = page.fittedDrawing()
        let off = page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))
        return on.fits == off.fits && !on.fits.isEmpty
            && String(describing: on.drawing.entities) == String(describing: off.drawing.entities)
    }

    @Test("the driver's circle at 300 to the inch is one CIRCLE, with the fit the arc had")
    func coarseCircle() throws {
        let page = try Self.page(Self.coarse, unit: 0.24)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted) == (1, 0, 0))
        #expect(fitted.drawing.counts.circle == 1)
        #expect(fitted.drawing.counts.arc == 0)
        let fit = try #require(fitted.fits.first)
        #expect(fitted.fits.count == 1)
        #expect(fit.shape == .circle)
        #expect(fit.input == .curves)
        #expect(fit.segments == 4)
        #expect(fit.sweepDeg == 360)
        #expect(fit.decidedBy == .gates)
        // Half the box of 13 units, 0.5503 mm, and the centre of the box.
        #expect(abs(fit.radius - 6.5 * 0.24 * 25.4 / 72) < 0.002)
        #expect(abs(fit.center.x - 314.28 * 25.4 / 72) < 0.002)
        #expect(abs(fit.center.y - 432.12 * 25.4 / 72) < 0.002)
        guard case .circle(let centre, let radius, _, _) = fitted.drawing.entities[fit.entityIndex]
        else {
            Issue.record("the fit's entity is no circle")
            return
        }
        #expect(radius == fit.radius)
        #expect(centre.x == fit.center.x)
        // The entity is named as the arc was: the stroke, its place in it, and `FITTED`.
        let locator = fitted.drawing.identity(ofEntityAt: fit.entityIndex).locator
        #expect(locator == "p1:op\(fit.sources[0].operatorIndex):0:FITTED")
        #expect(fitted.curvesReplaced == 4)
    }

    @Test("the driver's circle at 600 to the inch is one CIRCLE")
    func fineCircle() throws {
        let page = try Self.page(Self.fine, unit: 0.12)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted) == (1, 0, 0))
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle)
        #expect(fit.segments == 4)
        #expect(abs(fit.radius - 4.5 * 0.12 * 25.4 / 72) < 0.002)
    }

    @Test("both strokes on one page of the coarser grid are two CIRCLEs")
    func bothOnOnePage() throws {
        let page = try Self.page(Self.coarse + "\n" + Self.fine, unit: 0.24)
        #expect(Self.kinds(page.fittedDrawing()) == (2, 0, 0))
    }

    @Test("with the option off the read is that of 0.18.1: an ARC short of the turn")
    func optionOff() throws {
        let page = try Self.page(Self.coarse, unit: 0.24)
        let fitted = page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))
        #expect(Self.kinds(fitted) == (0, 1, 0))
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .arc)
        #expect(fit.sweepDeg > 355 && fit.sweepDeg < 356)
    }

    @Test("on a page that shows no grid the rule does nothing")
    func noGrid() throws {
        // The same stroke, with each of the page's lines its own few hundredths of a point off
        // any step.
        let page = try Self.page(Self.coarse, unit: 0.24, offset: 0.0173)
        #expect(PageGrid.step(of: page.paths, scale: 25.4 / 72) == 0)
        #expect(Self.untouched(page))
    }

    @Test("too few pen positions show no grid, and the rule does nothing")
    func fewPositions() throws {
        // Fifteen lines and the circle's start are 31 positions, all on the grid: one short.
        let few = try FittedDrawingTests.page(
            "0.24 w\n" + Self.lines(unit: 0.24, count: 15) + "\n" + Self.coarse)
        #expect(PageGrid.step(of: few.paths, scale: 25.4 / 72) == 0)
        #expect(Self.untouched(few))
        let enough = try FittedDrawingTests.page(
            "0.24 w\n" + Self.lines(unit: 0.24, count: 16) + "\n" + Self.coarse)
        #expect(abs(PageGrid.step(of: enough.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        #expect(Self.kinds(enough.fittedDrawing()) == (1, 0, 0))
        #expect(!Self.untouched(enough))
    }

    @Test("one position half a step off the grid halves the step, and the rule does nothing")
    func strayPosition() throws {
        // A line that starts 0.12 point off a grid of 0.24: every position is on 0.12, which
        // is then the page's grid, and the driver's gap of 0.12 point is a whole step of it.
        let page = try Self.page(Self.coarse + "\n100.92 100.08 m 120 130.08 l S", unit: 0.24)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - 0.12) < 1e-9)
        #expect(Self.untouched(page))
    }

    @Test("a ring whose opening is under half a step on each axis and over it across is untouched")
    func diagonalGap() throws {
        // The end is 0.45 of a step from the start on each axis, 0.64 across, on a circle of
        // ten steps: the sweep lacking is what the gap subtends, 3.6 degrees.
        let unit = 0.24
        let start = CGPoint(x: 314.4, y: 432.24)
        let end = CGPoint(x: start.x - 0.45 * unit, y: start.y - 0.45 * unit)
        let page = try Self.page(Self.ring(from: start, to: end, radius: 10 * unit), unit: unit)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - unit) < 1e-9)
        #expect(Self.untouched(page))
        // The same ring with the end 0.45 of a step along one axis is the driver's kind.
        let along = CGPoint(x: start.x, y: start.y - 0.45 * unit)
        let near = try Self.page(Self.ring(from: start, to: along, radius: 10 * unit), unit: unit)
        #expect(Self.kinds(near.fittedDrawing()) == (1, 0, 0))
    }

    @Test("a tiny arc that lacks 45 degrees with its ends under half a step apart is untouched")
    func tinyArc() throws {
        // Radius 0.15 point (0.053 mm): the chord of 45 degrees is 0.115 point, under the
        // 0.122 of half a step, and the sweep lacking is just what it subtends.
        let unit = 0.24
        let radius = 0.15
        let start = CGPoint(x: 314.4, y: 432.24)
        let chord = 2 * radius * sin(22.5 * Double.pi / 180)
        let end = CGPoint(x: start.x, y: start.y - chord)
        let page = try Self.page(Self.ring(from: start, to: end, radius: radius), unit: unit)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - unit) < 1e-9)
        #expect(Self.untouched(page))
    }

    @Test("the grid is the step of the pen positions, whatever the points of the curves")
    func gridOfThePage() throws {
        for unit in [0.24, 0.12, 0.06] {
            let page = try Self.page(Self.coarse, unit: unit)
            #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - unit) < 1e-9)
        }
        // A step too coarse to be a device's: round numbers.
        let round = try FittedDrawingTests.page("0.24 w\n" + Self.lines(unit: 0.48))
        #expect(PageGrid.step(of: round.paths, scale: 25.4 / 72) == 0)
        // One position off the grid, and the page has none.
        let off = try FittedDrawingTests.page(
            "0.24 w\n" + Self.lines(unit: 0.24) + "\n100.003 100.08 m 120 130.08 l S")
        #expect(PageGrid.step(of: off.paths, scale: 25.4 / 72) == 0)
        // A filled path is not asked.
        let filled = try FittedDrawingTests.page(
            "0.24 w\n" + Self.lines(unit: 0.24) + "\n100.003 100.08 m 120 130.08 l 90 90 l f")
        #expect(abs(PageGrid.step(of: filled.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
    }

    @Test(
        "a ring with a gap of one unit or more on the page's grid stays an ARC",
        arguments: [1.0, 1.5, 2, 3, 5], [3.0, 10, 40])
    func ring(gap: Double, across: Double) throws {
        let unit = 0.24
        let stroke = Self.ring(
            from: CGPoint(x: 314.4, y: 432.24), across: across, gap: gap, unit: unit)
        let page = try Self.page(stroke, unit: unit)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - unit) < 1e-9)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted) == (0, 1, 0))
        let fit = try #require(fitted.fits.first)
        let lacking = 2 * atan2(gap / 2, across) * 180 / .pi
        #expect(abs(fit.sweepDeg - (360 - lacking)) < 0.5)
    }

    @Test("a short arc between two points half a unit apart stays an ARC")
    func shortArc() throws {
        // One curve of 28 degrees at 0.085 mm, from a point of the grid: its chord is 0.041 mm,
        // under half a unit of 0.24 point on each axis.
        let unit = 0.24
        let radius = 0.085 * 72 / 25.4
        let sweep = 28 * Double.pi / 180
        let start = CGPoint(x: 314.4, y: 432.24)
        let centre = CGPoint(x: start.x - radius, y: start.y)
        let handle = 4.0 / 3.0 * tan(sweep / 4) * radius
        let end = CGPoint(x: centre.x + radius * cos(sweep), y: centre.y + radius * sin(sweep))
        let two = CGPoint(x: end.x + handle * sin(sweep), y: end.y - handle * cos(sweep))
        let stroke = String(
            format: "%.2f %.2f m %.4f %.4f %.4f %.4f %.4f %.4f c S", start.x, start.y, start.x,
            start.y + handle, two.x, two.y, end.x, end.y)
        #expect(abs(start.x - end.x) < 0.51 * unit && abs(start.y - end.y) < 0.51 * unit)
        let page = try Self.page(stroke, unit: unit)
        let fitted = page.fittedDrawing()
        #expect(Self.kinds(fitted) == (0, 1, 0))
        let fit = try #require(fitted.fits.first)
        #expect(abs(fit.sweepDeg - 28) < 1)
    }

    @Test("a stroke that draws a spur of curves after the circle's is left an ARC")
    func somethingBesides() throws {
        // The driver's stroke, then a straight curve out along the x axis and one back to
        // where the circle's curves ended: the subpath still ends half a unit from its
        // start, and the arc is not all of it.
        let spur = """
            316.64 432.12 317.44 432.12 318.24 432.12 c
            317.44 432.12 316.64 432.12 315.84 432.12 c
            S
            """
        let stroke = Self.coarse.replacingOccurrences(of: "\nS", with: "\n" + spur)
        let page = try Self.page(stroke, unit: 0.24)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        let fitted = page.fittedDrawing()
        let found = Self.kinds(fitted)
        #expect(found.circles == 0 && found.arcs == 1 && found.others >= 1)
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .arc && fit.segments == 4)
    }

    @Test("a circle that ends where it starts is a CIRCLE with the option on or off")
    func closedAlready() throws {
        let stroke = Self.coarse.replacingOccurrences(
            of: "315.84 432.24 m", with: "315.84 432.12 m")
        // The start is now on the half unit, so the lines alone show the grid.
        for on in [true, false] {
            let page = try Self.page(stroke, unit: 0.12)
            let fitted = page.fittedDrawing(PDF.ArcFitting(gridGapCircles: on))
            #expect(Self.kinds(fitted) == (1, 0, 0))
        }
    }

    @Test(
        "the 109 whole turns of a PDFWriter sheet at 300 to the inch are CIRCLEs",
        .enabled(if: CorpusTests.exists("tecs-pairs/dd16.pdf")))
    func aSheetOfTheDriver() throws {
        let page = try #require(
            try PDF.read(contentsOf: CorpusTests.file("tecs-pairs/dd16.pdf"), maximumPages: 1)
                .pages.first)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        let before = page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))
        let after = page.fittedDrawing()
        #expect(before.fits.count { $0.shape == .circle } == 0)
        // The sheet also has 127 circles of one unit, which the option reads from where
        // their strokes end (issue 139): each was an arc of two curves and a spline.
        let unit: Double = 0.24 * 25.4 / 72
        #expect(after.fits.count { $0.shape == .circle && $0.radius > unit } == 109)
        #expect(after.fits.count { $0.shape == .circle && $0.radius <= unit } == 127)
        #expect(after.fits.count == before.fits.count)
        #expect(after.drawing.entities.count == before.drawing.entities.count - 127)
        #expect(after.drawing.counts.spline == before.drawing.counts.spline - 127)
        func named(_ fitted: PDF.FittedDrawing) -> [String: PDF.ArcFit] {
            var out: [String: PDF.ArcFit] = [:]
            for fit in fitted.fits {
                out[fitted.drawing.identity(ofEntityAt: fit.entityIndex).locator] = fit
            }
            return out
        }
        let earlier = named(before)
        let later = named(after)
        #expect(earlier.count == before.fits.count && later.count == after.fits.count)
        var whole = 0
        var small = 0
        for (name, now) in later {
            guard let was = earlier[name] else {
                Issue.record("\(name) is a fit only with the option on")
                continue
            }
            if now.shape == .circle, now.radius <= unit {
                // The circle of one unit: half a unit in radius, where the arc of two of
                // its curves was wider.
                #expect(was.shape == .arc && was.segments == 2 && now.segments == 4)
                #expect(abs(now.radius - unit / 2) < 0.0001)
                #expect(was.radius > now.radius)
                small += 1
                continue
            }
            // Each of the rest is the arc it was, but for its kind and its place among
            // the entities.
            var same = now
            (same.shape, same.startDeg, same.endDeg) = (was.shape, was.startDeg, was.endDeg)
            same.entityIndex = was.entityIndex
            #expect(same == was)
            if now.shape == .circle {
                #expect(was.shape == .arc && was.segments == 4)
                whole += 1
            }
        }
        #expect(whole == 109 && small == 127)
    }
}
