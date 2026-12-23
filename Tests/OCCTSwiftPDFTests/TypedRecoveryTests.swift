import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The noise of a file's coordinates, smooth chord runs as one spline, and how small an ellipse
/// may be: the parts of typed recovery the circle, ellipse and chain suites do not reach.
@Suite("Typed recovery")
struct TypedRecoveryTests {
    typealias P = ArcShapes.P

    // MARK: Noise

    @Test("the noise is the caller's, else the subpath's grid, the page's, the producer's, a floor")
    func noiseOrder() {
        let writer = "Acrobat PDFWriter 5.0"
        let model = CoordinateNoise(
            override: nil, grids: [0.0847, 0.0847, 0.0423], producer: writer)
        // The subpath's own grid, the page's where the subpath shows none.
        #expect(model.sigma(grid: 0.0423).source == .subpathGrid)
        #expect(abs(model.sigma(grid: 0.0423).value - 0.0423 / 12.0.squareRoot()) < 1e-12)
        #expect(model.sigma(grid: 0).source == .pageGrid)
        #expect(abs(model.sigma(grid: 0).value - 0.0847 / 12.0.squareRoot()) < 1e-12)
        // No grid on the page: the writer's table, and where that has nothing, the floor.
        let producer = CoordinateNoise(override: nil, grids: [0, 0], producer: writer)
        #expect(producer.sigma(grid: 0).source == .producer)
        #expect(abs(producer.sigma(grid: 0).value - 0.0353 / 12.0.squareRoot()) < 1e-12)
        let nothing = CoordinateNoise(override: nil, grids: [], producer: "Some Writer")
        #expect(nothing.sigma(grid: 0).source == .floor)
        #expect(nothing.sigma(grid: 0).value == CoordinateNoise.floor)
        // A grid finer than a few microns is an exact writer's, not a rounding.
        #expect(nothing.sigma(grid: 0.0004).value == CoordinateNoise.floor)
        // The caller's value wins over all of it.
        let caller = CoordinateNoise(override: 0.02, grids: [0.0847], producer: writer)
        #expect(caller.sigma(grid: 0.0423).source == .caller && caller.sigma(grid: 0).value == 0.02)
        // A page whose subpaths do not share a grid has none of its own.
        let mixed = CoordinateNoise(
            override: nil, grids: [0.0847, 0.0423, 0.0211, 0.0353], producer: nil)
        #expect(mixed.sigma(grid: 0).source == .floor)
    }

    // MARK: Smooth chord runs

    /// A sine wave, `count` chords, from `origin`, in millimetres.
    static func waveChords(
        origin: P, wavelength: Double, amplitude: Double, waves: Double, count: Int
    ) -> [ArcElement] {
        func at(_ index: Int) -> P {
            let x = wavelength * waves * Double(index) / Double(count)
            return P(origin.x + x, origin.y + amplitude * sin(2 * .pi * x / wavelength))
        }
        return (0..<count).map { .line(at($0), at($0 + 1)) }
    }

    static func fitted(_ elements: [ArcElement], _ options: PDF.ArcFitting = PDF.ArcFitting())
        throws -> PDF.FittedDrawing
    {
        try FittedDrawingTests.page(FittedDrawingTests.operators(elements) + " S")
            .fittedDrawing(options)
    }

    @Test("a smooth run of many chords is one spline, within the tolerance of every vertex")
    func chordSpline() throws {
        let chords = Self.waveChords(
            origin: P(100, 400), wavelength: 120, amplitude: 25, waves: 1.5, count: 90)
        let fitted = try Self.fitted(chords)
        #expect(fitted.drawing.counts.spline == 1 && fitted.drawing.entities.count == 1)
        let chain = try #require(fitted.chains.first)
        #expect(chain.input == .lines && chain.curves == 90)
        #expect(chain.controlPoints * 3 <= 91)
        // Over its whole length it stands off the chords by no more than their sagitta: the chords
        // of this wave stand under 0.05 mm off it.
        #expect(chain.maxError < 0.05)
        // Each vertex is within that of the spline.
        let spline = try #require(SplineChainTests.splines(fitted.drawing).first)
        let flat = spline.flattened(tolerance: 0.0005).map { DXF.Point2($0.x, $0.y) }
        for element in chords {
            let p = element.end * (25.4 / 72)
            #expect(SplineChainTests.distance(DXF.Point2(p.x, p.y), from: flat) < 0.01)
        }
        // With smoothing off it is the chords.
        let off = try Self.fitted(chords, PDF.ArcFitting(smoothChords: false))
        #expect(off.chains.isEmpty && off.drawing.counts.polyline == 1)
    }

