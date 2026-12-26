// ReferenceSides.swift
// OCCTSwiftPDF
//
// Spike tooling: whether the reference has straight sides where a fit was made from chords. A
// closed stroke of a few chords can be a polygon the drawing has, and a `CIRCLE` read from it is
// then wrong however near a reference circle it lies (issue 115): the reference's `LINE`s at the
// same place say so. `compareArcs` counts them for each fit that came from chords.

import Foundation
import SwiftDXF

extension PDF {
    /// The straight sides the reference has on the circle of a fit that came from chords.
    public struct ReferenceSides: Sendable, Equatable {
        /// The reference's `LINE`s and straight sides of polylines with both ends on the fit's
        /// circle, each about as long as one chord of the fit.
        public var count: Int
        /// The share of the fit's chords that have such a side, from 0 to 1.
        public var share: Double

        /// No side: also what a fit from curves has, which is not asked.
        public static let none = ReferenceSides(count: 0, share: 0)

        /// The reference has a polygon at the fit: more than half of its chords have a side.
        public var isPolygon: Bool { share > 0.5 }
    }

    /// The straight lines of a reference, placed on the paper, by where their middles are.
    struct ReferenceLines: Sendable {
        /// The two ends of a line.
        struct Line: Sendable {
            var a: DXF.Point2
            var b: DXF.Point2
        }

        let lines: [Line]
        private var cells: [Int64: [Int]] = [:]
        private static let cell = 1.0

        /// The `LINE`s of `reference` and the sides of its polylines that have no bulge.
        init(_ reference: DXF.Drawing, placedBy placement: Similarity) {
            var found: [Line] = []
            func add(_ a: DXF.Point, _ b: DXF.Point) {
                let first = placement.apply(DXF.Point2(a.x, a.y))
                let second = placement.apply(DXF.Point2(b.x, b.y))
                guard first.x.isFinite, first.y.isFinite, second.x.isFinite, second.y.isFinite
                else { return }
                found.append(Line(a: first, b: second))
            }
            for entity in reference.entities {
                switch entity {
                case .line(let a, let b, _, _):
                    add(a, b)
                case .polyline(let vertices, let closed, _, _):
                    let ring = closed && vertices.count >= 2 ? vertices + [vertices[0]] : vertices
                    for (v, w) in zip(ring, ring.dropFirst()) where abs(v.bulge) < 1e-12 {
                        add(v.point, w.point)
                    }
                default: break
                }
            }
            lines = found
            for (position, line) in found.enumerated() {
                guard let x = SegmentIndex.cellIndex((line.a.x + line.b.x) / 2, cell: Self.cell),
                    let y = SegmentIndex.cellIndex((line.a.y + line.b.y) / 2, cell: Self.cell)
                else { continue }
                cells[SegmentIndex.key(x, y), default: []].append(position)
            }
        }

        /// The positions in ``lines`` of every line whose middle is within `reach` of `centre`
        /// along both axes, and possibly of others.
        private func near(_ centre: DXF.Point2, reach: Double) -> [Int] {
            guard
                let x0 = SegmentIndex.cellIndex(centre.x - reach, cell: Self.cell),
                let x1 = SegmentIndex.cellIndex(centre.x + reach, cell: Self.cell),
                let y0 = SegmentIndex.cellIndex(centre.y - reach, cell: Self.cell),
                let y1 = SegmentIndex.cellIndex(centre.y + reach, cell: Self.cell)
            else { return [] }
            // A circle whose box has more cells than there are lines is asked of every line.
            guard Double(x1 - x0 + 1) * Double(y1 - y0 + 1) <= Double(lines.count) else {
                return Array(lines.indices)
            }
            var found: [Int] = []
            for x in x0...x1 {
                for y in y0...y1 { found += cells[SegmentIndex.key(x, y)] ?? [] }
            }
            return found
        }

        /// The sides the reference has on the circle of the radius of `fit` about `centre`.
        ///
        /// A side is a line with both ends within ``PDF/sideTolerance(radius:within:)`` of that
        /// circle, its middle at the fit's angles, that is from half to one and a half times as
        /// long, in angle, as a chord of the fit: a line across the circle is none. The share
        /// counts each chord's place once, so a side drawn twice is one: sides whose middles are
        /// less than half a chord apart in angle are at one place, wherever the polygon's
        /// corners are. The fit's own centre, or
        /// that of the reference it is matched with, which leaves the placement out.
        func sides(of fit: ArcFit, about centre: DXF.Point2, within tolerance: Double)
            -> ReferenceSides
        {
            guard fit.segments > 0, fit.radius.isFinite, fit.radius > 0, fit.sweepDeg > 0 else {
                return .none
            }
            let step: Double = fit.sweepDeg / Double(fit.segments)
            let near = PDF.sideTolerance(radius: fit.radius, within: tolerance)
            var middles: [Double] = []
            for position in self.near(centre, reach: fit.radius + near) {
                let line = lines[position]
                let first: Double = centre.distance(to: line.a)
                let second: Double = centre.distance(to: line.b)
                guard abs(first - fit.radius) <= near, abs(second - fit.radius) <= near else {
                    continue
                }
                let from: Double = atan2(line.a.y - centre.y, line.a.x - centre.x) * 180 / .pi
                let to: Double = atan2(line.b.y - centre.y, line.b.x - centre.x) * 180 / .pi
                var turn: Double = Page.normalised(to - from)
                var start = from
                if turn > 180 {
                    turn = 360 - turn
                    start = to
                }
                guard turn >= step / 2, turn <= step * 1.5 else { continue }
                let along: Double = Page.normalised(start + turn / 2 - fit.startDeg)
                guard fit.shape == .circle || along <= fit.sweepDeg else { continue }
                middles.append(along)
            }
            // The chords that have a side: the sides whose middles are less than half a chord
            // apart are at one chord, whatever angle the polygon's corners are at. Counted from
            // the widest gap between two middles, so that a place across 0 degrees is one.
            middles.sort()
            var places = 0
            if let first = middles.first, let last = middles.last {
                var widest = first + 360 - last
                var from = 0
                for (place, pair) in zip(middles, middles.dropFirst()).enumerated()
                where pair.1 - pair.0 > widest {
                    widest = pair.1 - pair.0
                    from = place + 1
                }
                var before = -Double.infinity
                for place in 0..<middles.count {
                    let turned = (from + place) % middles.count
                    let middle = middles[turned] + (turned < from ? 360 : 0)
                    if middle - before >= step / 2 {
                        places += 1
                        before = middle
                    }
                }
            }
            return ReferenceSides(
                count: middles.count,
                share: Double(min(places, fit.segments)) / Double(fit.segments))
        }
    }

    /// How far, in millimetres on the paper, an end of a reference line may be from the circle of
    /// a fit for the line to be a side of a polygon there (``ReferenceSides``).
    ///
    /// An eighth of the radius and no less than 0.02 mm, which is a step of the finest grid a
    /// polygon was found on, and no more than `tolerance`, which is what the placement leaves.
    /// The corners of a hexagon drawn round a circle are 15 per cent of the radius outside it, so
    /// an eighth keeps the sides of that hexagon off the circle inside it where the circle is
    /// more than 0.16 mm in radius. The corners of a polygon of seven sides or more are within
    /// an eighth (11 per cent at seven), so a circle of chords inside one would have its sides.
    static func sideTolerance(radius: Double, within tolerance: Double) -> Double {
        min(tolerance, max(radius / 8, 0.02))
    }
}
