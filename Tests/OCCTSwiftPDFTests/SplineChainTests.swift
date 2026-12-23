import Foundation
import Testing

@testable import OCCTSwiftPDF

/// `ArcFitting.splineChains`, `chainCircles` and `coordinateNoise`: what the reading of curves adds
/// to `fittedDrawing` (on by default), and that turning it off leaves the drawing as it was.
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

    @Test("typed recovery is the default")
    func defaults() {
        let options = PDF.ArcFitting()
        #expect(options.splineChains && options.chainCircles && options.ellipses)
        #expect(options.coordinateNoise == nil)
    }

    @Test("with the options off, the drawing is what drawing() has and nothing is reported")
    func optionsOff() throws {
        let ellipse = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 54)
        let circle = ArcShapes.bezierArc(centre: P(400, 400), radius: 60, curves: 4)
        let flat = ArcShapes.flattened(
            centre: P(100, 500), radius: 50, from: 0, sweep: 120, segments: 12)
        let content =
            FittedDrawingTests.operators(ellipse) + " S "
            + FittedDrawingTests.operators(circle) + " S "
            + FittedDrawingTests.operators(flat) + " S"
        let page = try FittedDrawingTests.page(content)
        let off = PDF.ArcFitting(splineChains: false, chainCircles: false, ellipses: false)
        let plain = page.fittedDrawing(off)
        #expect(plain.chains.isEmpty && plain.ellipses.isEmpty)
        #expect(plain.fits.count == 2)
        #expect(plain.drawing.counts.spline == 4 && plain.drawing.counts.ellipse == 0)
        // The noise changes no entity, only what the fits report.
        let noisy = page.fittedDrawing(
            PDF.ArcFitting(coordinateNoise: 0.01, splineChains: false, ellipses: false))
        #expect(
            FittedDrawingTests.described(noisy.drawing)
                == FittedDrawingTests.described(plain.drawing))
        #expect(noisy.chains.isEmpty)
        #expect(noisy.fits.count == plain.fits.count)
        for (a, b) in zip(noisy.fits, plain.fits) {
            var stripped = a
            stripped.radiusSigma = b.radiusSigma
            #expect(stripped == b)
        }
        // With the defaults the ellipse is one entity, the circle and the arc are as they were.
        let typed = page.fittedDrawing()
        #expect(typed.drawing.counts.ellipse == 1 && typed.drawing.counts.spline == 0)
        #expect(typed.fits.count == 2)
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

    @Test("a wave of four curves is one spline of thirteen less three control points")
    func waveChain() throws {
        let wave = ArcShapes.waveCurves(
            origin: Self.centre, wavelength: 200, amplitude: 40, count: 4)
        let page = try FittedDrawingTests.page(FittedDrawingTests.operators(wave) + " S")
        let before = page.drawing()
        #expect(before.counts.spline == 4)
        let after = page.fittedDrawing()
        #expect(after.drawing.counts.spline == 1)
        #expect(after.drawing.entities.count == 1)
        #expect(after.chains.count == 1)
        #expect(after.ellipses.isEmpty && after.fits.isEmpty)
        guard let chain = after.chains.first else { return }
        #expect(chain.curves == 4 && chain.entityIndex == 0)
        // Thirteen control points as four curves, less one at each of the three smooth joints.
        #expect(chain.controlPoints == 10)
        #expect(chain.isCircular == false)
        #expect(chain.sources.count == 1)
        #expect(chain.adjustment == 0)
        #expect(after.drawing.identity(ofEntityAt: 0).id.hasSuffix(":FITTED"))
        // The spline has the knots and control points of a clamped cubic.
        let spline = try #require(Self.splines(after.drawing).first)
        #expect(spline.degree == 3)
        #expect(spline.controlPoints.count == chain.controlPoints)
        #expect(spline.knots.count == spline.controlPoints.count + 4)
        // It is the curves, not near them: every point of the four splines is on it.
        let flat = spline.flattened(tolerance: 0.0005).map { DXF.Point2($0.x, $0.y) }
        for original in Self.splines(before) {
            for p in original.flattened(tolerance: 0.01) {
                #expect(Self.distance(DXF.Point2(p.x, p.y), from: flat) < 0.002)
            }
        }
    }

    @Test("one curve is already a spline, and a line or a corner ends a chain")
    func chainEnds() throws {
        let wave = ArcShapes.waveCurves(
            origin: Self.centre, wavelength: 200, amplitude: 40, count: 4)
        // A single curve: nothing to join.
        let single = try Self.fitted([wave[0]])
        #expect(single.chains.isEmpty && single.drawing.counts.spline == 1)
        // Two curves, a line, two curves: two chains and the line between them.
        let shift = P(30, 0)
        func moved(_ e: ArcElement) -> ArcElement {
            guard case .curve(let a, let b, let c, let d) = e else { return e }
            return .curve(a + shift, b + shift, c + shift, d + shift)
        }
        let first = [wave[0], wave[1]]
        let second = [moved(wave[2]), moved(wave[3])]
        let line = ArcElement.line(wave[1].end, moved(wave[2]).start)
        let split = try Self.fitted(first + [line] + second)
        #expect(split.chains.count == 2)
        #expect(split.chains.allSatisfy { $0.curves == 2 && $0.controlPoints == 6 })
        #expect(split.drawing.counts.spline == 2 && split.drawing.counts.line == 1)
        #expect(split.chains.map(\.entityIndex) == [0, 2])
        // Two curves that meet at a corner of 40 degrees are two splines, not one.
        let bent = [wave[0], rotated(wave[1], about: wave[0].end, degrees: 40)]
        let corner = try Self.fitted(bent)
        #expect(corner.chains.isEmpty && corner.drawing.counts.spline == 2)
    }

    @Test(
        "joints smooth to within the writer's rounding are one spline, with the handles set right")
    func roundedJoints() throws {
        // A wave with every point on the 0.1 point grid of Acrobat PDFWriter: the tangents at the
        // joints are off by what the rounding does.
        let wave = ArcShapes.waveCurves(
            origin: Self.centre, wavelength: 200, amplitude: 40, count: 4)
        func stored(_ p: P) -> P { P((p.x * 10).rounded() / 10, (p.y * 10).rounded() / 10) }
        let rounded: [ArcElement] = wave.compactMap {
            guard case .curve(let a, let b, let c, let d) = $0 else { return nil }
            return .curve(stored(a), stored(b), stored(c), stored(d))
        }
        let fitted = try Self.fitted(rounded)
        #expect(fitted.chains.count == 1 && fitted.drawing.counts.spline == 1)
        guard let chain = fitted.chains.first else { return }
        #expect(chain.curves == 4 && chain.controlPoints == 10)
        // Moved by no more than the rounding: a few hundredths of a millimetre.
        #expect(chain.adjustment >= 0 && chain.adjustment < 0.06)
    }

    private func rotated(_ element: ArcElement, about pivot: P, degrees: Double) -> ArcElement {
        guard case .curve(let a, let b, let c, let d) = element else { return element }
        let angle = degrees * .pi / 180
        func turn(_ p: P) -> P {
            let v = p - pivot
            return pivot
                + P(v.x * cos(angle) - v.y * sin(angle), v.x * sin(angle) + v.y * cos(angle))
        }
        return .curve(turn(a), turn(b), turn(c), turn(d))
    }

    @Test("a circle that arc recovery takes is an arc, and next to it a wave is a chain")
    func arcsComeFirst() throws {
        let circle = try Self.fitted(
            ArcShapes.bezierArc(centre: Self.centre, radius: 72, curves: 4), close: true)
        #expect(circle.chains.isEmpty)
        #expect(circle.drawing.counts.circle == 1 && circle.drawing.counts.spline == 0)
        let wave = ArcShapes.waveCurves(
            origin: P(500, 500), wavelength: 200, amplitude: 40, count: 4)
        let page = try FittedDrawingTests.page(
            FittedDrawingTests.operators(
                ArcShapes.bezierArc(centre: Self.centre, radius: 72, curves: 4)) + " S "
                + FittedDrawingTests.operators(wave) + " S")
        let both = page.fittedDrawing()
        #expect(both.fits.count == 1 && both.chains.count == 1)
        #expect(both.drawing.counts.circle == 1 && both.drawing.counts.spline == 1)
        guard let fit = both.fits.first, let chain = both.chains.first else { return }
        if let found = both.fit(atEntity: fit.entityIndex) { #expect(found.radius == fit.radius) }
        #expect(chain.entityIndex != fit.entityIndex)
    }

    @Test("rounded curves of a circle are an arc by the test, rounded curves of a wave are not")
    func circularChain() throws {
        // Curves, in millimetres, with every point rounded to the 0.0353 mm grid of Acrobat
        // PDFWriter (0.1 point), in 40 placements: the rounding is more than the tolerance of arc recovery for curves leaves,
        // and the test, which reads what is left over against the rounding (sigma 0.0102 mm),
        // takes the arc, with its radius, and takes none of the wave.
        func stored(_ p: P) -> P {
            P((p.x / 0.0353).rounded() * 0.0353, (p.y / 0.0353).rounded() * 0.0353)
        }
        func rounded(_ elements: [ArcElement]) -> [ArcElement] {
            elements.compactMap { element -> ArcElement? in
                guard case .curve(let a, let b, let c, let d) = element else { return nil }
                return .curve(stored(a), stored(b), stored(c), stored(d))
            }
        }
        let options = PDF.ArcFitting()
        var arcs = 0
        for index in 0..<40 {
            let shift = P(0.0173 * Double(index), 0.0291 * Double(index))
            let arc = rounded(
                ArcShapes.bezierArc(
                    centre: P(300, 300) + shift, radius: 25, from: 10, sweep: 120, curves: 3))
            if let found = CurveClassifier.circle(
                arc, range: 0..<3, sigma: 0.0102, grid: 0.0353, options)
            {
                arcs += 1
                #expect(found.test.isCircular)
                // Within four standard errors of the true radius.
                #expect(
                    abs(found.arc.circle.radius - 25) < 4 * found.test.radiusSigma)
            }
            let wave = rounded(
                ArcShapes.waveCurves(
                    origin: P(200, 200) + shift, wavelength: 200, amplitude: 40, count: 3))
            #expect(
                CurveClassifier.circle(wave, range: 0..<3, sigma: 0.0102, grid: 0.0353, options)
                    == nil)
        }
        #expect(arcs >= 36)
    }

    @Test("two curves of 20 degrees of a circle are under the floor: one spline, read as circular")
    func circularButShort() throws {
        let curves = ArcShapes.bezierArc(
            centre: Self.centre, radius: 72, from: 0, sweep: 20, curves: 2)
        let fitted = try Self.fitted(curves, PDF.ArcFitting(coordinateNoise: 0.002))
        #expect(fitted.fits.isEmpty && fitted.chains.count == 1)
        #expect(fitted.chains.first?.isCircular == true)
        #expect(fitted.chains.first?.controlPoints == 6)
    }

    @Test("curves of no length in a chain do not move the sweep of the curves after them")
    func curvesOfNoLength() throws {
        // Three curves of 40 degrees, with two curves that stay at one point after the first:
        // sixteen of the chain's points are repeats and are taken out before the sweep is read.
        let arc = ArcShapes.bezierArc(
            centre: P(300, 300), radius: 25, from: 10, sweep: 120, curves: 3)
        let at = arc[0].end
        let still: ArcElement = .curve(at, at, at, at)
        let chain = [arc[0], still, still, arc[1], arc[2]]
        let found = try #require(
            CurveClassifier.circle(
                chain, range: 0..<5, sigma: 0.0102, grid: 0.0353, PDF.ArcFitting()))
        #expect(abs(found.arc.sweep - 120 * .pi / 180) < 0.01)
        // The three real curves sweep the same, so the chain is evenly cut.
        #expect(found.arc.stepRatio < 1.2)
    }
}
