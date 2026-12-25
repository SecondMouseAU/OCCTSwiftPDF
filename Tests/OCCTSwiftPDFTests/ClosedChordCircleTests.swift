import CoreGraphics
import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A subpath of chords that closes on itself is put to the test whole, before the tolerances'
/// arcs cut it (issues 80 and 74): a circle under ten grid steps in radius is one `CIRCLE`.
@Suite("Closed chord circle")
struct ClosedChordCircleTests {
    typealias P = ArcShapes.P

    /// The thirty chords of `h15b.pdf` `p1:op10459`, in steps of the 300 dpi grid.
    static let thirty = LongerArcTests.Shape.circle.vertices
    /// The twenty-nine of `2120.pdf` `p1:op36294`.
    static let twentyNine = LongerArcTests.Shape.displaced.vertices

    /// The twenty of `2120.pdf` `p1:op25968`, six and a half steps in radius, with the first
    /// vertex and the last written twice.
    static let twenty: [(Int, Int)] = [
        (0, 0), (0, 0), (0, 2), (-1, 4), (-2, 6), (-4, 6), (-6, 7), (-8, 7), (-10, 6), (-11, 4),
        (-12, 3), (-13, 1), (-12, -1), (-12, -3), (-10, -5), (-9, -6), (-7, -6), (-5, -6),
        (-3, -5), (-1, -4), (0, -2), (0, 0), (0, 0),
    ]

    static func page(_ vertices: [(Int, Int)]) throws -> PDF.Page {
        try FittedDrawingTests.page(LeastChordsTests.path(vertices))
    }

    /// The elements of `vertices` in millimetres, on the grid of 300 to the inch.
    static func elements(_ vertices: [(Int, Int)]) -> (elements: [ArcElement], grid: Double) {
        let grid = LeastChordsTests.step * 25.4 / 72
        let points = vertices.map { P(Double($0.0) * grid, Double($0.1) * grid) }
        return (zip(points, points.dropFirst()).map { ArcElement.line($0, $1) }, grid)
    }

    @Test("thirty chords nine grid steps in radius are one circle, not three arcs")
    func thirtyChords() throws {
        let page = try Self.page(Self.thirty)
        for least in [7, 8] {
            var options = PDF.ArcFitting()
            options.minimumLineSegments = least
            let fitted = page.fittedDrawing(options)
            #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
            #expect(fitted.fits.count == 1)
            let fit = try #require(fitted.fits.first)
            #expect(fit.shape == .circle && fit.segments == 30 && fit.decidedBy == .test)
            #expect(fitted.linesReplaced == 30)
            // 9.41 steps of 0.0847 mm: under the ten the grid's tolerance asks for.
            #expect(abs(fit.radius - 0.7969) < 0.0005)
            #expect(fit.maxResidual < 0.6 * fit.gridStep)
        }
        // The same chords in the unrecovered read are one polyline.
        #expect(RepeatedPointTests.kinds(page.drawing()) == ["POLYLINE"])
    }

    @Test("the pieces the search made of it are what the read was, and is with the rule off")
    func pieces() throws {
        // Without the test there is no circle: the tolerances take eight chords from the
        // fifteenth as an arc ten steps in radius, which is what cut the stretch.
        var options = PDF.ArcFitting()
        options.chainCircles = false
        options.minimumLineSegments = 8
        let fits = try Self.page(Self.thirty).fittedDrawing(options).fits
        #expect(fits.count == 1)
        let piece = try #require(fits.first)
        #expect(piece.shape == .arc && piece.segments == 8 && piece.decidedBy == .gates)
        #expect(piece.radius > 10 * piece.gridStep)
    }

    @Test("twenty-nine chords with the last vertex written twice are one circle")
    func twentyNineChords() throws {
        let fitted = try Self.page(Self.twentyNine).fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        #expect(fitted.fits.first?.segments == 29)
    }

