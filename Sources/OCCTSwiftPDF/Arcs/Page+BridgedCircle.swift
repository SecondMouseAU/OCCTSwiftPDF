// Page+BridgedCircle.swift
// OCCTSwiftPDF
//
// An arc whose strokes make a closed loop in the file, with nothing between its two ends but one
// straight piece of curve one step of the page's grid long, is a whole circle: the piece is what
// the grid left of a short piece of the circle, not a flat (issue 148), where the loop is cut as
// a circle is cut (issue 164).

import Foundation

extension PDF.Page {
    /// How much longer than a step of the page's grid, in page units, a piece between the two
    /// ends of an arc may be: the thousandth of a point a coordinate is written to.
    ///
    /// A step along an axis whose grid sits half a thousandth off (``PageGrid``) is written a
    /// thousandth long or short.
    static let bridgeSlack = 0.001

    /// How far, in millimetres on the paper, an end of the piece may be from the end of the arc
    /// it joins: the two are one point of the file, placed by the same transform.
    static let bridgeEndSlack = 1e-9

    /// Makes a whole circle of each arc of curves whose strokes close on themselves in the
    /// file with nothing but one straight piece of curve, one step of the page's grid long,
    /// between the arc's two ends (issue 148).
    ///
    /// Acrobat Distiller draws some circles as two half strokes that meet exactly, one of
    /// which starts and ends with a `c` operator one device step long whose control points
    /// lie on its two ends: a piece of the circle too short for the grid to bend. The
    /// tolerances take one of the two pieces into the arc, the arc joined from the two
    /// strokes then lacks the other (2.2 degrees at a radius of 0.55 mm), and the closing
    /// test of arc recovery reads an `ARC` with a gap of one step where the file has a closed
    /// loop. An arc is a circle here where
    ///
    /// - the page has a grid (``PageGrid``), and the arc has no chord in it;
    /// - the subpaths it is in end on each other exactly, so that they make one closed loop;
    /// - one segment of those subpaths, and only one, is not the arc's: a curve that no other
    ///   fit took, no longer than a step of the grid, with its control points on the line of
    ///   its chord and no further than a step past its ends;
    /// - that piece runs from one end of the arc to the other;
    /// - the arc is short of a whole turn, by no more than ``gridGapMaximumLacking``;
    /// - with ``PDF/ArcFitting/closedCurvePieces`` in `options`, the loop is cut as a
    ///   circle is cut (``isCutAsCircle(_:bridge:about:step:_:)``, issue 164).
    ///
    /// So the piece's two ends are points the circle was fitted over, within the fit's own
    /// residual of it, and the sweep the arc lacks is what the piece subtends: neither is
    /// asked again. The circle is the arc's own fit, and the piece becomes part of it: it is
    /// no entity of its own. A straight segment (`l`) between the ends is a flat and is left
    /// to arc recovery, which may or may not have taken it; a notch or a spur of several
    /// pieces is more than one segment and is left as read.
    func planBridgedCircles(
        _ options: PDF.ArcFitting, _ arcs: inout ArcPlan, curves plan: inout CurvePlan
    ) {
        let transform = toPaper
        let scale = hypot(Double(transform.a), Double(transform.b))
        let step = PageGrid.step(of: paths, scale: scale)
        guard step > 0 else { return }
        let reach = step + Self.bridgeSlack + 1e-9
        // The subpaths each open arc of curves is in.
        var places: [Int32: [(path: Int, subpath: Int)]] = [:]
        for (pathIndex, path) in paths.enumerated() {
            for subpathIndex in path.subpaths.indices {
                for id in Set(arcs.owner[pathIndex][subpathIndex]) where id >= 0 {
                    let arc = arcs.arcs[Int(id)].arc
                    if !arc.isCircle, arc.lines == 0 {
                        places[id, default: []].append((pathIndex, subpathIndex))
                    }
                }
            }
        }
        for (id, loop) in places.sorted(by: { $0.key < $1.key }) {
            let arc = arcs.arcs[Int(id)].arc
            guard let first = arc.points.first, let last = arc.points.last,
                closes(loop),
                let bridge = bridge(of: id, in: loop, arcs: arcs, curves: plan, reach: reach)
            else { continue }
            // The piece runs between the arc's two ends, either way round.
            let from = bridge.from.applying(transform)
            let to = bridge.to.applying(transform)
            let joins =
                (Self.isSame(from, first) && Self.isSame(to, last))
                || (Self.isSame(from, last) && Self.isSame(to, first))
            let lacking = 2 * Double.pi - abs(arc.sweep)
            guard joins, lacking >= 0, lacking <= Self.gridGapMaximumLacking else { continue }
            // Nothing of the plan is changed before this: an arc that is refused is the arc
            // and the piece it was, the read with `bridgedCircles` off.
            if options.closedCurvePieces {
                guard
                    isCutAsCircle(
                        loop, bridge: bridge, about: arc.circle, step: step * scale, options)
                else { continue }
            }
            arcs.owner[bridge.path][bridge.subpath][bridge.index] = id
            if !plan.items.isEmpty {
                plan.items[bridge.path][bridge.subpath][bridge.index] = nil
            }
            arcs.arcs[Int(id)].arc.isCircle = true
            arcs.arcs[Int(id)].arc.curves += 1
            arcs.arcs[Int(id)].segments += 1
        }
    }

