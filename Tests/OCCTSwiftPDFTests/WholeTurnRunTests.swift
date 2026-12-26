import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// A run of chords that the test's search finds going all the way round is asked what a
/// closed stroke is asked: whether it is a circle a driver cut (issue 89).
@Suite("Whole-turn runs of the search")
struct WholeTurnRunTests {
    typealias Placement = (x: Double, y: Double, turn: Double)

    /// A closed oval of semi-axes `a` and `b` grid steps in `chords` chords, rounded to the
    /// grid.
    static func oval(
        _ a: Double, _ b: Double, chords: Int, at placement: Placement
    ) -> [(Int, Int)] {
        var vertices: [(Int, Int)] = []
        let (c, s) = (cos(placement.turn), sin(placement.turn))
        for index in 0..<chords {
            let t = 2 * .pi * Double(index) / Double(chords)
            let x = a * cos(t)
            let y = b * sin(t)
            vertices.append(
                (
                    Int((placement.x + x * c - y * s).rounded()),
                    Int((placement.y + x * s + y * c).rounded())
                ))
        }
        vertices.append(vertices[0])
        return vertices
    }

    /// What the search makes of the stroke of `vertices`: each run it finds that goes all
    /// the way round, with the circle it is taken for, whether the test's chi square takes
    /// its vertices, and whether they are a circle a driver cut.
    static func wholeRuns(_ vertices: [(Int, Int)]) -> [(circle: Bool, test: Bool, cut: Bool)] {
        let (elements, grid) = ClosedChordCircleTests.elements(vertices)
        let sigma = grid / 12.0.squareRoot()
        let runs = CurveClassifier.chordRuns(
            elements, range: 0..<elements.count, sigma: sigma, grid: grid, PDF.ArcFitting())
        return runs.filter(\.arc.isCircle).map { run in
            var positions = [0.0]
            for (a, b) in zip(run.arc.points, run.arc.points.dropFirst()) {
                positions.append(positions[positions.count - 1] + ArcRecovery.distance(a, b))
            }
            let test = CircleTest.run(
                points: run.arc.points, positions: positions,
                length: positions[positions.count - 1], sigma: sigma)
            return (
                run.circle != nil, test?.isCircular == true,
                CurveClassifier.isCut(run.arc, grid: grid)
            )
        }
    }

