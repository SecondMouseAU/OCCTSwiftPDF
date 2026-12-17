import Foundation
import Testing

@testable import OCCTSwiftPDF

/// `ArcFitting.splineChains` and `ArcFitting.coordinateNoise`: what an opt-in reading of curves
/// adds to `fittedDrawing`, and that leaving it off leaves the drawing as it was.
@Suite("Spline chains and radius uncertainty")
struct SplineChainTests {
    typealias P = ArcShapes.P

    static let centre = P(200, 200)

    static func fitted(
        _ elements: [ArcElement], _ options: PDF.ArcFitting = PDF.ArcFitting(), close: Bool = false
    ) throws -> PDF.FittedDrawing {
        let page = try FittedDrawingTests.page(
            FittedDrawingTests.operators(elements) + (close ? " h S" : " S"))
        return page.fittedDrawing(options)
    }

    static func splines(_ drawing: DXF.Drawing) -> [DXF.Spline] {
        drawing.entities.compactMap { if case .spline(let s) = $0 { s } else { nil } }
    }

    /// The distance of `point` from the polyline through `line`.
    static func distance(_ point: DXF.Point2, from line: [DXF.Point2]) -> Double {
        var best = Double.infinity
        for (a, b) in zip(line, line.dropFirst()) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let length2 = dx * dx + dy * dy
            let t =
                length2 > 0
                ? max(0, min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / length2)) : 0
            best = min(best, hypot(point.x - a.x - t * dx, point.y - a.y - t * dy))
        }
        return best
    }

    // MARK: Left off, nothing changes

    @Test("with the options off, the drawing is what it was and nothing is reported")
    func offByDefault() throws {
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 54)
        let circle = ArcShapes.bezierArc(centre: P(400, 400), radius: 60, curves: 4)
        let flat = ArcShapes.flattened(
            centre: P(100, 500), radius: 50, from: 0, sweep: 120, segments: 12)
        let content =
            FittedDrawingTests.operators(ellipse) + " S "
            + FittedDrawingTests.operators(circle) + " S "
            + FittedDrawingTests.operators(flat) + " S"
        let page = try FittedDrawingTests.page(content)
        let plain = page.fittedDrawing()
        #expect(plain.chains.isEmpty)
        #expect(plain.fits.count == 2)
        #expect(plain.fits.allSatisfy { $0.radiusSigma == nil })
        #expect(PDF.ArcFitting().coordinateNoise == nil && !PDF.ArcFitting().splineChains)
        // Noise alone changes no entity, only what the fits report.
        let noisy = page.fittedDrawing(PDF.ArcFitting(coordinateNoise: 0.01))
        #expect(
            FittedDrawingTests.described(noisy.drawing)
                == FittedDrawingTests.described(plain.drawing))
        #expect(noisy.chains.isEmpty)
        #expect(noisy.fits.count == plain.fits.count)
        for (a, b) in zip(noisy.fits, plain.fits) {
            var stripped = a
            stripped.radiusSigma = nil
            #expect(stripped == b)
        }
    }

    // MARK: The radius's uncertainty

    @Test("a quarter of a flattened circle has a looser radius than the whole of it")
    func sigmaByArc() throws {
        let noise = 0.01
        let options = PDF.ArcFitting(coordinateNoise: noise)
        let whole = try Self.fitted(
            ArcShapes.flattened(centre: Self.centre, radius: 100, segments: 64), options,
            close: true)
        let quarter = try Self.fitted(
            ArcShapes.flattened(centre: Self.centre, radius: 100, from: 0, sweep: 90, segments: 16),
            options)
        let full = try #require(whole.fits.first?.radiusSigma)
        let part = try #require(quarter.fits.first?.radiusSigma)
        // Round a whole circle of 64 vertices the radius is known to the noise over 8.
        #expect(abs(full - noise / 8) < noise / 8 * 0.05)
        #expect(part > 5 * full)
        #expect(part.isFinite)
    }

    @Test("a circle of four curves is read from its four vertices, a single curve has none")
    func sigmaOfCurves() throws {
        let options = PDF.ArcFitting(coordinateNoise: 0.01)
        let circle = try Self.fitted(
            ArcShapes.bezierArc(centre: Self.centre, radius: 72, curves: 4), options, close: true)
        let sigma = try #require(circle.fits.first?.radiusSigma)
        // Four vertices a quarter turn apart: the noise over two.
        #expect(abs(sigma - 0.005) < 0.0005)
        // One curve of 40 degrees has two vertices, which fix no circle.
        let single = try Self.fitted(
            ArcShapes.bezierArc(centre: Self.centre, radius: 72, from: 10, sweep: 40, curves: 1),
            options)
        #expect(single.fits.count == 1)
        #expect(single.fits.first?.radiusSigma == nil)
    }

    @Test("a vertex the writer repeated is counted once")
    func sigmaWithRepeatedVertex() throws {
        let options = PDF.ArcFitting(coordinateNoise: 0.01)
        let chords = ArcShapes.flattened(
            centre: Self.centre, radius: 100, from: 0, sweep: 120, segments: 24)
        var again = chords
        again.insert(.line(chords[7].end, chords[7].end), at: 8)
        again.insert(.line(chords[15].end, chords[15].end), at: 16)
        let plain = try Self.fitted(chords, options)
        let repeated = try Self.fitted(again, options)
        let a = try #require(plain.fits.first?.radiusSigma)
        let b = try #require(repeated.fits.first?.radiusSigma)
        #expect(abs(a - b) < a * 1e-6)
    }

    @Test("noise that is no noise leaves the sigma unread")
    func noNoise() throws {
        let chords = ArcShapes.flattened(
            centre: Self.centre, radius: 100, from: 0, sweep: 120, segments: 24)
        let fitted = try Self.fitted(chords, PDF.ArcFitting(coordinateNoise: 0))
        #expect(fitted.fits.count == 1)
        #expect(fitted.fits[0].radiusSigma == nil)
    }

    // MARK: One spline for a chain of curves

    @Test("an ellipse of four curves is one spline of ten control points, that is not a circle")
    func ellipseChain() throws {
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 54)
        let page = try FittedDrawingTests.page(FittedDrawingTests.operators(ellipse) + " S")
        let before = page.fittedDrawing()
        #expect(before.drawing.counts.spline == 4 && before.chains.isEmpty)
        let options = PDF.ArcFitting(coordinateNoise: 0.002, splineChains: true)
        let after = page.fittedDrawing(options)
        #expect(after.drawing.counts.spline == 1)
        #expect(after.drawing.entities.count == 1)
        #expect(after.chains.count == 1)
        guard let chain = after.chains.first else { return }
        #expect(chain.curves == 4 && chain.entityIndex == 0)
        // Thirteen control points as four curves, less one at each of the three smooth joints.
        #expect(chain.controlPoints == 10)
        #expect(chain.isCircular == false)
        #expect(chain.curvatureVariation ?? 0 > 0.05)
        #expect(chain.sources.count == 1)
        #expect(after.drawing.identity(ofEntityAt: 0).id.hasSuffix(":FITTED"))
        // The spline has the knots and control points of a clamped cubic.
        let spline = try #require(Self.splines(after.drawing).first)
        #expect(spline.degree == 3)
        #expect(spline.controlPoints.count == chain.controlPoints)
        #expect(spline.knots.count == spline.controlPoints.count + 4)
        // It is the curves, not near them: every point of the four splines is on it.
        let flat = spline.flattened(tolerance: 0.0005).map { DXF.Point2($0.x, $0.y) }
        for original in Self.splines(before.drawing) {
            for p in original.flattened(tolerance: 0.01) {
                #expect(Self.distance(DXF.Point2(p.x, p.y), from: flat) < 0.002)
            }
        }
    }

    @Test("one curve is already a spline, and a line ends a chain")
    func chainEnds() throws {
        let options = PDF.ArcFitting(coordinateNoise: 0.002, splineChains: true)
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 54)
        // A single curve: nothing to join.
        let single = try Self.fitted([ellipse[0]], options)
        #expect(single.chains.isEmpty && single.drawing.counts.spline == 1)
        // Two curves, a line, two curves: two chains and the line between them.
        let shift = P(30, 0)
        func moved(_ e: ArcElement) -> ArcElement {
            guard case .curve(let a, let b, let c, let d) = e else { return e }
            return .curve(a + shift, b + shift, c + shift, d + shift)
        }
        let first = [ellipse[0], ellipse[1]]
        let second = [moved(ellipse[2]), moved(ellipse[3])]
        let line = ArcElement.line(ellipse[1].end, moved(ellipse[2]).start)
        let split = try Self.fitted(first + [line] + second, options)
        #expect(split.chains.count == 2)
        #expect(split.chains.allSatisfy { $0.curves == 2 && $0.controlPoints == 6 })
        #expect(split.drawing.counts.spline == 2 && split.drawing.counts.line == 1)
        #expect(split.chains.map(\.entityIndex) == [0, 2])
    }

    @Test("a circle that arc recovery takes is an arc, and next to it an ellipse is a chain")
    func arcsComeFirst() throws {
        let options = PDF.ArcFitting(coordinateNoise: 0.002, splineChains: true)
        let circle = try Self.fitted(
            ArcShapes.bezierArc(centre: Self.centre, radius: 72, curves: 4), options, close: true)
        #expect(circle.chains.isEmpty)
        #expect(circle.drawing.counts.circle == 1 && circle.drawing.counts.spline == 0)
        let ellipse = ArcShapes.ellipseCurves(centre: P(500, 500), a: 90, b: 54)
        let page = try FittedDrawingTests.page(
            FittedDrawingTests.operators(
                ArcShapes.bezierArc(centre: Self.centre, radius: 72, curves: 4)) + " S "
                + FittedDrawingTests.operators(ellipse) + " S")
        let both = page.fittedDrawing(options)
        #expect(both.fits.count == 1 && both.chains.count == 1)
        #expect(both.drawing.counts.circle == 1 && both.drawing.counts.spline == 1)
        guard let fit = both.fits.first, let chain = both.chains.first else { return }
        #expect(both.fit(atEntity: fit.entityIndex) != nil)
        #expect(chain.entityIndex != fit.entityIndex)
    }

    @Test("a chain of curves of one circle that arc recovery left is read as a circle")
    func circularChain() throws {
        // 20 degrees of curve is under what an arc of curves needs, so it stays curves; two of
        // them end to end are a chain, and the test takes it for a circle.
        let curves = ArcShapes.bezierArc(
            centre: Self.centre, radius: 72, from: 0, sweep: 20, curves: 2)
        let options = PDF.ArcFitting(coordinateNoise: 0.002, splineChains: true)
        let fitted = try Self.fitted(curves, options)
        #expect(fitted.fits.isEmpty)
        #expect(fitted.chains.count == 1)
        guard let chain = fitted.chains.first else { return }
        // They meet with one tangent: seven control points, less one.
        #expect(chain.controlPoints == 6)
        // Fewer than eight distinct sampled points would give no test; here there are 17.
        #expect(chain.isCircular == true)
        #expect(abs((chain.radius ?? 0) - 72 * 25.4 / 72) < 0.01)
    }
}
