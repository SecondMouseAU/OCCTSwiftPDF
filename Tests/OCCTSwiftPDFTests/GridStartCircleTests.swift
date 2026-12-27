import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A driver's circle in a box of one device unit is one `CIRCLE` (issue 139): its start was
/// rounded a whole radius off, and it is read from where its last curve ends.
@Suite("Grid start circle")
struct GridStartCircleTests {
    /// The stroke of `dd16.pdf` that starts `731.52 200.16 m`, as the file has it: a circle in
    /// a box of one unit of 0.24 point (300 to the inch) about (731.40, 200.04), whose last
    /// curve ends at 200.04 and whose first has the control points of a quarter from there.
    static let coarse = """
        731.52 200.16 m
        731.52 200.1062 731.4662 200.16 731.4 200.16 c
        731.3338 200.16 731.28 200.1062 731.28 200.04 c
        731.28 199.9738 731.3338 199.92 731.4 199.92 c
        731.4662 199.92 731.52 199.9738 731.52 200.04 c
        S
        """

    /// The stroke of `c10.pdf` that starts `359.28 166.68 m`, as the file has it: a circle in
    /// a box of one unit of 0.12 point (600 to the inch) about (359.22, 166.62).
    static let fine = """
        359.28 166.68 m
        359.28 166.6531 359.2531 166.68 359.22 166.68 c
        359.1869 166.68 359.16 166.6531 359.16 166.62 c
        359.16 166.5869 359.1869 166.56 359.22 166.56 c
        359.2531 166.56 359.28 166.5869 359.28 166.62 c
        S
        """

    /// Four curves round `centre`, counter-clockwise from its right, each with handles `handle`
    /// of `radius` long (0.5523 draws a circle), written to four decimals and started from
    /// `start`, as the driver starts its circles from a point of the grid.
    static func stroke(
        centre: CGPoint, radius: Double, handle: Double = 0.5523, start: CGPoint
    ) -> String {
        let x = Double(centre.x)
        let y = Double(centre.y)
        let r = radius
        let k = handle * radius
        func text(_ px: Double, _ py: Double) -> String { String(format: "%.4f %.4f", px, py) }
        var out = String(format: "%.2f %.2f m", Double(start.x), Double(start.y))
        out += "\n\(text(x + r, y + k)) \(text(x + k, y + r)) \(text(x, y + r)) c"
        out += "\n\(text(x - k, y + r)) \(text(x - r, y + k)) \(text(x - r, y)) c"
        out += "\n\(text(x - r, y - k)) \(text(x - k, y - r)) \(text(x, y - r)) c"
        out += "\n\(text(x + k, y - r)) \(text(x + r, y - k)) \(text(x + r, y)) c"
        return out + "\nS"
    }

