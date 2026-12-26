import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A closed stroke of fewer chords than the largest step allows (7 to 14 at the default) is
/// one circle where it carries the marks of a turn the driver cut: chords of the length a
/// driver cuts, and a first vertex written twice (issue 90).
@Suite("Few chord circle")
struct FewChordCircleTests {
    /// The seven chords of `2120.pdf` `p1:op20156`, in steps of the 300 dpi grid: the first
    /// vertex written twice, and the last, which is the first again.
    static let seven: [(Int, Int)] = [
        (0, 0), (0, 0), (-2, 1), (-4, 0), (-4, -2), (-3, -4), (-1, -4), (0, -2), (0, 0), (0, 0),
    ]
    /// The ten of `2120.pdf` `p1:op13401`.
    static let ten: [(Int, Int)] = [
        (0, 0), (0, 0), (-1, 2), (-2, 3), (-4, 3), (-6, 1), (-6, -1), (-5, -2), (-3, -3),
        (-1, -2), (0, -1), (0, 0),
    ]
    /// The fourteen of `2120.pdf` `p1:op32747`.
    static let fourteen: [(Int, Int)] = [
        (0, 0), (0, 0), (0, 2), (-2, 3), (-4, 4), (-6, 4), (-7, 3), (-9, 2), (-9, 0), (-8, -2),
        (-7, -4), (-5, -5), (-3, -5), (-2, -4), (0, -2), (0, 0),
    ]
    /// The nine of `dd12.pdf` `p1:op9744`, which the reference draws as an arc of 313
    /// degrees a third larger: the same vertices at each of the fifteen places it is drawn
    /// on four sheets, and the first written once.
    static let symbol: [(Int, Int)] = [
        (0, 0), (1, 0), (2, 1), (2, 3), (1, 4), (-1, 4), (-2, 3), (-2, 1), (-1, 0), (0, 0),
    ]

    /// Forty places on the grid, in steps, each with a turn in radians: the fractions of the
    /// golden ratio's multiples, so no two are alike and a run is the same every time.
    static let placements: [(x: Double, y: Double, turn: Double)] = (0..<40).map {
        let index = Double($0)
        return (
            (index * 0.618_033_988_75).truncatingRemainder(dividingBy: 1),
            (0.13 + index * 0.381_966_011_25).truncatingRemainder(dividingBy: 1),
            index * 0.7391
        )
    }

    /// `vertices` with the first written twice, as the driver's routine starts a turn.
    static func marked(_ vertices: [(Int, Int)]) -> [(Int, Int)] {
        vertices.prefix(1) + vertices
    }

    /// A circle of `radius` grid steps as the driver of the paired sheets cuts it, in steps
    /// of two grid steps of arc and closed by what is left, with the first vertex once.
    static func driven(
        radius: Double, at placement: (x: Double, y: Double, turn: Double)
    ) -> [(Int, Int)] {
        let vertices = SteppedCutTests.stepped(
            radius: radius, parts: .pi * radius, centre: (placement.x, placement.y),
            first: placement.turn)
        // A place the rounding put on the one before it is written once.
        var once: [(Int, Int)] = []
        for vertex in vertices {
            if let last = once.last, last == vertex { continue }
            once.append(vertex)
        }
        return once
    }

    /// A regular polygon of `sides` and circumradius `radius` grid steps, rounded to the
    /// grid and closed, with the first vertex once.
    static func polygon(
        sides: Int, radius: Double, at placement: (x: Double, y: Double, turn: Double)
    ) -> [(Int, Int)] {
        SteppedCutTests.stepped(
            radius: radius, parts: Double(sides), centre: (placement.x, placement.y),
            first: placement.turn)
    }

    /// How many of the forty placements of a shape the rule takes: as drawn, and with the
    /// first vertex written twice.
    static func taken(
        _ shape: ((x: Double, y: Double, turn: Double)) -> [(Int, Int)]
    ) -> (plain: Int, marked: Int) {
        var plain = 0
        var marked = 0
        for placement in placements {
            let vertices = shape(placement)
            if ClosedChordShapeTests.taken(vertices) { plain += 1 }
            if ClosedChordShapeTests.taken(Self.marked(vertices)) { marked += 1 }
        }
        return (plain, marked)
    }

