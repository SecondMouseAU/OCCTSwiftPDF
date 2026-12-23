import Foundation
import Testing

@testable import OCCTSwiftPDF

/// `fittedDrawing()` and ellipses: a full ellipse or an elliptical arc, drawn as curves or as
/// chords, is one `ELLIPSE`; a circle, a nearly round ellipse and a curve that is no ellipse are
/// not.
@Suite("Ellipse recovery")
struct EllipseRecoveryTests {
    typealias P = ArcShapes.P

    static let centre = P(300, 300)
    static let toMillimetres = 25.4 / 72

    /// `elements` turned `degrees` about `pivot`.
    static func turned(_ elements: [ArcElement], about pivot: P, degrees: Double) -> [ArcElement] {
        let angle = degrees * .pi / 180
        func turn(_ p: P) -> P {
            let v = p - pivot
            return pivot
                + P(v.x * cos(angle) - v.y * sin(angle), v.x * sin(angle) + v.y * cos(angle))
        }
        return elements.map {
            switch $0 {
            case .line(let a, let b): .line(turn(a), turn(b))
            case .curve(let a, let b, let c, let d): .curve(turn(a), turn(b), turn(c), turn(d))
            }
        }
    }

    static func fitted(
        _ elements: [ArcElement], _ options: PDF.ArcFitting = PDF.ArcFitting(), close: Bool = false
    ) throws -> PDF.FittedDrawing {
        try FittedDrawingTests.page(
            FittedDrawingTests.operators(elements) + (close ? " h S" : " S")
        ).fittedDrawing(options)
    }

    static func ellipses(_ drawing: DXF.Drawing) -> [DXF.Entity] {
        drawing.entities.filter { if case .ellipse = $0 { true } else { false } }
    }

