// Page+GridGapCircle.swift
// OCCTSwiftPDF
//
// A stroke of curves that goes once round and ends a step of the page's grid from where it
// starts is a whole circle whose start the driver rounded, not an arc with a gap (issue 138).

import Foundation

extension PDF.Page {
    /// The farthest apart, in steps of the page's grid, that the two ends of a whole circle
    /// may be written, as a distance.
    ///
    /// The driver's start is half a step from the end of its last curve along one axis, in
    /// every one of the 18,394 such circles of the paired sheets, and never along both. The
    /// hundredth over is for the thousandth of a point the grid is read to.
    static let gridGapSteps = 0.51

    /// The most of the turn, in radians, that such a circle may lack: 20 degrees.
    ///
    /// The driver's smallest circle that the tolerances read whole is in a box of three
    /// steps, and half a step subtends 18.7 degrees on it; a larger circle lacks less. So
    /// the bound is on what the driver can write, and a tiny arc whose opening happens to be
    /// under half a step (one of 280 degrees a tenth of a millimetre across) is no circle.
    static let gridGapMaximumLacking = 20 * Double.pi / 180

    /// The share by which the sweep a run lacks of the whole turn may be over what the gap
    /// between its ends subtends at the centre of its circle.
    ///
    /// The two are one angle where both ends are on the circle. They are within the
    /// tolerance of it, and a start that was moved along the tangent is off it by the square
    /// of the gap over twice the radius, so the two differ a little: the sweep lacking is
    /// 0.983 to 1.002 of what the gap subtends over the 18,394 such circles of the paired
    /// sheets.
    static let gridGapSlack = 0.1

    /// Makes a whole circle of each arc of `arcs` that is the whole of a subpath of curves
    /// alone and whose two ends are within a rounding of the page's grid of each other
    /// (issue 138).
    ///
    /// Acrobat PDFWriter draws a circle as four curves that end on a half device unit, and
    /// writes the `m` they start from as a whole number of units, half a unit along. The run
    /// then sweeps 341 to 359.7 degrees with its ends 0.02 or 0.04 mm apart, and the closing
    /// test of arc recovery (359 degrees, and ends within twice the tolerance) reads an `ARC`
    /// with a gap no device shows. Here the gap is judged by the grid the page shows
    /// (``PageGrid``), not by a length: an arc is a circle where
    ///
    /// - it is all that its subpath draws, and every segment of it is a curve;
    /// - the subpath's start and end are no further apart than ``gridGapSteps`` of the
    ///   page's grid;
    /// - the sweep it lacks is no more than that gap subtends on its circle, by
    ///   ``gridGapSlack``, so it goes once round and is no short arc between two near
    ///   points, and no more than ``gridGapMaximumLacking``.
    ///
    /// The circle is the arc's own: the fit over all its points, which passed the tolerance
    /// the arc was taken by. Nothing is fitted again and nothing is released. A page that
    /// shows no grid is left as it was read, as is an arc joined across strokes, one with a
    /// chord in it, and one whose subpath draws anything else (a stroke closed by `h` has
    /// its closing line as a segment, and is a circle by the closing test already).
    func planGridGapCircles(_ arcs: inout ArcPlan) {
        let transform = toPaper
        let scale = (transform.a * transform.a + transform.b * transform.b).squareRoot()
        let step = PageGrid.step(of: paths, scale: scale)
        guard step > 0 else { return }
        let reach = Self.gridGapSteps * step
        for (pathIndex, path) in paths.enumerated() {
            for (subpathIndex, subpath) in path.subpaths.enumerated() {
                let owner = arcs.owner[pathIndex][subpathIndex]
                guard let id = owner.first, id >= 0, owner.allSatisfy({ $0 == id }),
                    let last = subpath.segments.last
                else { continue }
                let placed = arcs.arcs[Int(id)]
                let arc = placed.arc
                // The arc has no more segments than this subpath gives it: it is not joined
                // from another stroke.
                let curves = subpath.segments.filter {
                    if case .curve = $0 { true } else { false }
                }
                let apart = hypot(subpath.start.x - last.end.x, subpath.start.y - last.end.y)
                guard !arc.isCircle, arc.lines == 0, placed.segments == curves.count,
                    apart <= reach
                else { continue }
                let gap = apart * scale
                let subtended = 2 * asin(min(1, gap / (2 * arc.circle.radius)))
                let lacking = 2 * Double.pi - abs(arc.sweep)
                guard lacking <= subtended * (1 + Self.gridGapSlack),
                    lacking <= Self.gridGapMaximumLacking
                else { continue }
                arcs.arcs[Int(id)].arc.isCircle = true
            }
        }
    }
}