    @Test("a polyline with corners, a short run and a nearly straight run stay lines")
    func chordsStayLines() throws {
        // A zigzag of 40 segments: a corner at every vertex.
        var zigzag: [ArcElement] = []
        var at = P(100, 100)
        for index in 0..<40 {
            let next = P(at.x + 6, at.y + (index % 2 == 0 ? 8 : -8))
            zigzag.append(.line(at, next))
            at = next
        }
        #expect(try Self.fitted(zigzag).chains.isEmpty)
        // A wave of 40 chords with a corner in the middle is two runs, and each is a spline.
        let first = Self.waveChords(
            origin: P(100, 300), wavelength: 100, amplitude: 20, waves: 0.75, count: 36)
        let kinked = Self.waveChords(
            origin: P(300, 300), wavelength: 100, amplitude: 20, waves: 0.75, count: 36)
        let turned = EllipseRecoveryTests.turned(kinked, about: P(300, 300), degrees: 60)
        let moved = turned.map { element -> ArcElement in
            guard case .line(let a, let b) = element else { return element }
            let shift = first[first.count - 1].end - turned[0].start
            return .line(a + shift, b + shift)
        }
        let corner = try Self.fitted(first + moved)
        #expect(corner.chains.count == 2 && corner.chains.allSatisfy { $0.input == .lines })
        // Too few vertices, and a run that turns by under 20 degrees, are polylines.
        let few = Self.waveChords(
            origin: P(100, 200), wavelength: 100, amplitude: 20, waves: 0.75, count: 12)
        #expect(try Self.fitted(few).chains.isEmpty)
        let gentle = Self.waveChords(
            origin: P(100, 200), wavelength: 2000, amplitude: 4, waves: 0.05, count: 40)
        #expect(try Self.fitted(gentle).chains.isEmpty)
    }

    // MARK: How small an ellipse may be

    @Test("an ellipse under 100 units of the noise is not taken for one")
    func smallEllipse() throws {
        // Curves are read at the tolerance, 0.01 mm: 100 units of 1.5 times 0.01 over 3.5 is
        // 0.43 mm. An ellipse of 8 by 5 points (semi-minor 1.8 mm) is one, 2 by 1.2 (0.4 mm)
        // is not.
        let large = try Self.fitted(
            ArcShapes.ellipseCurves(centre: P(300, 300), a: 8, b: 5))
        #expect(large.ellipses.count == 1)
        let small = try Self.fitted(
            ArcShapes.ellipseCurves(centre: P(300, 300), a: 2, b: 1.2))
        #expect(small.ellipses.isEmpty)
        // The size is an option: at 10 units the small one is an ellipse.
        let lowered = try Self.fitted(
            ArcShapes.ellipseCurves(centre: P(300, 300), a: 2, b: 1.2),
            PDF.ArcFitting(minimumEllipseSize: 10))
        #expect(lowered.ellipses.count == 1)
    }

    @Test("smoothing chords does not wait for another typed reading to be on")
    func smoothChordsAlone() throws {
        let chords = Self.waveChords(
            origin: P(100, 400), wavelength: 120, amplitude: 25, waves: 1.5, count: 90)
        let only = PDF.ArcFitting(splineChains: false, chainCircles: false, ellipses: false)
        let fitted = try Self.fitted(chords, only)
        #expect(fitted.drawing.counts.spline == 1)
        // And off, it is lines, as it was.
        let off = try Self.fitted(
            chords,
            PDF.ArcFitting(
                splineChains: false, chainCircles: false, ellipses: false, smoothChords: false))
        #expect(off.drawing.counts.spline == 0)
    }

    @Test("two grids that each have half the subpaths give the finer one, whatever the order")
    func gridTie() {
        for grids in [[0.0847, 0.0423], [0.0423, 0.0847], [0.0847, 0.0423, 0.0423, 0.0847]] {
            let model = CoordinateNoise(override: nil, grids: grids, producer: nil)
            #expect(abs(model.pageGrid - 0.0423) < 1e-9)
        }
    }
}