    @Test("seven, ten and fourteen chords of the paired sheets are one circle each")
    func sheets() throws {
        // The reference has them at 0.200, 0.250 and 0.375 mm: 2.4, 3.0 and 4.4 grid steps.
        for (vertices, chords, radius) in [
            (Self.seven, 7, 0.2057), (Self.ten, 10, 0.2571), (Self.fourteen, 14, 0.3847),
        ] {
            let page = try ClosedChordCircleTests.page(vertices)
            let fitted = page.fittedDrawing()
            #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
            let fit = try #require(fitted.fits.first)
            #expect(fit.shape == .circle && fit.segments == chords && fit.decidedBy == .test)
            #expect(fitted.linesReplaced == chords)
            #expect(abs(fit.radius - radius) < 0.0002, "\(fit.radius)")
            #expect(fit.maxResidual < 0.71 * fit.gridStep)
            #expect((fit.radiusSigma ?? 0) > 0.005 && (fit.radiusSigma ?? 1) < 0.02)
            // The mean step is over the largest a chord may have, which is what kept them
            // from being asked.
            #expect(360 / Double(chords) > PDF.ArcFitting().maximumLineStepDeg)
            #expect(!RepeatedPointTests.kinds(page.drawing()).contains("CIRCLE"))
        }
    }

    @Test("without the first vertex written twice the same chords are not asked")
    func unmarked() throws {
        for vertices in [Self.seven, Self.ten, Self.fourteen] {
            // The vertex that closes the stroke written twice is not the mark.
            let once = Array(vertices.dropFirst())
            #expect(once.first.map { $0 == (0, 0) } == true && once[1] != (0, 0))
            #expect(!ClosedChordShapeTests.taken(once))
            #expect(ClosedChordShapeTests.taken(vertices))
            let fitted = try ClosedChordCircleTests.page(once).fittedDrawing()
            #expect(fitted.fits.isEmpty)
            #expect(RepeatedPointTests.kinds(fitted.drawing).contains("POLYLINE"))
        }
    }

