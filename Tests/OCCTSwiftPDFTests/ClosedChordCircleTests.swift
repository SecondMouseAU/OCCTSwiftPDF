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
            // The closing vertex is counted once, in the fit and in what it is known to.
            #expect(abs(fit.radius - 0.7959) < 0.0005)
            #expect(abs((fit.radiusSigma ?? 0) - 0.00446) < 0.0001)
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
        #expect(abs(fit.radius - 0.5517) < 0.0005)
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

    @Test("a closed stroke with a vertex four steps off its circle is not a circle")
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

    @Test("a closed oval a grid step off its best circle is told from one by its harmonics")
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
        let turn = try Self.turn(vertices)
        #expect(turn.harmonics > CircleTest.WholeTurn.limit(degrees: 6), "\(turn)")
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options) == nil)
        // The read of the page is not asked here: the search that comes after has no such
        // check, and takes an oval whose chords are all under the largest step for a circle,
        // as it did before this rule (issue 89).
        // The circles of the paired sheets are under all three limits.
        for circle in [Self.thirty, Self.twentyNine, Self.twenty] {
            let turn = try Self.turn(circle)
            #expect(turn.isRound, "\(turn)")
            #expect(turn.harmonics < CircleTest.WholeTurn.limit(degrees: 6) / 2, "\(turn)")
        }
    }

    /// What the whole turn of `vertices`, a closed stroke in grid steps, says of its circle.
    static func turn(_ vertices: [(Int, Int)]) throws -> CircleTest.WholeTurn {
        let (elements, grid) = Self.elements(vertices)
        let once = elements.filter { !$0.isPoint }.map(\.start)
        let circle = try #require(Circle.fitting(once))
        return try #require(
            CircleTest.WholeTurn.of(once, about: circle, sigma: grid / 12.0.squareRoot()))
    }

    @Test("a harmonic of an exact circle is nothing, and of an ellipse what its axes say")
    func harmonics() throws {
        let centre = P(3, 4)
        let circle = Circle(centre: centre, radius: 2)
        func read(_ points: [P]) -> (residuals: [Double], angles: [Double]) {
            (
                points.map { circle.deviation(of: $0) },
                points.map { atan2($0.y - centre.y, $0.x - centre.x) }
            )
        }
        let round = read((0..<24).map { ArcShapes.point(centre, 2, Double($0) * 15) })
        for order in CircleTest.WholeTurn.orders {
            #expect(
                CircleTest.WholeTurn.harmonic(order, of: round.residuals, at: round.angles) < 1e-20)
        }
        // Semi-axes of 2.05 and 1.95 are 0.05 off the circle of 2 at the cosine of twice the
        // angle: the power of the second harmonic is 24 times 0.05 squared over 2.
        let ellipse = (0..<24).map { index -> P in
            let t = Double(index) * .pi / 12
            return P(centre.x + 2.05 * cos(t), centre.y + 1.95 * sin(t))
        }
        let oval = read(ellipse)
        let second = CircleTest.WholeTurn.harmonic(2, of: oval.residuals, at: oval.angles)
        #expect(abs(second - 24 * 0.0025 / 2) < 0.02 * second)
        #expect(CircleTest.WholeTurn.harmonic(3, of: oval.residuals, at: oval.angles) < 1e-12)
        #expect(
            CircleTest.WholeTurn.harmonic(4, of: oval.residuals, at: oval.angles) < 0.01 * second)
        // At noise of 0.01 that is a chi square of 300, and the whole is no circle.
        let turn = try #require(CircleTest.WholeTurn.of(ellipse, about: circle, sigma: 0.01))
        #expect(abs(turn.harmonics - 300) < 10 && !turn.isRound && turn.points == 24)
        // Eight points leave the fourth harmonic unread.
        #expect(
            CircleTest.WholeTurn.of(Array(ellipse.prefix(8)), about: circle, sigma: 0.01) == nil)
        // The 1 per cent points, against the tabulated ones.
        for (degrees, tabulated) in [(6, 16.81), (12, 26.22), (17, 33.41), (27, 46.96)] {
            let limit = CircleTest.WholeTurn.limit(degrees: degrees)
            #expect(abs(limit - tabulated) < 0.003 * tabulated, "\(degrees): \(limit)")
        }
    }

    @Test("the whole is asked only of chords, on a coarse grid, and of enough of them")
    func asked() throws {
        let (elements, grid) = Self.elements(Self.thirty)
        let sigma = grid / 12.0.squareRoot()
        var options = PDF.ArcFitting()
        let found = try #require(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options))
        // The vertex written twice is in the range and is no chord.
        #expect(elements.count == 31 && found.arc.range == 0..<31)
        #expect(found.arc.lines == 30 && found.arc.isCircle && found.test.isCircular)
        #expect(found.arc.grid == grid)
        // The closing vertex is one measurement: the test read thirty points, not thirty-one.
        #expect(found.test.points == 30)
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
        // Its thirty chords are as many as an arc must have, or it is not asked.
        options.minimumLineSegments = 30
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options) != nil)
        options.minimumLineSegments = 31
        #expect(
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options) == nil)
    }

    @Test("a closed stroke whose arc is joined to one in another stroke is left as it was read")
    func joined() throws {
        // The tolerances take eight chords of the thirty as an arc ten steps in radius. A
        // second stroke carries that arc on round its circle from where it ends, and the two
        // are joined: the arc is no longer the closed stroke's alone, so the whole is not
        // asked and the stroke stays the pieces it was.
        let second: [(Int, Int)] = [
            (-12, -9), (-10, -9), (-8, -9), (-6, -9), (-4, -8), (-3, -7), (-1, -6), (0, -4),
            (1, -3),
        ]
        let content = LeastChordsTests.path(Self.thirty) + " " + LeastChordsTests.path(second)
        let fitted = try FittedDrawingTests.page(content).fittedDrawing()
        let across = try #require(fitted.fits.first { $0.sources.count == 2 })
        #expect(across.shape == .arc && across.segments == 16 && across.decidedBy == .gates)
        #expect(!fitted.fits.contains { $0.shape == .circle })
        // Alone, the closed stroke passes: it is the join that holds the rule off.
        let (elements, grid) = Self.elements(Self.thirty)
        #expect(
            CurveClassifier.closedChordCircle(
                elements, sigma: grid / 12.0.squareRoot(), grid: grid, PDF.ArcFitting()) != nil)
        // And with the second stroke a step away from the arc's end, so that nothing joins,
        // the closed stroke is a circle again.
        let apart = second.map { ($0.0 + 40, $0.1) }
        let other = try FittedDrawingTests.page(
            LeastChordsTests.path(Self.thirty) + " " + LeastChordsTests.path(apart)
        ).fittedDrawing()
        #expect(other.fits.contains { $0.shape == .circle && $0.segments == 30 })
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