    /// Whether the read of `page` is, entity for entity and fit for fit, the read with the
    /// option off, and has something besides lines in it that is no circle.
    static func untouched(_ page: PDF.Page) -> Bool {
        let on = page.fittedDrawing()
        let off = page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))
        let kinds = GridGapCircleTests.kinds(on)
        return on.fits == off.fits && kinds.circles == 0 && kinds.arcs + kinds.others > 0
            && String(describing: on.drawing.entities) == String(describing: off.drawing.entities)
    }

    /// The circles of a read whose centre is within a hundredth of a point of `centre`.
    static func circles(_ fitted: PDF.FittedDrawing, about centre: CGPoint) -> [PDF.ArcFit] {
        let x = Double(centre.x) * 25.4 / 72
        let y = Double(centre.y) * 25.4 / 72
        return fitted.fits.filter {
            $0.shape == .circle && hypot($0.center.x - x, $0.center.y - y) < 0.004
        }
    }

    @Test("the driver's circle of one unit at 300 to the inch is one CIRCLE of half a unit")
    func coarseCircle() throws {
        let page = try GridGapCircleTests.page(Self.coarse, unit: 0.24)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        let fitted = page.fittedDrawing()
        #expect(GridGapCircleTests.kinds(fitted) == (1, 0, 0))
        #expect(fitted.drawing.counts.circle == 1)
        #expect(fitted.drawing.counts.arc == 0)
        #expect(fitted.drawing.counts.spline == 0)
        #expect(fitted.chains.isEmpty)
        #expect(fitted.fits.count == 1)
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle)
        #expect(fit.input == .curves)
        #expect(fit.segments == 4)
        #expect(fit.sweepDeg == 360)
        #expect(fit.decidedBy == .gates)
        // Half the box of one unit, 0.0423 mm, about the centre of the box: the fit is of
        // the stroke read from its end, which is a circle to the four decimals it keeps.
        let unit: Double = 0.24 * 25.4 / 72
        #expect(abs(fit.radius - unit / 2) < 0.0001)
        #expect(abs(fit.center.x - 731.4 * 25.4 / 72) < 0.0001)
        #expect(abs(fit.center.y - 200.04 * 25.4 / 72) < 0.0001)
        #expect(fit.maxResidual < 0.0001)
        // Under the smallest radius of the options, which is not asked here: the grid is.
        #expect(fit.radius < PDF.ArcFitting().minimumRadius)
        guard case .circle(let centre, let radius, _, _) = fitted.drawing.entities[fit.entityIndex]
        else {
            Issue.record("the fit's entity is no circle")
            return
        }
        #expect(radius == fit.radius)
        #expect(centre.x == fit.center.x)
        let locator = fitted.drawing.identity(ofEntityAt: fit.entityIndex).locator
        #expect(locator == "p1:op\(fit.sources[0].operatorIndex):0:FITTED")
        #expect(fitted.curvesReplaced == 4)
    }

    @Test("the driver's circle of one unit at 600 to the inch is one CIRCLE of half a unit")
    func fineCircle() throws {
        let page = try GridGapCircleTests.page(Self.fine, unit: 0.12)
        let fitted = page.fittedDrawing()
        #expect(GridGapCircleTests.kinds(fitted) == (1, 0, 0))
        #expect(fitted.chains.isEmpty)
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle)
        #expect(fit.segments == 4)
        let unit: Double = 0.12 * 25.4 / 72
        #expect(abs(fit.radius - unit / 2) < 0.0001)
        #expect(abs(fit.center.x - 359.22 * 25.4 / 72) < 0.0001)
        #expect(abs(fit.center.y - 166.62 * 25.4 / 72) < 0.0001)
        #expect(fitted.curvesReplaced == 4)
    }

    @Test("the circle of one unit and the driver's larger circle are two CIRCLEs on one page")
    func withTheLargerCircle() throws {
        let page = try GridGapCircleTests.page(
            Self.coarse + "\n" + GridGapCircleTests.coarse, unit: 0.24)
        let fitted = page.fittedDrawing()
        #expect(GridGapCircleTests.kinds(fitted) == (2, 0, 0))
        let radii = fitted.fits.map(\.radius).sorted()
        let unit: Double = 0.24 * 25.4 / 72
        #expect(radii.count == 2)
        if radii.count == 2 {
            #expect(abs(radii[0] - unit / 2) < 0.0001)
            // The larger is the arc's own fit, the rounded start among its points.
            #expect(abs(radii[1] - 6.5 * unit) < 0.002)
        }
    }

    @Test("with the option off the stroke is the arc of two curves and the spline of 0.19.0")
    func optionOff() throws {
        let page = try GridGapCircleTests.page(Self.coarse, unit: 0.24)
        #expect(GridGapCircleTests.kinds(page.fittedDrawing()) == (1, 0, 0))
        let fitted = page.fittedDrawing(PDF.ArcFitting(gridGapCircles: false))
        #expect(GridGapCircleTests.kinds(fitted) == (0, 1, 1))
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .arc)
        #expect(fit.segments == 2)
    }

    @Test("on a page that shows no grid the stroke is left as it was read")
    func noGrid() throws {
        let gridded = try GridGapCircleTests.page(Self.coarse, unit: 0.24)
        #expect(GridGapCircleTests.kinds(gridded.fittedDrawing()).circles == 1)
        // The same stroke, with each of the page's lines its own few hundredths of a point
        // off any step.
        let page = try GridGapCircleTests.page(Self.coarse, unit: 0.24, offset: 0.0173)
        #expect(PageGrid.step(of: page.paths, scale: 25.4 / 72) == 0)
        #expect(Self.untouched(page))
    }

    @Test("a square with rounded sides in the same box is left as it was read")
    func roundedSides() throws {
        // Handles of 0.62 of the half width, where a circle's are 0.5523: the shape is 3.5 per
        // cent of its radius from its circle, 0.0015 mm. The circle beside it is read.
        let centre = CGPoint(x: 731.4, y: 200.04)
        let start = CGPoint(x: 731.52, y: 200.16)
        let beside = CGPoint(x: 741.48, y: 200.04)
        let page = try GridGapCircleTests.page(
            Self.stroke(centre: centre, radius: 0.12, handle: 0.62, start: start) + "\n"
                + Self.stroke(
                    centre: beside, radius: 0.12, start: CGPoint(x: 741.6, y: 200.16)),
            unit: 0.24)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        let fitted = page.fittedDrawing()
        #expect(Self.circles(fitted, about: beside).count == 1)
        #expect(Self.circles(fitted, about: centre).isEmpty)
        #expect(fitted.fits.filter { $0.shape == .circle }.count == 1)
        let alone = try GridGapCircleTests.page(
            Self.stroke(centre: centre, radius: 0.12, handle: 0.62, start: start), unit: 0.24)
        #expect(Self.untouched(alone))
    }

    @Test("a circle in a box of one and a half units is left as it was read")
    func boxOfNoWholeSteps() throws {
        // A radius of 0.18 point about (731.34, 200.04): its right end is at 731.52, and the
        // start half a unit above it, as the driver's is. The box is 1.5 units across. The
        // circle of two units beside it, started the same way, is read.
        let centre = CGPoint(x: 731.34, y: 200.04)
        let beside = CGPoint(x: 741.36, y: 200.04)
        let page = try GridGapCircleTests.page(
            Self.stroke(centre: centre, radius: 0.18, start: CGPoint(x: 731.52, y: 200.16))
                + "\n"
                + Self.stroke(
                    centre: beside, radius: 0.24, start: CGPoint(x: 741.6, y: 200.16)),
            unit: 0.24)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        let fitted = page.fittedDrawing()
        let found = Self.circles(fitted, about: beside)
        #expect(found.count == 1)
        if let fit = found.first {
            #expect(abs(fit.radius - 0.24 * 25.4 / 72) < 0.0001)
        }
        #expect(Self.circles(fitted, about: centre).isEmpty)
        #expect(fitted.fits.filter { $0.shape == .circle }.count == 1)
    }

    @Test("a stroke that starts a unit and a half from where it ends is left as it was read")
    func startFarOff() throws {
        // The driver's four curves from the next point of the grid up, a unit and a half
        // above their end and not half a unit: no rounding moves a point so far. The
        // driver's own stroke beside it is read.
        let moved = Self.coarse.replacingOccurrences(
            of: "731.52 200.16 m", with: "731.52 200.40 m")
        let beside = CGPoint(x: 741.48, y: 200.04)
        let page = try GridGapCircleTests.page(
            moved + "\n"
                + Self.stroke(
                    centre: beside, radius: 0.12, start: CGPoint(x: 741.6, y: 200.16)),
            unit: 0.24)
        #expect(abs(PageGrid.step(of: page.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        let fitted = page.fittedDrawing()
        #expect(Self.circles(fitted, about: beside).count == 1)
        #expect(fitted.fits.filter { $0.shape == .circle }.count == 1)
        let alone = try GridGapCircleTests.page(moved, unit: 0.24)
        #expect(abs(PageGrid.step(of: alone.paths, scale: 25.4 / 72) - 0.24) < 1e-9)
        #expect(Self.untouched(alone))
    }

    @Test("a stroke that draws a fifth curve after the circle's is left as it was read")
    func aFifthCurve() throws {
        // The driver's stroke and a straight curve out along the x axis: five curves, so
        // the subpath is not the driver's four. The stroke of four beside it is read.
        let spur = "732.32 200.04 733.12 200.04 733.92 200.04 c\nS"
        let longer = Self.coarse.replacingOccurrences(of: "\nS", with: "\n" + spur)
        let beside = CGPoint(x: 741.48, y: 200.04)
        let page = try GridGapCircleTests.page(
            longer + "\n"
                + Self.stroke(
                    centre: beside, radius: 0.12, start: CGPoint(x: 741.6, y: 200.16)),
            unit: 0.24)
        let fitted = page.fittedDrawing()
        #expect(Self.circles(fitted, about: beside).count == 1)
        #expect(fitted.fits.filter { $0.shape == .circle }.count == 1)
        let alone = try GridGapCircleTests.page(longer, unit: 0.24)
        #expect(Self.untouched(alone))
    }

    @Test("the circle read from the end of four curves is asked whole, in whole steps")
    func theQuestion() throws {
        let page = try GridGapCircleTests.page(Self.coarse, unit: 0.24)
        let subpath = try #require(page.paths.last?.subpaths.first)
        let elements = page.elements(of: subpath)
        #expect(elements.count == 4)
        let step: Double = 0.24 * 25.4 / 72
        var options = PDF.ArcFitting()
        options.minimumRadius = 0
        let found = PDF.Page.gridStartCircle(elements, step: step, grid: 0, options)
        let circle = try #require(found)
        #expect(circle.isCircle)
        #expect(circle.curves == 4 && circle.lines == 0)
        #expect(abs(circle.circle.radius - step / 2) < 0.0001)
        // A grid of another step has no whole number of steps across the same circle.
        #expect(PDF.Page.gridStartCircle(elements, step: step / 0.75, grid: 0, options) == nil)
        // Nor has any grid a circle of under one step.
        #expect(PDF.Page.gridStartCircle(elements, step: step * 2.5, grid: 0, options) == nil)
    }
}