    /// Whether the loop `loop` is cut as a circle is cut, where `bridge` is its piece between
    /// the two ends of the arc on `circle` (issue 164).
    ///
    /// The arc is what the tolerances of arc recovery took, and at a few steps of radius
    /// they take all of a polygon with rounded corners but one of its sides. So the loop is
    /// asked how it is cut, as a closed stroke of curves is (``ClosedCurvePieces``), about
    /// the arc's circle and with the page's grid of `step` millimetres as the file's
    /// rounding. The piece must be a hook of that cut, so under a third of the loop's
    /// longest chord: a piece that is not is a side that happens to be one step. And the
    /// loop must have no more than two hooks, its other curves each of one sweep.
    private func isCutAsCircle(
        _ loop: [(path: Int, subpath: Int)], bridge: Bridge, about circle: Circle, step: Double,
        _ options: PDF.ArcFitting
    ) -> Bool {
        guard let ring = ring(loop) else { return false }
        let pieces = ClosedCurvePieces(
            ring.filter { !$0.isPoint }, about: circle, step: step, tolerance: options.tolerance)
        let transform = toPaper
        let from = bridge.from.applying(transform)
        let to = bridge.to.applying(transform)
        let chord = hypot(Double(to.x) - Double(from.x), Double(to.y) - Double(from.y))
        let allowed = max(options.tolerance, options.relativeTolerance * circle.radius)
        let bound = max(allowed, 3.5 * step / 12.0.squareRoot())
        return chord <= pieces.hookLimit && pieces.isCut(bound: bound, radius: circle.radius)
    }

    /// The segments of the subpaths `loop`, in millimetres on the paper, in the order of the
    /// one ring they make and all the same way round, or `nil` where they make none.
    ///
    /// A subpath that the file draws against the one before it is turned round, so that
    /// every curve sweeps the same way about the centre.
    private func ring(_ loop: [(path: Int, subpath: Int)]) -> [ArcElement]? {
        var left = loop.map { paths[$0.path].subpaths[$0.subpath] }
        guard let first = left.first, var end = first.segments.last?.end else { return nil }
        left.removeFirst()
        var ring = elements(of: first)
        while !left.isEmpty {
            if let next = left.firstIndex(where: { $0.start == end }) {
                let subpath = left.remove(at: next)
                guard let last = subpath.segments.last else { return nil }
                ring += elements(of: subpath)
                end = last.end
            } else if let next = left.firstIndex(where: { $0.segments.last?.end == end }) {
                let subpath = left.remove(at: next)
                ring += elements(of: subpath).reversed().map(Self.turnedRound)
                end = subpath.start
            } else {
                return nil
            }
        }
        return ring
    }

    /// The element `element` drawn from its end to its start.
    private static func turnedRound(_ element: ArcElement) -> ArcElement {
        switch element {
        case .line(let from, let to): .line(to, from)
        case .curve(let from, let one, let two, let to): .curve(to, two, one, from)
        }
    }

    /// Whether `point`, placed on the paper, is the point `other` of an arc.
    private static func isSame(_ point: CGPoint, _ other: SIMD2<Double>) -> Bool {
        hypot(Double(point.x) - other.x, Double(point.y) - other.y) <= bridgeEndSlack
    }

