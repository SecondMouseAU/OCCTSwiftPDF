import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The points a subpath needs to show the grid its coordinates are rounded to (issue 66): a
/// point it repeats is a vertex written twice and counts once, so a subpath reads the same with
/// it and without.
@Suite("Grid point count")
struct GridPointCountTests {
    typealias P = ArcShapes.P

    static let step = 0.24

    /// Two curves of an ellipse with semi-axes 20 and 18 units, every point rounded to a grid
    /// of 0.24 units: seven points, one short of what shows a grid.
    static var curves: [ArcElement] {
        func rounded(_ p: P) -> P {
            P((p.x / step).rounded() * step, (p.y / step).rounded() * step)
        }
        return ArcShapes.ellipseCurves(centre: P(200, 200), a: 20, b: 18)[0..<2].map {
            guard case .curve(let a, let b, let c, let d) = $0 else { return $0 }
            return .curve(rounded(a), rounded(b), rounded(c), rounded(d))
        }
    }

    /// The path of `elements` with two decimals, which is what a grid of 0.24 needs.
    static func operators(_ elements: [ArcElement]) -> String {
        func place(_ p: P) -> String { String(format: "%.2f %.2f", p.x, p.y) }
        var out = place(elements[0].start) + " m"
        for element in elements {
            switch element {
            case .line(_, let b): out += " " + place(b) + " l"
            case .curve(_, let b, let c, let d):
                out += " " + place(b) + " " + place(c) + " " + place(d) + " c"
            }
        }
        return out + " S"
    }

    @Test("a repeated point is not one of the 8 points a grid is read from")
    func counted() {
        // Seven vertices on a grid of 0.24, and the same with three of them written twice.
        var points: [(Double, Double)] = []
        for index in 0..<7 {
            points.append(
                (100.08 + 0.24 * Double(index), 200.16 + 0.24 * Double(index * index % 5)))
        }
        #expect(CoordinateGrid.step(of: ArcGridTests.subpath(points)) == 0)
        let written = [points[0]] + points[..<4] + [points[3]] + points[4...] + [points[6]]
        #expect(written.count == 10)
        #expect(CoordinateGrid.step(of: ArcGridTests.subpath(written)) == 0)
        // An eighth vertex shows the grid, with the repeated points and without.
        let eighth = (points[6].0 + 0.48, points[6].1 + 0.24)
        #expect(abs(CoordinateGrid.step(of: ArcGridTests.subpath(points + [eighth])) - 0.24) < 1e-9)
        #expect(
            abs(CoordinateGrid.step(of: ArcGridTests.subpath(written + [eighth])) - 0.24) < 1e-9)
        // A vertex the path comes back to later is a point of it: only a `lineto` to where
        // the pen is counts for nothing.
        let back = points + [points[2]]
        #expect(abs(CoordinateGrid.step(of: ArcGridTests.subpath(back)) - 0.24) < 1e-9)
    }

    @Test("a repeated point does not change the step a grid is found to have")
    func sameStep() {
        var points: [(Double, Double)] = []
        for index in 0..<10 {
            points.append(
                (100.08 + 0.24 * Double(index), 200.16 + 0.24 * Double(index * index % 7)))
        }
        let written = [points[0]] + points[..<5] + [points[4]] + points[5...]
        #expect(
            CoordinateGrid.step(of: ArcGridTests.subpath(written))
                == CoordinateGrid.step(of: ArcGridTests.subpath(points)))
    }

    @Test(
        "two curves read the same with a point repeated before, between or after them",
        arguments: [0, 1, 2])
    func sameRead(at index: Int) throws {
        // Seven points show no grid, so the curves are read with the least noise and are an
        // elliptical arc. Counted as an eighth, the repeated point gave the subpath a grid of
        // 0.24 units (a noise of 0.024 mm, where the least is 0.0005), and the two curves were
        // one spline.
        let curves = Self.curves
        let plain = try FittedDrawingTests.page(Self.operators(curves))
        #expect(plain.subpathGrids() == [[0]])
        #expect(RepeatedPointTests.kinds(plain.fittedDrawing().drawing) == ["ELLIPSE"])
        let written = RepeatedPointTests.repeating(curves, at: index)
        let page = try FittedDrawingTests.page(Self.operators(written))
        #expect(page.subpathGrids() == [[0]])
        let fitted = page.fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["ELLIPSE"])
        #expect(
            RepeatedPointTests.entities(fitted.drawing)
                == RepeatedPointTests.entities(plain.fittedDrawing().drawing))
    }
}