    @Test("an ellipse of four curves is one ELLIPSE with the axes and the whole parameter range")
    func curvesEllipse() throws {
        let curves = ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 54)
        let fitted = try Self.fitted(curves)
        #expect(fitted.drawing.entities.count == 1 && fitted.fits.isEmpty)
        let fit = try #require(fitted.ellipses.first)
        #expect(fit.shape == .ellipse && fit.input == .curves && fit.entityIndex == 0)
        #expect(abs(fit.semiMajor - 90 * Self.toMillimetres) < 0.01)
        #expect(abs(fit.ratio - 0.6) < 0.001)
        #expect(abs(fit.center.x - Self.centre.x * Self.toMillimetres) < 0.01)
        #expect(abs(fit.center.y - Self.centre.y * Self.toMillimetres) < 0.01)
        #expect(fit.startParameter == 0 && abs(fit.endParameter - 2 * .pi) < 1e-9)
        #expect(fit.segments == 4 && fit.sources.count == 1)
        guard
            case .ellipse(let centre, let axis, let ratio, let start, let end, _, _) =
                fitted.drawing.entities[0]
        else {
            Issue.record("not an ellipse")
            return
        }
        #expect(centre.x == fit.center.x && centre.y == fit.center.y)
        // The major axis points along x, as a vector from the centre.
        #expect(abs(axis.x - fit.semiMajor) < 0.001 && abs(axis.y) < 0.001)
        #expect(ratio == fit.ratio && start == fit.startParameter && end == fit.endParameter)
        #expect(fitted.drawing.identity(ofEntityAt: 0).id.hasSuffix(":FITTED"))
        #expect(fitted.curvesReplaced == 4 && fitted.drawing.counts.ellipse == 1)
        #expect(fitted.ellipse(atEntity: 0)?.semiMajor == fit.semiMajor)
        #expect(fitted.ellipse(atEntity: 1) == nil)
    }

    @Test("an ellipse of chords at 30 degrees is one ELLIPSE with its axis at 30 degrees")
    func chordsEllipse() throws {
        let chords = ArcShapes.ellipse(centre: Self.centre, a: 80, b: 40, segments: 96)
        let turned = Self.turned(chords, about: Self.centre, degrees: 30)
        let fitted = try Self.fitted(turned, close: true)
        let fit = try #require(fitted.ellipses.first)
        #expect(fitted.ellipses.count == 1 && fitted.drawing.entities.count == 1)
        #expect(fit.shape == .ellipse && fit.input == .lines && fitted.linesReplaced == 96)
        #expect(abs(fit.semiMajor - 80 * Self.toMillimetres) < 0.01)
        #expect(abs(fit.ratio - 0.5) < 0.001)
        let angle = atan2(fit.majorAxis.y, fit.majorAxis.x) * 180 / .pi
        #expect(abs(angle - 30) < 0.1)
    }

    @Test("an arc of an ellipse is counterclockwise from its start parameter, whichever way drawn")
    func ellipticalArc() throws {
        let counter = ArcShapes.ellipse(
            centre: Self.centre, a: 80, b: 40, from: 100, sweep: 200, segments: 60)
        let forward = try Self.fitted(counter)
        let fit = try #require(forward.ellipses.first)
        #expect(fit.shape == .arc && forward.ellipses.count == 1)
        #expect(abs(fit.startParameter - 100 * .pi / 180) < 0.01)
        #expect(abs(fit.endParameter - 300 * .pi / 180) < 0.01)
        #expect(abs(fit.sweep - 200 * .pi / 180) < 0.02)
        // The same arc drawn the other way is the same entity.
        let reversed = counter.reversed().map { element -> ArcElement in
            guard case .line(let a, let b) = element else { return element }
            return .line(b, a)
        }
        let back = try #require(try Self.fitted(reversed).ellipses.first)
        #expect(abs(back.startParameter - fit.startParameter) < 0.01)
        #expect(abs(back.endParameter - fit.endParameter) < 0.01)
        // A point of the entity at its start parameter is where the first chord starts.
        let start = fit.point(atParameter: fit.startParameter)
        #expect(abs(start.x - counter[0].start.x * Self.toMillimetres) < 0.01)
        #expect(abs(start.y - counter[0].start.y * Self.toMillimetres) < 0.01)
        // An arc across the major axis ends below where it starts, as a DXF has it.
        let across = ArcShapes.ellipse(
            centre: Self.centre, a: 80, b: 40, from: 300, sweep: 120, segments: 40)
        let crossing = try #require(try Self.fitted(across).ellipses.first)
        #expect(crossing.endParameter < crossing.startParameter)
        #expect(abs(crossing.sweep - 120 * .pi / 180) < 0.02)
    }

    @Test("a circle is never an ellipse, and a nearly round ellipse stays what arc recovery made")
    func notEllipses() throws {
        let circle = try Self.fitted(
            ArcShapes.flattened(centre: Self.centre, radius: 60, segments: 72), close: true)
        #expect(circle.ellipses.isEmpty && circle.fits.count == 1)
        let curves = try Self.fitted(
            ArcShapes.bezierArc(centre: Self.centre, radius: 60, curves: 4), close: true)
        #expect(curves.ellipses.isEmpty && curves.fits.count == 1)
        // Ratio 0.99: more round than the limit, taken by no ellipse.
        let round = try Self.fitted(
            ArcShapes.ellipse(centre: Self.centre, a: 100, b: 99, segments: 96), close: true)
        #expect(round.ellipses.isEmpty)
        // A short arc of an ellipse does not fix its shape.
        let short = try Self.fitted(
            ArcShapes.ellipse(
                centre: Self.centre, a: 80, b: 40, from: 20, sweep: 60, segments: 20))
        #expect(short.ellipses.isEmpty)
        // A wave is no ellipse, and neither is a polygon.
        let wave = try Self.fitted(
            ArcShapes.waveCurves(origin: Self.centre, wavelength: 200, amplitude: 40, count: 6))
        #expect(wave.ellipses.isEmpty && wave.drawing.counts.spline == 1)
        let polygon = try Self.fitted(
            ArcShapes.polygon(centre: Self.centre, radius: 60, sides: 16), close: true)
        #expect(polygon.ellipses.isEmpty)
    }

    @Test("with ellipses off, the curves are a spline and the chords stay as they were")
    func ellipsesOff() throws {
        let off = PDF.ArcFitting(ellipses: false)
        let curves = try Self.fitted(
            ArcShapes.ellipseCurves(centre: Self.centre, a: 90, b: 54), off)
        #expect(curves.ellipses.isEmpty && curves.drawing.counts.ellipse == 0)
        #expect(curves.drawing.counts.spline == 1)
        let elements = ArcShapes.ellipse(centre: Self.centre, a: 80, b: 40, segments: 96)
        let chords = try Self.fitted(
            elements, PDF.ArcFitting(ellipses: false, smoothChords: false), close: true)
        #expect(chords.ellipses.isEmpty && chords.drawing.counts.ellipse == 0)
        #expect(chords.drawing.counts.polyline == 1)
        // With the chords smoothed they are one spline instead.
        let smooth = try Self.fitted(elements, off, close: true)
        #expect(smooth.ellipses.isEmpty && smooth.drawing.counts.spline == 1)
        #expect(smooth.chains.first?.input == .lines)
    }

    @Test("the writer's rounding does not make an ellipse of a circle, and an ellipse survives it")
    func rounded() throws {
        // Every point rounded to the 0.1 point grid, many placements.
        func stored(_ p: P) -> P { P((p.x * 10).rounded() / 10, (p.y * 10).rounded() / 10) }
        func rounded(_ elements: [ArcElement]) -> [ArcElement] {
            elements.map {
                guard case .line(let a, let b) = $0 else { return $0 }
                return .line(stored(a), stored(b))
            }
        }
        var circles = 0
        var ellipses = 0
        for index in 0..<30 {
            let shift = P(0.0173 * Double(index), 0.0291 * Double(index))
            let circle = rounded(
                ArcShapes.flattened(centre: Self.centre + shift, radius: 40, segments: 90))
            circles += try Self.fitted(circle, close: true).ellipses.count
            let ellipse = rounded(
                ArcShapes.ellipse(centre: Self.centre + shift, a: 60, b: 40, segments: 90))
            ellipses += try Self.fitted(ellipse, close: true).ellipses.count
        }
        #expect(circles == 0)
        #expect(ellipses >= 29)
    }

    @Test("a stretch of one repeated point is no ellipse, whatever the point count option says")
    func repeatedPoint() {
        let point = P(10, 10)
        #expect(
            EllipseTest.run(
                points: [point, point, point], curves: false, sigma: 0.01,
                PDF.ArcFitting(minimumEllipsePoints: 1)) == nil)
    }
}
