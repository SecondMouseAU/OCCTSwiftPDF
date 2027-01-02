// Page+GridStartCircle.swift
// OCCTSwiftPDF
//
// A stroke of four curves whose start a driver rounded to the page's grid is read from where it
// ends: there it is a whole circle in a box of whole steps, however small, where the stroke as
// written is an arc of two of its curves and a spline of the rest (issue 139).

import Foundation

extension PDF.Page {
    /// How far the width of the circle's box may be from a whole number of steps of the page's
    /// grid, in steps.
    ///
    /// The driver's box is a whole number of device units to the four decimals its curves
    /// keep: 1.000 for every one of the 6,204 such strokes of the paired sheets.
    static let gridStartBoxSlack = 0.02

    /// The farthest a point of the stroke, read from its end, may be from the circle, as a
    /// share of the radius: a fifth of a per cent.
    ///
    /// A quarter circle drawn as one curve is 0.027 per cent of the radius off its circle.
    /// The driver's strokes in a box of one unit are within 0.031 per cent, with the four
    /// decimals their control points keep, and its larger circles within 0.09. A length will
    /// not do here: at a radius of 0.02 mm a square with rounded sides is within two
    /// thousandths of a millimetre of a circle.
    static let gridStartRoundness = 0.002

    /// Makes one whole circle of each subpath of four curves that ends within a rounding of
    /// the page's grid of its start and that, read from where it ends, is a circle in a box of
    /// a whole number of steps (issue 139).
    ///
    /// Acrobat PDFWriter draws a circle as four quarter curves that end on a half device unit
    /// and writes the `m` they start from as a whole number of units, half a unit along. The
    /// first curve keeps the control points of a quarter from the unrounded point. On a
    /// circle of three units or more the tolerances still take the four curves as one arc,
    /// which ``planGridGapCircles(_:)`` closes. On a circle in a box of one unit the start is
    /// a whole radius off: the stroke as written is 0.013 mm from its best circle at 300 to
    /// the inch, the tolerances take two of its curves as an arc of 107 degrees at 0.056 mm,
    /// and the rest is a spline; at 600 to the inch nothing is over the smallest radius and
    /// the four curves are one spline.
    ///
    /// Here the start is taken to be where the last curve ends, which is what the driver
    /// rounded, and the four curves are asked whole. The subpath is a circle where
    ///
    /// - the page has a grid (``PageGrid``), and the subpath is four curves and nothing else;
    /// - its start is off its end, by no more than ``gridGapSteps`` of the grid;
    /// - read from its end, one circle passes within the tolerance in force of every point
    ///   of it, and within ``gridStartRoundness`` of its radius, going once round and
    ///   closing;
    /// - the circle's box is a whole number of steps wide, to ``gridStartBoxSlack``, and one
    ///   step at least.
    ///
    /// The least radius is half a step of the grid the page shows, not
    /// ``PDF/ArcFitting/minimumRadius`` at its default or under it: the driver's smallest
    /// circle is in a box of one unit, 0.042 mm in radius at 300 to the inch and 0.021 at
    /// 600, and the grid is what says that so small a stroke is a circle. Where the caller
    /// has set that option over its default, it is asked as it is of every other fit, and a
    /// stroke whose circle is under it is left as it was read. The circle is fitted over the points of the stroke read
    /// from its end, so the rounded start is no point of it. The arcs the tolerances took of
    /// the subpath and the splines of the rest are given up. A subpath that is one circle
    /// already, one of which an ellipse took a part, and one with an arc that goes on in
    /// another subpath are left as they were read.
    func planGridStartCircles(
        _ options: PDF.ArcFitting, arcs: inout ArcPlan, curves plan: inout CurvePlan,
        grids: [[Double]], searched: [[Bool]], noise: CoordinateNoise
    ) {
        let transform = toPaper
        let scale = hypot(Double(transform.a), Double(transform.b))
        let step = PageGrid.step(of: paths, scale: scale)
        guard step > 0 else { return }
        let reach = Self.gridGapSteps * step
        // The box is asked of the circle, so the usual smallest radius is not asked of the
        // fit. One that the caller raised is: it says what the caller will not have.
        var free = options
        if options.minimumRadius <= PDF.ArcFitting().minimumRadius { free.minimumRadius = 0 }
        for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
            for (subpathIndex, subpath) in path.subpaths.enumerated()
            where searched[pathIndex][subpathIndex] {
                guard subpath.segments.count == 4, let last = subpath.segments.last,
                    subpath.segments.allSatisfy({ if case .curve = $0 { true } else { false } })
                else { continue }
                let apart = hypot(
                    Double(subpath.start.x) - Double(last.end.x),
                    Double(subpath.start.y) - Double(last.end.y))
                guard apart > 0, apart <= reach else { continue }
                let owner = arcs.owner[pathIndex][subpathIndex]
                var inside: [Int32: Int] = [:]
                for id in owner where id >= 0 { inside[id, default: 0] += 1 }
                let items = plan.items.isEmpty ? [:] : plan.items[pathIndex][subpathIndex]
                guard
                    inside.allSatisfy({
                        let placed = arcs.arcs[Int($0.key)]
                        return placed.segments == $0.value && !placed.arc.isCircle
                    }),
                    items.values.allSatisfy({ if case .spline = $0 { true } else { false } })
                else { continue }
                let grid = grids[pathIndex][subpathIndex]
                let sigma = noise.sigma(grid: grid).value
                guard
                    let circle = Self.gridStartCircle(
                        elements(of: subpath), step: step * scale, grid: grid, free)
                else { continue }
                arcs.release(arcs: Set(inside.keys), path: pathIndex, subpath: subpathIndex)
                if !plan.items.isEmpty { plan.items[pathIndex][subpathIndex] = [:] }
                let vertices = circle.range.map { circle.points[$0 * ArcElement.curveSamples] }
                arcs.add(
                    ArcPlan.Placed(
                        arc: circle, sources: [path.source],
                        lineWidth: path.lineWidth * 25.4 / 72, segments: circle.curves,
                        radiusSigma: RadiusUncertainty.of(
                            circle.circle, points: vertices, sigma: sigma)?.radius),
                    path: pathIndex, subpath: subpathIndex, range: circle.range)
            }
        }
    }

    /// The whole circle that the four curves `elements` are when read from where the last of
    /// them ends, in a box of a whole number of `step` millimetres, or `nil`.
    ///
    /// `options` has the smallest radius asked, 0 for none: the box is then the bound. A box
    /// must be one step at least, which is asked beside the whole number because a circle
    /// under a fiftieth of a step across is within ``gridStartBoxSlack`` of no steps at all.
    static func gridStartCircle(
        _ elements: [ArcElement], step: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> RecoveredArc? {
        guard let first = elements.first, let last = elements.last,
            case .curve(_, let one, let two, let end) = first
        else { return nil }
        var read = elements
        read[0] = .curve(last.end, one, two, end)
        guard
            case .feasible(let arc) = ArcRecovery.evaluate(
                read, read.map(\.samples), 0..<read.count, grid, options),
            arc.isCircle
        else { return nil }
        let across: Double = 2 * arc.circle.radius / step
        guard arc.maxResidual <= gridStartRoundness * arc.circle.radius, across.rounded() >= 1,
            abs(across - across.rounded()) <= gridStartBoxSlack,
            !ArcRecovery.isTooFlat(radius: arc.circle.radius, sweep: arc.sweep, options)
        else { return nil }
        return arc
    }
}