    /// Whether the subpaths `loop` make one closed loop as the file has them: every end of
    /// one is, to the last decimal, an end of one other, or its own other end, and they are
    /// one ring and not several.
    private func closes(_ loop: [(path: Int, subpath: Int)]) -> Bool {
        var ends: [SIMD2<Double>: Int] = [:]
        var links: [(SIMD2<Double>, SIMD2<Double>)] = []
        for place in loop {
            let subpath = paths[place.path].subpaths[place.subpath]
            guard let last = subpath.segments.last else { return false }
            let start = SIMD2(Double(subpath.start.x), Double(subpath.start.y))
            let end = SIMD2(Double(last.end.x), Double(last.end.y))
            ends[start, default: 0] += 1
            ends[end, default: 0] += 1
            links.append((start, end))
        }
        guard let seed = links.first, ends.values.allSatisfy({ $0 == 2 }) else { return false }
        // One ring: from one subpath every other is reached through the ends they share.
        var reached: Set<SIMD2<Double>> = [seed.0, seed.1]
        var grew = true
        while grew {
            grew = false
            for link in links where reached.contains(link.0) != reached.contains(link.1) {
                reached.insert(link.0)
                reached.insert(link.1)
                grew = true
            }
        }
        return reached.count == ends.count
    }

    /// The segment between the two ends of an arc: where it is, and its two ends in page
    /// units.
    private struct Bridge {
        var path: Int
        var subpath: Int
        var index: Int
        var from: CGPoint
        var to: CGPoint
    }

    /// The one segment of the subpaths `loop` that the arc `id` did not take.
    ///
    /// It is `nil` where there is none, where there are more, or where it is not a straight
    /// piece of curve, of some length and no longer than `reach`, that no arc and no ellipse
    /// took.
    private func bridge(
        of id: Int32, in loop: [(path: Int, subpath: Int)], arcs: ArcPlan, curves plan: CurvePlan,
        reach: Double
    ) -> Bridge? {
        var found: Bridge?
        for place in loop {
            let subpath = paths[place.path].subpaths[place.subpath]
            var from = subpath.start
            for (index, segment) in subpath.segments.enumerated() {
                defer { from = segment.end }
                let owner = arcs.owner[place.path][place.subpath][index]
                if owner == id { continue }
                guard found == nil, owner < 0, case .curve(let one, let two, let end) = segment
                else { return nil }
                // What the curve plan made of it must be the piece alone, as a spline.
                if !plan.items.isEmpty {
                    let items = plan.items[place.path][place.subpath]
                    for (start, item) in items where item.range.contains(index) {
                        guard case .spline = item, start == index, item.range.count == 1 else {
                            return nil
                        }
                    }
                }
                let length = hypot(Double(end.x) - Double(from.x), Double(end.y) - Double(from.y))
                guard length > 0, length <= reach,
                    Self.isAlongChord(one, from: from, to: end, reach: reach),
                    Self.isAlongChord(two, from: from, to: end, reach: reach)
                else { return nil }
                found = Bridge(
                    path: place.path, subpath: place.subpath, index: index, from: from, to: end)
            }
        }
        return found
    }

    /// Whether the control point `point` lies on the line of the chord from `from` to `to`,
    /// to the thousandth of a point a coordinate is written to, and no further than `reach`
    /// past either end of it.
    ///
    /// The file's pieces have their control points on an end of the chord, or one step past
    /// it along the chord's line: the grid has no point between two that are a step apart.
    private static func isAlongChord(
        _ point: CGPoint, from: CGPoint, to: CGPoint, reach: Double
    ) -> Bool {
        let chord = SIMD2(Double(to.x) - Double(from.x), Double(to.y) - Double(from.y))
        let offset = SIMD2(Double(point.x) - Double(from.x), Double(point.y) - Double(from.y))
        let length = (chord.x * chord.x + chord.y * chord.y).squareRoot()
        let along = (offset.x * chord.x + offset.y * chord.y) / length
        let across = abs(offset.x * chord.y - offset.y * chord.x) / length
        return across <= bridgeSlack && along >= -reach && along <= length + reach
    }
}
