// CurveClassifier+ClosedCurves.swift
// OCCTSwiftPDF
//
// The one stroke of curves that is asked whole whether it is a circle: a subpath of curves that
// closes on itself, which the tolerances of arc recovery cut into arcs.

import Foundation

extension CurveClassifier {
    /// The circle that the subpath `elements` is, where it is curves only, ends where it
    /// starts, and the test takes the whole of it for one circle from every joint.
    ///
    /// This is asked of a stroke the tolerances cut into arcs (issue 98). A writer that rounds
    /// to a grid leaves a circle of a few steps in radius further from any circle than the
    /// tolerance: on `es06.pdf` a circle of 4 steps of 0.021 mm, in six curves, is 0.0135 mm
    /// from its best circle, where 0.01 is allowed. The search from the left then takes the
    /// longest run that does fit, and what is left is an arc of another circle: four curves
    /// over 270 degrees at 0.086 mm and one over 106 at 0.056, or two over 165 and three over
    /// 195 where the same stroke starts at its other joint. A subpath that closes needs no
    /// search, since the run it would be is known: all of it.
    ///
    /// The whole is held to what the test holds a chain of curves to
    /// (``circle(_:range:sigma:grid:_:wholeTurn:)``): taken for a circle at noise `sigma`,
    /// within the tolerance, or 3.5 `sigma` where that is more, of every vertex and of the
    /// points sampled along every curve, going one way and once round. The points are given
    /// once each, the last being the first again.
    ///
    /// The test reads what the circle leaves along the stroke from where it starts, and a
    /// stroke that closes could start at any of its joints: so it is asked from each of them
    /// in turn and must take the stroke from all. What it leaves at the ends of the stretch
    /// weighs more than what it leaves in the middle, and the two strokes above, which are one
    /// shape, have chi squares of 8.7 and 1.9 from their own starts.
    static func closedCurveCircle(
        _ elements: [ArcElement], sigma: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> CurveCircle? {
        let curves = elements.filter { !$0.isPoint }
        guard let first = curves.first, let last = curves.last, curves.allSatisfy(\.isCurve),
            first.start == last.end,
            let found = circle(
                elements, range: 0..<elements.count, sigma: sigma, grid: grid, options,
                wholeTurn: true)
        else { return nil }
        for start in curves.indices.dropFirst() {
            let (points, positions) = samples(Array(curves[start...] + curves[..<start]))
            guard
                let test = CircleTest.run(
                    points: Array(points.dropLast()), positions: Array(positions.dropLast()),
                    length: positions[positions.count - 1], sigma: sigma),
                test.isCircular
            else { return nil }
        }
        return found
    }
}
