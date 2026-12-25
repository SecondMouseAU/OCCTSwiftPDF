import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Closed strokes of chords that are no circle and lie within the rounding of one, wherever
/// they fall on the grid: what a whole turn tells from a circle (issue 80).
@Suite("Closed chord shapes")
struct ClosedChordShapeTests {
    /// Where on the grid a shape is put, in steps, and how far it is turned, in radians.
    static let placements: [(x: Double, y: Double, turn: Double)] = [
        (0, 0, 0), (0.45, 0.55, 0), (0.31, 0.72, 0.4), (0.87, 0.13, 1.1), (0.25, 0.5, 2.0),
        (0.62, 0.94, 2.9), (0.08, 0.41, 4.2), (0.77, 0.66, 5.5),
    ]

    /// A polygon of `sides` whose corners are arcs of radius `corner` about the vertices of a
    /// regular one of circumradius `inner`, in grid steps and rounded to the grid.
    ///
    /// Each corner is cut into `arcChords` and each side into `sideChords`. With one side it
    /// is a circle of radius `corner` cut evenly.
    static func rounded(
        sides: Int, inner: Double, corner: Double, arcChords: Int, sideChords: Int,
        at placement: (x: Double, y: Double, turn: Double)
    ) -> [(Int, Int)] {
        let part = 2 * Double.pi / Double(sides)
        func arc(_ side: Int, _ index: Int) -> SIMD2<Double> {
            let middle = part * Double(side) + placement.turn
            let angle = middle - part / 2 + part * Double(index) / Double(arcChords)
            return SIMD2(
                inner * cos(middle) + corner * cos(angle),
                inner * sin(middle) + corner * sin(angle))
        }
        var raw: [SIMD2<Double>] = []
        for side in 0..<sides {
            for index in 0...arcChords { raw.append(arc(side, index)) }
            let from = arc(side, arcChords)
            let to = arc((side + 1) % sides, 0)
            for index in 1..<max(sideChords, 1) {
                raw.append(from + (to - from) * (Double(index) / Double(sideChords)))
            }
        }
        var vertices: [(Int, Int)] = []
        for point in raw {
            let vertex = (
                Int((point.x + placement.x).rounded()), Int((point.y + placement.y).rounded())
            )
            if let last = vertices.last, last == vertex { continue }
            vertices.append(vertex)
        }
        if let first = vertices.first, let last = vertices.last, first != last {
            vertices.append(first)
        }
        return vertices
    }

    /// A square of half-side `half` with corners of radius `corner`.
    static func square(
        half: Double, corner: Double, arcChords: Int, sideChords: Int,
        at placement: (x: Double, y: Double, turn: Double)
    ) -> [(Int, Int)] {
        rounded(
            sides: 4, inner: (half - corner) * 2.0.squareRoot(), corner: corner,
            arcChords: arcChords, sideChords: sideChords, at: placement)
    }

    /// Whether the rule takes the closed stroke of `vertices` for a circle.
    static func taken(_ vertices: [(Int, Int)]) -> Bool {
        let (elements, grid) = ClosedChordCircleTests.elements(vertices)
        return CurveClassifier.closedChordCircle(
            elements, sigma: grid / 12.0.squareRoot(), grid: grid, PDF.ArcFitting()) != nil
    }

    /// What the whole turn of `vertices` says, where the stroke passes all that comes before
    /// the statistics: the mean step, the tolerance, the step of each chord, the way round
    /// and the verdict, as ``CurveClassifier/closedChordCircle(_:sigma:grid:_:)`` asks them.
    ///
    /// `nil` where one of those refuses it, so that the statistics are not what does.
    static func reached(_ vertices: [(Int, Int)]) throws -> CircleTest.WholeTurn? {
        let (elements, grid) = ClosedChordCircleTests.elements(vertices)
        let sigma = grid / 12.0.squareRoot()
        let options = PDF.ArcFitting()
        let chords = elements.filter { !$0.isPoint }
        let once = chords.map(\.start)
        guard 360 / Double(chords.count) <= options.maximumLineStepDeg,
            let circle = Circle.fitting(once)
        else { return nil }
        var wide = CurveClassifier.chordSearch(options, sigma: sigma)
        wide.maximumLineStepDeg += 2 * wide.lineTolerance / circle.radius * 180 / .pi
        guard
            case .feasible(let arc) = ArcRecovery.evaluate(
                chords, chords.map(\.samples), 0..<chords.count, 0, wide),
            arc.isCircle,
            ArcRecovery.verdict(arc, wide, curveSweepDeg: nil, sigma: sigma, repeats: 0) == .taken,
            ArcRecovery.residuals(of: once, and: [], about: circle).worst <= wide.lineTolerance
        else { return nil }
        return try #require(CircleTest.WholeTurn.of(once, about: circle, sigma: sigma))
    }

    /// How many of the placements of a shape reach the statistics, each of which must then
    /// be refused by them, and none of which the rule may take.
    static func refusedByStatistics(
        _ shape: ((x: Double, y: Double, turn: Double)) -> [(Int, Int)], _ name: String
    ) throws -> Int {
        var count = 0
        for placement in placements {
            let vertices = shape(placement)
            #expect(vertices.count > 15)
            if let turn = try reached(vertices) {
                count += 1
                #expect(!turn.isRound, "\(name) \(placement) \(turn)")
            }
            #expect(!taken(vertices), "\(name) \(placement)")
        }
        return count
    }

