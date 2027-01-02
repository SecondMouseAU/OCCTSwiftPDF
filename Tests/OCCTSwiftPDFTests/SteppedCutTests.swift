import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Whether the vertices of a whole turn are a circle a driver cut in equal steps and rounded
/// to the grid, wherever its centre falls on the grid (issue 94).
@Suite("Stepped cut")
struct SteppedCutTests {
    typealias P = ArcShapes.P

    /// The sixteen chords of `2120.pdf` `p1:op32289`, five steps in radius, in grid steps.
    static let sixteen: [(Int, Int)] = [
        (0, 0), (-1, 2), (-2, 4), (-4, 5), (-5, 5), (-7, 5), (-9, 4), (-10, 2), (-11, 1),
        (-10, -1), (-9, -3), (-8, -4), (-6, -5), (-4, -5), (-2, -4), (-1, -2), (0, 0),
    ]

    /// A circle of `radius` grid steps about `centre`, a vertex every turn over `parts` from
    /// the angle `first`, each rounded to the grid, and closed.
    ///
    /// With a whole number of `parts` the cut is even; otherwise the chord that closes it is
    /// what is left of the turn.
    static func stepped(
        radius: Double, parts: Double, centre: (x: Double, y: Double), first: Double
    ) -> [(Int, Int)] {
        var vertices: [(Int, Int)] = []
        var index = 0.0
        while index < parts - 1e-9 {
            let angle = first + 2 * .pi * index / parts
            vertices.append(
                (
                    Int((centre.x + radius * cos(angle)).rounded()),
                    Int((centre.y + radius * sin(angle)).rounded())
                ))
            index += 1
        }
        vertices.append(vertices[0])
        return vertices
    }