    @Test("twenty chords six steps in radius are one circle, though one subtends over 24 degrees")
    func twentyChords() throws {
        let fitted = try Self.page(Self.twenty).fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        let fit = try #require(fitted.fits.first)
        #expect(fit.shape == .circle && fit.segments == 20 && fit.decidedBy == .test)
        #expect(abs(fit.radius - 0.5506) < 0.0005)
        // The rounding left a chord of more than the largest step a chord may have, which is
        // what the search stops at: the mean step is 18 degrees.
        let (elements, _) = Self.elements(Self.twenty)
        let circle = Circle(centre: P(fit.center.x, fit.center.y), radius: fit.radius)
        let origin = P(300 * 25.4 / 72, 300 * 25.4 / 72)
        let points = [elements[0].start + origin] + elements.map { $0.end + origin }
        let steps = ArcRecovery.walk(points, about: circle).steps.map { abs($0) * 180 / .pi }
        let limit = PDF.ArcFitting().maximumLineStepDeg
        #expect((steps.max() ?? 0) > limit && (steps.max() ?? 0) < 30)
    }

    @Test("a closed stroke of twelve chords is cut too coarsely to be asked whole")
    func twelveChords() throws {
        // Four steps in radius in steps of 30 degrees: the mean step is over the largest a
        // chord may have, so the whole is not asked, whatever the rounding explains.
        let vertices: [(Int, Int)] = (0...12).map {
            let t = Double($0 % 12) * .pi / 6
            return (Int((4 * cos(t)).rounded()), Int((4 * sin(t)).rounded()))
        }
        let (elements, grid) = Self.elements(vertices)
        #expect(elements.count == 12 && !elements.contains(where: \.isPoint))
        let sigma = grid / 12.0.squareRoot()
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, PDF.ArcFitting())
                == nil)
        // With the largest step set to 30 degrees the same stroke is asked, and is a circle.
        var coarse = PDF.ArcFitting()
        coarse.maximumLineStepDeg = 30
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, coarse) != nil)
        let fitted = try Self.page(vertices).fittedDrawing()
        #expect(!fitted.fits.contains { $0.shape == .circle })
    }

    @Test("the same chords left open are not a circle")
    func open() throws {
        // Without its last chord the stroke does not close: it is searched as before.
        let fitted = try Self.page(Array(Self.thirty.dropLast())).fittedDrawing()
        #expect(fitted.fits.count >= 2)
        #expect(!fitted.fits.contains { $0.shape == .circle })
    }

    @Test("a closed stroke with a vertex two steps off its circle is not a circle")
    func dented() throws {
        var vertices = Self.thirty
        // The eighth vertex, at the top of the circle, pushed in by four steps.
        #expect(vertices[8] == (-9, 10))
        vertices[8] = (-9, 6)
        let (elements, grid) = Self.elements(vertices)
        let sigma = grid / 12.0.squareRoot()
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, PDF.ArcFitting())
                == nil)
        let fitted = try Self.page(vertices).fittedDrawing()
        #expect(!fitted.fits.contains { $0.shape == .circle })
    }

    @Test("a small closed oval of chords is not a circle")
    func oval() throws {
        // Semi-axes of 12 and 8 steps in 32 chords: closed and smooth, and no circle is
        // within the test's tolerance of it.
        let vertices: [(Int, Int)] = (0...32).map {
            let t = Double($0 % 32) * 2 * .pi / 32
            return (Int((12 * cos(t)).rounded()), Int((8 * sin(t)).rounded()))
        }
        let (elements, grid) = Self.elements(vertices)
        #expect(elements.count == 32)
        let sigma = grid / 12.0.squareRoot()
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, PDF.ArcFitting())
                == nil)
        let fitted = try Self.page(vertices).fittedDrawing()
        #expect(!fitted.fits.contains { $0.shape == .circle })
    }

    @Test("a closed oval a grid step off its best circle is told from one by its second harmonic")
    func nearOval() throws {
        // Semi-axes of 6.5 and 5.5 steps in twenty chords: every vertex is within the
        // tolerance of one circle and the test takes the run, as it takes the circle of six
        // and a half steps above. Over the whole turn it is off twice round, which a circle
        // on the grid is not.
        let vertices: [(Int, Int)] = (0...20).map {
            let t = Double($0 % 20) * .pi / 10 + 0.15
            return (Int((6.5 * cos(t)).rounded()), Int((5.5 * sin(t)).rounded()))
        }
        let (elements, grid) = Self.elements(vertices)
        #expect(elements.count == 20 && !elements.contains(where: \.isPoint))
        let sigma = grid / 12.0.squareRoot()
        let options = PDF.ArcFitting()
        let wide = CurveClassifier.chordSearch(options, sigma: sigma)
        var loose = wide
        loose.maximumLineStepDeg = 45
        let whole = ArcRecovery.evaluate(elements, elements.map(\.samples), 0..<20, 0, loose)
        guard case .feasible(var arc) = whole else {
            Issue.record("the oval is not within the tolerance of a circle")
            return
        }
        arc.grid = grid
        #expect(arc.isCircle)
        #expect(CurveClassifier.chordCircle(arc, elements, sigma: sigma, grid: grid) != nil)
        let points = Array(arc.points.dropLast())
        let ovality = CircleTest.ovality(of: points, about: arc.circle, sigma: sigma)
        #expect(ovality > CircleTest.chiSquareLimit)
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options) == nil)
        // The read of the page is not asked here: the search that comes after has no such
        // check, and takes an oval whose chords are all under the largest step for a circle,
        // as it did before this rule.
        // The circles of the paired sheets are well under the limit.
        for circle in [Self.thirty, Self.twentyNine, Self.twenty] {
            let (chords, _) = Self.elements(circle)
            let found = try #require(
                CurveClassifier.closedChordCircle(chords, sigma: sigma, grid: grid, options))
            let once = Array(DistinctPoints.of(found.arc.points).points.dropLast())
            let value = CircleTest.ovality(of: once, about: found.arc.circle, sigma: sigma)
            #expect(value < CircleTest.chiSquareLimit / 2, "\(value)")
        }
    }

    @Test("the second harmonic of an exact circle is nothing, and of an ellipse what its axes say")
    func ovality() {
        let centre = P(3, 4)
        let circle = (0..<24).map { ArcShapes.point(centre, 2, Double($0) * 15) }
        let round = CircleTest.ovality(
            of: circle, about: Circle(centre: centre, radius: 2), sigma: 0.01)
        #expect(round < 1e-12)
        // Semi-axes of 2.05 and 1.95 are 0.05 off the circle of 2 at the cosine of twice the
        // angle: the sums are 24 / 2 times 0.05, so the statistic is 2 (0.6)^2 / (24 sigma^2).
        let ellipse = (0..<24).map { index -> P in
            let t = Double(index) * .pi / 12
            return P(centre.x + 2.05 * cos(t), centre.y + 1.95 * sin(t))
        }
        let oval = CircleTest.ovality(
            of: ellipse, about: Circle(centre: centre, radius: 2), sigma: 0.01)
        #expect(abs(oval - 2 * 0.36 / (24 * 0.0001)) < 0.02 * oval)
        // Too few points say nothing.
        #expect(
            CircleTest.ovality(
                of: Array(ellipse.prefix(4)), about: Circle(centre: centre, radius: 2), sigma: 0.01)
                == 0)
    }

    @Test("the whole is asked only of chords, on a coarse grid, and of eight or more")
    func asked() throws {
        let (elements, grid) = Self.elements(Self.thirty)
        let sigma = grid / 12.0.squareRoot()
        let options = PDF.ArcFitting()
        let found = try #require(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options))
        // The vertex written twice is in the range and is no chord.
        #expect(elements.count == 31 && found.arc.range == 0..<31)
        #expect(found.arc.lines == 30 && found.arc.isCircle && found.test.isCircular)
        #expect(found.arc.grid == grid)
        // On Distiller's grid of 1200 to the inch the test is not run on chords.
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid / 4, options)
                == nil)
        // With a curve in it the stroke is not one of chords.
        var mixed = elements
        if case .line(let a, let b) = elements[5] {
            mixed[5] = .curve(a, a + (b - a) / 3, a + 2 * (b - a) / 3, b)
        }
        #expect(
            CurveClassifier.closedChordCircle(mixed, sigma: sigma, grid: grid, options) == nil)
        // A closed stroke of seven chords is left to the search for short runs.
        let seven = ArcShapes.flattened(centre: P(5, 5), radius: 10 * grid, segments: 7)
        var closed = seven
        if case .line(let a, _) = seven[6] { closed[6] = .line(a, seven[0].start) }
        #expect(
            CurveClassifier.closedChordCircle(closed, sigma: sigma, grid: grid, options) == nil)
    }

    @Test("a circle the tolerances already read whole is left as they read it")
    func alreadyCircle() throws {
        // Forty chords ten steps in radius: the grid's tolerance takes all of it.
        let fitted = try FittedDrawingTests.page(RepeatedPointTests.gridCircle(doubled: true))
            .fittedDrawing()
        #expect(fitted.fits.count == 1)
        #expect(fitted.fits.first?.shape == .circle && fitted.fits.first?.decidedBy == .gates)
    }
}