    @Test("a square with rounded corners, within the rounding of a circle, is not one")
    func roundedSquares() throws {
        // Half-side 5 steps with corners of 3.5 is 0.3 of a step off its best circle, less
        // than the rounding: neither the harmonics nor the residual tell it from one. Its
        // sides do, each one long chord between four short ones.
        for placement in Self.placements {
            let vertices = Self.square(
                half: 5, corner: 3.5, arcChords: 4, sideChords: 1, at: placement)
            #expect(vertices.count == 21)
            let turn = try ClosedChordCircleTests.turn(vertices)
            let limit = CircleTest.WholeTurn.limit(degrees: turn.points - 3)
            #expect(turn.harmonics < CircleTest.WholeTurn.limit(degrees: 6), "\(turn)")
            #expect(turn.residual < limit, "\(turn)")
            #expect(turn.evenness > limit, "\(turn)")
            #expect(!Self.taken(vertices))
            let fitted = try ClosedChordCircleTests.page(vertices).fittedDrawing()
            #expect(!fitted.fits.contains { $0.shape == .circle })
        }
        // Others that pass all that comes before the statistics, at some placements at
        // least, and are refused by them at each of those.
        // The last number is how many of the eight placements get that far: at the others
        // the tolerance or the step of a chord refuses the stroke first.
        for (half, corner, arcChords, sideChords, reaching) in [
            (5.0, 3.0, 4, 1, 2), (6, 4, 5, 1, 5), (6, 3, 5, 2, 4), (7, 5, 6, 1, 8),
            (8, 6, 7, 2, 8), (10, 7, 8, 3, 4),
        ] {
            let name = "square \(half) \(corner)"
            let count = try Self.refusedByStatistics(
                {
                    Self.square(
                        half: half, corner: corner, arcChords: arcChords, sideChords: sideChords,
                        at: $0)
                }, name)
            #expect(count == reaching, "\(name)")
        }
    }

    @Test("a square of three steps a side in sixteen chords is not a circle")
    func square() throws {
        // Every vertex is within the tolerance of a circle 3.5 steps in radius, and the
        // chords at the corners subtend 34 degrees, which the rounding could have made of 24.
        // The vertices are farther off that circle than the rounding puts them.
        let vertices: [(Int, Int)] = [
            (-3, -3), (-2, -3), (0, -3), (2, -3), (3, -3), (3, -2), (3, 0), (3, 2), (3, 3),
            (2, 3), (0, 3), (-2, 3), (-3, 3), (-3, 2), (-3, 0), (-3, -2), (-3, -3),
        ]
        let turn = try ClosedChordCircleTests.turn(vertices)
        #expect(turn.points == 16)
        #expect(turn.residual > CircleTest.WholeTurn.limit(degrees: turn.points - 3), "\(turn)")
        #expect(!Self.taken(vertices))
        let fitted = try ClosedChordCircleTests.page(vertices).fittedDrawing()
        #expect(!fitted.fits.contains { $0.shape == .circle })
    }

    @Test("a triangle and a hexagon with rounded corners are refused by the statistics")
    func otherPolygons() throws {
        // The last number is how many of the eight placements pass all that comes before
        // the statistics.
        for (sides, inner, corner, arcChords, sideChords, reaching) in [
            (3, 2.0, 4.0, 5, 1, 5), (6, 3, 4, 3, 1, 8), (6, 4, 6, 4, 1, 8), (6, 6, 2, 2, 2, 7),
            (6, 6, 6, 4, 2, 8),
        ] {
            let name = "polygon \(sides) \(inner) \(corner)"
            let count = try Self.refusedByStatistics(
                {
                    Self.rounded(
                        sides: sides, inner: inner, corner: corner, arcChords: arcChords,
                        sideChords: sideChords, at: $0)
                }, name)
            #expect(count == reaching, "\(name)")
        }
    }

    @Test("a larger rounded triangle is refused before the statistics are asked")
    func triangles() throws {
        // These show nothing of the statistics: no circle is within the tolerance of every
        // vertex, or a side's chord is over the step, at every placement.
        for (inner, corner, arcChords, sideChords) in [(3.0, 6.0, 6, 1), (4, 6, 6, 2)] {
            for placement in Self.placements {
                let vertices = Self.rounded(
                    sides: 3, inner: inner, corner: corner, arcChords: arcChords,
                    sideChords: sideChords, at: placement)
                #expect(vertices.count > 15)
                #expect(try Self.reached(vertices) == nil, "\(inner) \(placement)")
                #expect(!Self.taken(vertices), "\(inner) \(placement)")
            }
        }
    }

    @Test("a circle cut evenly is one wherever it falls on the grid")
    func circles() throws {
        var found = 0
        var asked = 0
        for (radius, chords) in [(5.0, 16), (6.5, 20), (8, 25), (9.4, 30)] {
            for placement in Self.placements {
                let vertices = Self.rounded(
                    sides: 1, inner: 0, corner: radius, arcChords: chords, sideChords: 1,
                    at: placement)
                asked += 1
                if Self.taken(vertices) { found += 1 }
            }
        }
        // Each of the three statistics is held to its 1 per cent point, and the tolerances
        // come before them, so a circle is refused now and then: no more than one in ten.
        #expect(asked == 32 && found >= 29, "\(found)")
    }
}