    @Test("a circle cut evenly and not rounded leaves nothing, at the step that cut it")
    func exact() throws {
        let centre = P(3, 4)
        for count in [6, 16, 25, 64] {
            let points = (0..<count).map {
                ArcShapes.point(centre, 2, 11 + 360 * Double($0) / Double(count))
            }
            let cut = try #require(CircleTest.SteppedCut.of(points, closed: true, grid: 0.1))
            #expect(cut.points == count && cut.isRounding)
            #expect(cut.worst < 1e-9 && abs(cut.parts - Double(count)) < 1e-9, "\(cut)")
            // The even cut is tried first, and is all that is tried.
            #expect(cut.programmes == 1)
            // The other way round is the same circle.
            let back = try #require(
                CircleTest.SteppedCut.of(points.reversed(), closed: true, grid: 0.1))
            #expect(back.worst < 1e-9)
        }
    }

    @Test(
        "a circle centred on a point of the grid, or half a step off, is one wherever it starts",
        arguments: [(0.0, 0.0), (0.5, 0.5), (0.5, 0.0), (0.0, 0.5), (0.31, 0.72)]
    )
    func gridCentres(centre: (Double, Double)) throws {
        // The sizes of issue 94's table, the first vertex at 25 angles each. The three
        // chi squares this replaced refused up to 4 in 10 of these, and the test's own
        // another 17 in 100.
        var taken = 0
        var asked = 0
        let sizes = [(5.0, 16), (6.5, 20), (9.0, 24), (9.4, 30), (12.0, 32), (20.0, 64)]
        for (radius, chords) in sizes {
            for start in 0..<25 {
                let vertices = Self.stepped(
                    radius: radius, parts: Double(chords), centre: (centre.0, centre.1),
                    first: 0.0731 + Double(start) * 0.2513)
                #expect(vertices.count == chords + 1)
                let cut = try ClosedChordCircleTests.cut(vertices)
                #expect(cut.isRounding, "\(radius) \(start): \(cut)")
                asked += 1
                if ClosedChordShapeTests.taken(vertices) { taken += 1 }
            }
        }
        #expect(asked == 150 && taken == 150, "\(taken)")
    }

    @Test("a circle stepped by an angle that does not divide the turn is one all the same")
    func shortClose() throws {
        // 29.3 steps to the turn: thirty vertices, and a chord of three tenths of a step to
        // close, which is 0.6 of a grid step: at some starts the rounding puts the thirtieth
        // vertex on the first, and the stroke has twenty-nine. An even cut into as many as
        // there are does not explain them all.
        var uneven = 0
        var thirty = 0
        for start in 0..<12 {
            let vertices = Self.stepped(
                radius: 9.4, parts: 29.3, centre: (0.2, 0.6), first: Double(start) * 0.5236)
            #expect(vertices.count == 31)
            let cut = try ClosedChordCircleTests.cut(vertices)
            #expect(cut.isRounding, "\(start): \(cut)")
            #expect(cut.parts > Double(cut.points - 1) && cut.parts < Double(cut.points + 1))
            if cut.points == 30 { thirty += 1 }
            let (elements, grid) = ClosedChordCircleTests.elements(vertices)
            let rows = Self.even(elements.filter { !$0.isPoint }.map(\.start))
            let even = try #require(
                MinimaxFit.leastError(rows: rows.rows, columns: 4, values: rows.values))
            if even > 0.5 * grid { uneven += 1 }
            #expect(ClosedChordShapeTests.taken(vertices))
        }
        #expect(thirty == 9 && uneven >= 6, "\(thirty) \(uneven)")
    }

    /// The equations of an even cut of `points`, counterclockwise from the first.
    static func even(_ points: [P]) -> (rows: [Double], values: [Double]) {
        var rows: [Double] = []
        var values: [Double] = []
        for (index, point) in points.enumerated() {
            let angle = 2 * .pi * Double(index) / Double(points.count)
            rows += [1, 0, cos(angle), -sin(angle), 0, 1, sin(angle), cos(angle)]
            values += [point.x, point.y]
        }
        return (rows, values)
    }

    @Test("sixteen chords of a paired sheet are a circle with one vertex more, on the first")
    func extraVertex() throws {
        // No step between the turn over sixteen and over fifteen puts a vertex within half
        // a grid step of each of these. A step of the turn over 16.5 does, with a
        // seventeenth vertex that the rounding put on the first.
        let cut = try ClosedChordCircleTests.cut(Self.sixteen)
        #expect(cut.points == 16 && cut.isRounding)
        #expect(cut.parts > 16 && cut.parts < 17, "\(cut)")
        // The search over the step is a few tens of programmes, not thousands.
        #expect(cut.programmes > 2 && cut.programmes < 200, "\(cut.programmes)")
        #expect(ClosedChordShapeTests.taken(Self.sixteen))
        let fitted = try ClosedChordCircleTests.page(Self.sixteen).fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
        // Left open, the run does not return to its first point, and one vertex more is
        // not looked for: the same sixteen vertices are then no such circle.
        let (elements, grid) = ClosedChordCircleTests.elements(Self.sixteen)
        let open = try #require(
            CircleTest.SteppedCut.of(elements.map(\.start), closed: false, grid: grid))
        #expect(!open.isRounding && open.worst > 0.5 * grid)
    }

    @Test("a vertex moved by one grid step is not where the rounding could have put it")
    func moved() throws {
        var vertices = Self.stepped(radius: 9.4, parts: 30, centre: (0.31, 0.72), first: 0.4)
        #expect(try ClosedChordCircleTests.cut(vertices).isRounding)
        // The seventh vertex, at the top of the circle, one step further out.
        #expect(vertices[6] == (0, 10))
        vertices[6] = (0, 11)
        let cut = try ClosedChordCircleTests.cut(vertices)
        let (_, grid) = ClosedChordCircleTests.elements(vertices)
        #expect(!cut.isRounding && cut.worst > 0.5 * grid, "\(cut.worst / grid)")
        // Both ranges of the step were searched to say so, in tens of programmes.
        #expect(cut.programmes > 2 && cut.programmes < 400, "\(cut.programmes)")
        #expect(!ClosedChordShapeTests.taken(vertices))
    }

    @Test("a run that stops short of its start is read without the chord that would close it")
    func open() throws {
        // The thirty vertices of an even cut, the last not joined to the first.
        let vertices = Self.stepped(radius: 9.4, parts: 30, centre: (0.5, 0.5), first: 0.2)
        let (elements, grid) = ClosedChordCircleTests.elements(vertices)
        let points = elements.map(\.start)
        #expect(points.count == 30)
        let cut = try #require(CircleTest.SteppedCut.of(points, closed: false, grid: grid))
        #expect(cut.isRounding && cut.points == 30)
    }

    @Test("too few vertices, or no grid, are not read")
    func unread() {
        let five = (0..<5).map { ArcShapes.point(P(0, 0), 2, 72 * Double($0)) }
        #expect(CircleTest.SteppedCut.of(five, closed: true, grid: 0.1) == nil)
        let six = (0..<6).map { ArcShapes.point(P(0, 0), 2, 60 * Double($0)) }
        #expect(CircleTest.SteppedCut.of(six, closed: true, grid: 0) == nil)
        #expect(CircleTest.SteppedCut.of(six, closed: true, grid: 0.1)?.isRounding == true)
    }
}