    @Test("the nine chords the reference draws as an arc are not a circle")
    func arcSymbol() throws {
        // All that is asked of the vertices takes it: a circle cut into nine has a place
        // within 0.36 of a step of each, and its chords are 1.51 steps on that circle,
        // inside what a driver cuts. Only the first vertex, written once, says it is not a
        // turn of the driver's.
        let cut = try ClosedChordCircleTests.cut(Self.symbol)
        #expect(cut.points == 9 && cut.isRounding && cut.worst < 0.36 * cut.bound / 0.5)
        #expect(!ClosedChordShapeTests.taken(Self.symbol))
        #expect(ClosedChordShapeTests.taken(Self.marked(Self.symbol)))
        let fitted = try ClosedChordCircleTests.page(Self.symbol).fittedDrawing()
        #expect(fitted.fits.isEmpty)
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["POLYLINE"])
        // With the mark the page reads it as the circle of its nine vertices.
        let marked = try ClosedChordCircleTests.page(Self.marked(Self.symbol)).fittedDrawing()
        #expect(marked.fits.first?.shape == .circle && marked.fits.first?.segments == 9)
    }

    @Test("a circle the driver cut into 7 to 14 chords is one wherever it falls on the grid")
    func circles() throws {
        var asked = 0
        var found = 0
        var counts: Set<Int> = []
        for radius in [2.4, 2.7, 3.0, 3.3, 3.6, 4.0, 4.3] {
            for placement in Self.placements {
                let vertices = Self.driven(radius: radius, at: placement)
                counts.insert(vertices.count - 1)
                asked += 1
                // As drawn here the first vertex is written once, and it is not asked.
                #expect(!ClosedChordShapeTests.taken(vertices))
                if ClosedChordShapeTests.taken(Self.marked(vertices)) { found += 1 }
            }
        }
        #expect(counts == Set(7...14), "\(counts.sorted())")
        #expect(asked == 280 && found == 280, "\(found)")
    }

    @Test("a hexagon, an octagon and a twelve-sided polygon as a CAD draws them are no circle")
    func polygons() throws {
        // A regular polygon is a circle stepped by one angle, so the question of the cut
        // takes every one of these, at every size: it is not what tells them.
        for (sides, radii) in [
            (6, [1.9, 3.0, 10.0, 40.0]), (8, [2.6, 3.2, 6.0, 10.0, 40.0]),
            (12, [3.8, 4.5, 10.0, 20.0, 40.0]),
        ] {
            for radius in radii {
                var cuts = 0
                for placement in Self.placements {
                    let vertices = Self.polygon(sides: sides, radius: radius, at: placement)
                    #expect(vertices.count == sides + 1)
                    if try ClosedChordCircleTests.cut(vertices).isRounding { cuts += 1 }
                }
                #expect(cuts == 40, "\(sides) \(radius)")
                // Its first vertex is written once: not a turn of the driver's.
                let count = Self.taken { Self.polygon(sides: sides, radius: radius, at: $0) }
                #expect(count.plain == 0, "\(sides) \(radius)")
            }
        }
    }

    @Test("a polygon of the size of a symbol is no circle even with the driver's first vertex")
    func symbolSizes() throws {
        // Sides of more than three grid steps are not what a driver cuts a circle into: an
        // octagon from 4.5 steps of circumradius, twelve sides from 6.5.
        for (sides, radii) in [(8, [4.5, 6.0, 10.0, 20.0, 40.0]), (12, [6.5, 10.0, 20.0, 40.0])] {
            for radius in radii {
                let count = Self.taken { Self.polygon(sides: sides, radius: radius, at: $0) }
                #expect(count.plain == 0 && count.marked == 0, "\(sides) \(radius) \(count)")
            }
        }
        // A hexagon has too few vertices for the question at any size, in the band or not.
        for radius in [1.9, 2.5, 3.0, 10.0, 40.0] {
            let count = Self.taken { Self.polygon(sides: 6, radius: radius, at: $0) }
            #expect(count.plain == 0 && count.marked == 0, "6 \(radius) \(count)")
        }
    }

    @Test("a polygon in a driver's chords with the driver's first vertex is its circle")
    func limit() throws {
        // What the rule cannot tell: an octagon of 2.6 steps, or twelve sides of 3.8, with
        // the first vertex written twice, is what the driver makes of the circle through its
        // corners, which it stands off by 0.2 and 0.13 of a step, under the rounding.
        for (sides, radius) in [(8, 2.6), (8, 3.2), (12, 3.8), (12, 4.5)] {
            let count = Self.taken { Self.polygon(sides: sides, radius: radius, at: $0) }
            #expect(count.plain == 0 && count.marked == 40, "\(sides) \(radius) \(count)")
        }
    }

    @Test("a polygon in finer chords than a driver cuts is no circle, whatever it starts with")
    func fineChords() throws {
        // Sides of under one and a half grid steps on the stroke's circle: ten sides of 2
        // steps of circumradius, twelve of 2.4 and 2.6, fourteen of 3.0 and 3.2. Without
        // the shortest chord asked, each is a circle at 38 to 40 of the forty placements
        // with the first vertex written twice.
        for (sides, radius) in [(10, 2.0), (12, 2.4), (12, 2.6), (14, 3.0), (14, 3.2)] {
            var marked = 0
            var whole = 0
            for placement in Self.placements {
                let vertices = Self.polygon(sides: sides, radius: radius, at: placement)
                // The rounding leaves most of them every side.
                if zip(vertices, vertices.dropFirst()).allSatisfy({ $0 != $1 }) { whole += 1 }
                if ClosedChordShapeTests.taken(Self.marked(vertices)) { marked += 1 }
            }
            #expect(whole >= 38 && marked == 0, "\(sides) \(radius) \(whole) \(marked)")
        }
    }

    @Test("a polygon of fifteen sides or more is a circle as a CAD draws it: issue 108")
    func manySides() throws {
        // What this rule does not reach: the stroke of fifteen chords or more is asked
        // without the marks, as it was before them, and a regular polygon is a circle
        // stepped by one angle. Sixteen and twenty sides, at the size of a symbol too.
        for (sides, radii) in [(16, [6.0, 10.0, 40.0]), (20, [6.0, 10.0, 40.0])] {
            for radius in radii {
                let count = Self.taken { Self.polygon(sides: sides, radius: radius, at: $0) }
                #expect(count.plain == 40 && count.marked == 40, "\(sides) \(radius) \(count)")
            }
        }
        // Fourteen sides are the most the marks hold back.
        let count = Self.taken { Self.polygon(sides: 14, radius: 10, at: $0) }
        #expect(count.plain == 0 && count.marked == 0, "\(count)")
    }

    @Test("a larger step allowed reads no less: seven chords at 55 degrees")
    func largerStep() throws {
        // Seven chords are 51.4 degrees each, so at 55 the stroke's mean step is within the
        // largest and it is no longer asked for being over it. It is a turn of the driver's
        // all the same, and asked from seven chords.
        var options = PDF.ArcFitting()
        options.maximumLineStepDeg = 55
        for (vertices, chords) in [(Self.seven, 7), (Self.ten, 10), (Self.fourteen, 14)] {
            let (elements, grid) = ClosedChordCircleTests.elements(vertices)
            let sigma = grid / 12.0.squareRoot()
            #expect(
                CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options)
                    != nil)
            let fitted = try ClosedChordCircleTests.page(vertices).fittedDrawing(options)
            #expect(fitted.fits.contains { $0.shape == .circle && $0.segments == chords })
        }
        // Without the first vertex twice, seven chords are under the eight any other
        // stroke needs, at any step.
        let once = Array(Self.seven.dropFirst())
        let (elements, grid) = ClosedChordCircleTests.elements(once)
        #expect(
            CurveClassifier.closedChordCircle(
                elements, sigma: grid / 12.0.squareRoot(), grid: grid, options) == nil)
    }

    @Test("a square with rounded corners is no circle as drawn, nor at the size of a symbol")
    func roundedSquares() throws {
        // Half-side, corner radius and chords to a corner, in grid steps; the last number is
        // how many of the forty placements are a circle with the first vertex written twice.
        // The small ones are within 0.2 of a step of a circle, and in chords of a driver's
        // length: with the driver's first vertex the grid does not tell them from one.
        for (half, corner, arcChords, marked) in [
            (2.5, 1.5, 1, 40), (3.0, 2.0, 2, 22), (3.5, 2.5, 2, 36), (4.0, 3.0, 2, 33),
            (3.0, 1.5, 2, 0), (6.0, 2.0, 2, 0), (8.0, 3.0, 2, 0), (12.0, 4.0, 2, 0),
        ] {
            let count = Self.taken {
                ClosedChordShapeTests.square(
                    half: half, corner: corner, arcChords: arcChords, sideChords: 1, at: $0)
            }
            #expect(count.plain == 0, "square \(half) \(corner) \(count)")
            #expect(count.marked == marked, "square \(half) \(corner) \(count)")
        }
    }

    @Test("the fewest chords an arc may have holds for the stroke, and seven is the floor")
    func least() throws {
        let (seven, grid) = ClosedChordCircleTests.elements(Self.seven)
        let (ten, _) = ClosedChordCircleTests.elements(Self.ten)
        let sigma = grid / 12.0.squareRoot()
        func circle(_ elements: [ArcElement], _ options: PDF.ArcFitting) -> Bool {
            CurveClassifier.closedChordCircle(elements, sigma: sigma, grid: grid, options) != nil
        }
        var options = PDF.ArcFitting()
        #expect(circle(seven, options) && circle(ten, options))
        options.minimumLineSegments = 8
        #expect(!circle(seven, options) && circle(ten, options))
        options.minimumLineSegments = 11
        #expect(!circle(ten, options))
        // Fewer than seven are not asked, whatever the options allow: six chords of a
        // circle two steps in radius, with the first vertex written twice.
        options.minimumLineSegments = 3
        let six: [(Int, Int)] = [
            (0, 0), (0, 0), (-1, 2), (-3, 2), (-4, 0), (-3, -2), (-1, -2), (0, 0),
        ]
        #expect(try ClosedChordCircleTests.cut(six).isRounding)
        #expect(!circle(ClosedChordCircleTests.elements(six).elements, options))
        #expect(circle(seven, options))
        // The length of a driver's chords is the options': with none over two steps the
        // seven, of 2.1 on their circle, are not asked.
        var short = PDF.ArcFitting()
        short.gridMaximumChord = 2
        #expect(!circle(seven, short) && circle(ten, short))
        // And the rule is the calibrated test's: off with it.
        var off = PDF.ArcFitting()
        off.chainCircles = false
        let fitted = try ClosedChordCircleTests.page(Self.ten).fittedDrawing(off)
        #expect(fitted.fits.isEmpty)
    }
}