    /// How a shape fares over the placements of ``ClosedChordShapeTests/placements``: at how
    /// many the search finds a run all the way round, at how many of those the test's chi
    /// square would take it, and at how many the search gives a circle.
    static func tally(
        _ shape: (Placement) -> [(Int, Int)]
    ) -> (whole: Int, test: Int, circles: Int) {
        var whole = 0
        var test = 0
        var circles = 0
        for placement in ClosedChordShapeTests.placements {
            let runs = wholeRuns(shape(placement))
            if !runs.isEmpty { whole += 1 }
            if runs.contains(where: \.test) { test += 1 }
            if runs.contains(where: \.circle) { circles += 1 }
            for run in runs { #expect(run.circle == run.cut, "\(placement) \(run)") }
        }
        return (whole, test, circles)
    }

    @Test("a square with rounded corners that the search fits all the way round is no circle")
    func roundedSquare() throws {
        // Half-side 8 steps with corners of 6, in 36 chords all under 24 degrees: one circle
        // is within the tolerance of every vertex, and the test's chi square takes the run.
        let found = Self.tally {
            ClosedChordShapeTests.square(half: 8, corner: 6, arcChords: 7, sideChords: 2, at: $0)
        }
        #expect(found.whole >= 5 && found.test >= 5 && found.circles == 0, "\(found)")
        for placement in ClosedChordShapeTests.placements {
            let vertices = ClosedChordShapeTests.square(
                half: 8, corner: 6, arcChords: 7, sideChords: 2, at: placement)
            let fitted = try ClosedChordCircleTests.page(vertices).fittedDrawing()
            #expect(!fitted.fits.contains { $0.shape == .circle }, "\(placement)")
        }
    }

    @Test("a closed oval a third of a step off its best circle is no circle")
    func oval() throws {
        // Semi-axes of 8 and 7.2 steps in 25 chords.
        let found = Self.tally { Self.oval(8, 7.2, chords: 25, at: $0) }
        #expect(found.whole >= 1 && found.test >= 1 && found.circles == 0, "\(found)")
        for placement in ClosedChordShapeTests.placements {
            let fitted = try ClosedChordCircleTests.page(
                Self.oval(8, 7.2, chords: 25, at: placement)
            ).fittedDrawing()
            #expect(!fitted.fits.contains { $0.shape == .circle }, "\(placement)")
        }
    }

    @Test("a hexagon with rounded corners that the search fits all the way round is no circle")
    func roundedHexagon() {
        // Corners of 6 steps about a circumradius of 6, in 36 chords.
        let found = Self.tally {
            ClosedChordShapeTests.rounded(
                sides: 6, inner: 6, corner: 6, arcChords: 4, sideChords: 2, at: $0)
        }
        #expect(found.whole >= 5 && found.test >= 5 && found.circles == 0, "\(found)")
    }

    @Test("a circle the search fits all the way round is one, wherever it falls on the grid")
    func circles() {
        // Eight steps in radius in 25 chords, and 9.4 in 30: every chord is under 24 degrees
        // once rounded, so the search has the whole of each.
        for (radius, chords) in [(8.0, 25), (9.4, 30)] {
            let found = Self.tally {
                ClosedChordShapeTests.rounded(
                    sides: 1, inner: 0, corner: radius, arcChords: chords, sideChords: 1, at: $0)
            }
            #expect(found.whole == 8 && found.circles == 8, "\(radius): \(found)")
        }
    }

    @Test("a circle centred half a step off the grid is one though the chi square refuses it")
    func halfStepCentre() {
        // Nine steps in radius in 24 chords, the centre half a step off in x: the errors of
        // rounding repeat round the turn, and the chi square, which takes them as
        // independent, refuses some of these. They are circles a driver cut all the same.
        var refused = 0
        var whole = 0
        for start in 0..<40 {
            let vertices = SteppedCutTests.stepped(
                radius: 9, parts: 24, centre: (0.5, 0), first: 0.0131 + Double(start) * 0.0654)
            for run in Self.wholeRuns(vertices) {
                whole += 1
                if !run.test { refused += 1 }
                #expect(run.circle && run.cut, "\(start)")
            }
        }
        #expect(whole >= 30 && refused >= 2, "\(whole) \(refused)")
    }

    @Test("a circle cut finer than the diagonal of a grid square is not asked, and is one")
    func thinned() throws {
        // Eight steps in radius cut into 50: the places are a step apart, and two that round
        // to one vertex are written once. What is left is not the places of a cut in turn,
        // and is a circle by the test as it was.
        var lost = 0
        var uncut = 0
        for start in 0..<20 {
            var vertices: [(Int, Int)] = []
            for index in 0..<50 {
                let angle = 0.0131 + Double(start) * 0.0654 + 2 * .pi * Double(index) / 50
                let place = (
                    Int((0.3 + 8 * cos(angle)).rounded()), Int((0.2 + 8 * sin(angle)).rounded())
                )
                if let last = vertices.last, last == place { continue }
                vertices.append(place)
            }
            if let first = vertices.first, let last = vertices.last, first != last {
                vertices.append(first)
            }
            guard vertices.count < 51 else { continue }
            // Only the runs that are no cut say anything: the others are circles either way.
            let runs = Self.wholeRuns(vertices)
            guard runs.contains(where: { !$0.cut }) else { continue }
            uncut += 1
            for run in runs where !run.cut { #expect(run.circle, "\(start)") }
            let fitted = try ClosedChordCircleTests.page(vertices).fittedDrawing()
            if !fitted.fits.contains(where: { $0.shape == .circle && $0.decidedBy == .test }) {
                lost += 1
            }
        }
        #expect(uncut >= 10 && lost == 0, "\(uncut) \(lost)")
    }

    @Test("a circle drawn on from a straight lead is one, and a rounded square so drawn is not")
    func afterLead() throws {
        // The stroke does not close: it starts 30 grid steps to the right of the shape's first
        // vertex and runs into it in two chords of 15. The closed-stroke rule is not asked, and the search finds the turn.
        func led(_ vertices: [(Int, Int)]) -> [(Int, Int)] {
            let first = vertices[0]
            return [(first.0 + 30, first.1), (first.0 + 15, first.1)] + vertices
        }
        let placement = ClosedChordShapeTests.placements[1]
        let circle = ClosedChordShapeTests.rounded(
            sides: 1, inner: 0, corner: 8, arcChords: 25, sideChords: 1, at: placement)
        let fitted = try ClosedChordCircleTests.page(led(circle)).fittedDrawing()
        let fit = try #require(fitted.fits.first { $0.shape == .circle })
        #expect(fit.segments == 25 && fit.decidedBy == .test)
        var squares = 0
        for placement in ClosedChordShapeTests.placements {
            let square = ClosedChordShapeTests.square(
                half: 8, corner: 6, arcChords: 7, sideChords: 2, at: placement)
            let (elements, grid) = ClosedChordCircleTests.elements(led(square))
            let runs = CurveClassifier.chordRuns(
                elements, range: 0..<elements.count, sigma: grid / 12.0.squareRoot(), grid: grid,
                PDF.ArcFitting())
            if runs.contains(where: \.arc.isCircle) { squares += 1 }
            #expect(!runs.contains { $0.arc.isCircle && $0.circle != nil }, "\(placement)")
            let read = try ClosedChordCircleTests.page(led(square)).fittedDrawing()
            #expect(!read.fits.contains { $0.shape == .circle }, "\(placement)")
        }
        #expect(squares >= 3, "\(squares)")
    }
}
