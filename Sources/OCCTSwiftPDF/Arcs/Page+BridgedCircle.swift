// Page+BridgedCircle.swift
// OCCTSwiftPDF
//
// An arc whose strokes make a closed loop in the file, with nothing between its two ends but a
// straight piece of curve one step of the page's grid long, is a whole circle: the piece is what
// the grid left of a short piece of the circle, not a flat (issue 148).

import Foundation

extension PDF.Page {
    /// How much longer than a step of the page's grid, in page units, a piece between the two
    /// ends of an arc may be: the thousandth of a point a coordinate is written to.
    ///
    /// A step along an axis whose grid sits half a thousandth off (``PageGrid``) is written a
    /// thousandth long or short.
    static let bridgeSlack = 0.001

    /// Makes a whole circle of each arc of curves whose strokes close on themselves in the
    /// file with nothing but a straight piece of curve, one step of the page's grid long,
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
    /// - every segment of those subpaths that is not the arc's is a curve that no other fit
    ///   took, no longer than a step of the grid, with its control points on the line of
    ///   its chord and no further than a step past its ends;
    /// - the arc's two ends are no further apart than a step, and the sweep it lacks is no
    ///   more than those pieces subtend on its circle, by ``gridGapSlack``, nor more than
    ///   ``gridGapMaximumLacking``.
    ///
    /// The circle is the arc's own fit, and the pieces become part of it: they are no entity
    /// of their own. A straight segment (`l`) between the ends is a flat and is left one, with
    /// the arc beside it, whatever its length.
    func planBridgedCircles(_ arcs: inout ArcPlan, curves plan: inout CurvePlan) {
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
                let bridges = bridges(of: id, in: loop, arcs: arcs, curves: plan, reach: reach),
                !bridges.isEmpty
            else { continue }
            let gap = hypot(first.x - last.x, first.y - last.y)
            let subtended = bridges.reduce(0.0) {
                $0 + 2 * asin(min(1, $1.length * scale / (2 * arc.circle.radius)))
            }
            let lacking = 2 * Double.pi - abs(arc.sweep)
            guard gap <= reach * scale, lacking <= subtended * (1 + Self.gridGapSlack),
                lacking <= Self.gridGapMaximumLacking
            else { continue }
            for bridge in bridges {
                arcs.owner[bridge.path][bridge.subpath][bridge.index] = id
                if !plan.items.isEmpty {
                    plan.items[bridge.path][bridge.subpath][bridge.index] = nil
                }
            }
            arcs.arcs[Int(id)].arc.isCircle = true
            arcs.arcs[Int(id)].arc.curves += bridges.count
            arcs.arcs[Int(id)].segments += bridges.count
        }
    }

    /// Whether the subpaths `loop` make one closed loop as the file has them: every end of
    /// one is, to the last decimal, an end of one other, or its own other end.
    private func closes(_ loop: [(path: Int, subpath: Int)]) -> Bool {
        var ends: [SIMD2<Double>: Int] = [:]
        for place in loop {
            let subpath = paths[place.path].subpaths[place.subpath]
            guard let last = subpath.segments.last else { return false }
            ends[SIMD2(Double(subpath.start.x), Double(subpath.start.y)), default: 0] += 1
            ends[SIMD2(Double(last.end.x), Double(last.end.y)), default: 0] += 1
        }
        return ends.values.allSatisfy { $0 == 2 }
    }

    /// A segment between the two ends of an arc, and its length in page units.
    private struct Bridge {
        var path: Int
        var subpath: Int
        var index: Int
        var length: Double
    }

    /// The segments of the subpaths `loop` that are not those of the arc `id`, or `nil` where
    /// one of them is not a straight piece of curve, of some length and no longer than
    /// `reach`, that no arc and no ellipse took.
    private func bridges(
        of id: Int32, in loop: [(path: Int, subpath: Int)], arcs: ArcPlan, curves plan: CurvePlan,
        reach: Double
    ) -> [Bridge]? {
        var found: [Bridge] = []
        for place in loop {
            let subpath = paths[place.path].subpaths[place.subpath]
            var from = subpath.start
            for (index, segment) in subpath.segments.enumerated() {
                defer { from = segment.end }
                let owner = arcs.owner[place.path][place.subpath][index]
                if owner == id { continue }
                guard owner < 0, case .curve(let one, let two, let end) = segment else {
                    return nil
                }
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
                found.append(
                    Bridge(path: place.path, subpath: place.subpath, index: index, length: length))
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
