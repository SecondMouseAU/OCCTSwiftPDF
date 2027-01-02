// ArcOnCircle.swift
// OCCTSwiftPDF
//
// Spike tooling: whether a recovered circle or arc lies on a circle of the reference. A fit's
// centre and radius say little of that for a short arc, whose points fix them only loosely
// (27 degrees on a circle of 7.9 mm fit one of 7.5 mm whose centre is 0.4 mm away, to 0.011 mm),
// and too little for a long one, where a neighbour 0.4 mm away is as near as they ask. So
// `compareArcs` asks where the fit's own points are: `okf/experiments/option-1-spike.md`, "A fit
// on the circle of its reference", has the measures the tolerance comes from.

import Foundation
import SwiftDXF

extension PDF {
    /// How far, in millimetres on the paper, a point of a fit may be from the circle of a
    /// reference circle or arc for ``compareArcs(_:with:placedBy:within:onCircle:)`` to pair the
    /// two, where the caller gives no other figure.
    ///
    /// What the same circle is found apart by on the 326 paired sheets: where the reference is
    /// placed worst (0.18 mm for nine in ten of a sheet's circles) with the 0.02 mm a radius of
    /// Distiller's is out by, or the 0.12 mm Acrobat PDFWriter draws a circle small by with the
    /// 0.06 to 0.10 mm its sheets are placed within. A reference placed worse than those needs
    /// more, which is why the comparison takes it as a parameter.
    public static let onCircleTolerance = 0.2

    /// The greatest distance from a point of `fit` to the circle of `radius` about `centre`, in
    /// millimetres on the paper.
    ///
    /// A point of the fit at an angle `t` from the line through the two centres is
    /// `sqrt(r * r + d * d + 2 * r * d * cos(t))` from `centre`, for the fit's radius `r` and the
    /// distance `d` between the centres, which is greatest on that line on the fit's side and
    /// least on the other. So the answer is at an end of the fit or at one of those two points,
    /// where the fit reaches it; for a whole circle it is `d` and the difference of the radii
    /// together.
    public static func farthest(
        of fit: ArcFit, fromCircleAt centre: DXF.Point2, radius: Double
    ) -> Double {
        let dx: Double = fit.center.x - centre.x
        let dy: Double = fit.center.y - centre.y
        let apart: Double = (dx * dx + dy * dy).squareRoot()
        /// How far the fit's point at `degrees` is from the circle.
        func off(_ degrees: Double) -> Double {
            let point = fit.point(atDeg: degrees)
            let x: Double = point.x - centre.x
            let y: Double = point.y - centre.y
            return abs((x * x + y * y).squareRoot() - radius)
        }
        guard apart > 0 else { return abs(fit.radius - radius) }
        let away: Double = atan2(dy, dx) * 180 / Double.pi
        var turning = [away, away + 180]
        if fit.shape == .arc {
            let span = ArcSpan(from: fit.startDeg, to: fit.endDeg)
            turning.removeAll { Page.normalised($0 - fit.startDeg) > span.sweep }
            turning += [fit.startDeg, fit.endDeg]
        }
        return turning.map(off).max() ?? 0
    }
}
