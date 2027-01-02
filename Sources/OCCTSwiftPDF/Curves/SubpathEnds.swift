// SubpathEnds.swift
// OCCTSwiftPDF
//
// The Bezier curves a page's subpaths start and end with, by where they are, so that a curve can
// be asked what carries it on past the end of its own subpath. A writer cuts one curve of the
// drawing into several strokes, where it changes from a visible line to a hidden one, say, and
// each stroke is a subpath of its own.

import Foundation

struct SubpathEnds: Sendable {
    /// A curve at the start or the end of a subpath.
    struct End: Sendable {
        var path: Int
        var subpath: Int
        /// Whether it is the subpath's first curve, met at its start, or its last, met at its
        /// end.
        var atStart: Bool
        var element: ArcElement

        var point: SIMD2<Double> { atStart ? element.start : element.end }
    }

    /// The side of a cell of the grid the ends are kept in, in millimetres on the paper: no less
    /// than the farthest two ends that meet may be apart.
    static let cell = 0.25

    private var cells: [SIMD2<Int>: [End]] = [:]

    /// The cell a point falls in, or `nil` for a point that is not finite or is too far out for
    /// the grid (beyond a billion cells from the origin): such a point meets nothing.
    private static func key(_ point: SIMD2<Double>) -> SIMD2<Int>? {
        let x = (point.x / cell).rounded(.down)
        let y = (point.y / cell).rounded(.down)
        guard x.isFinite, y.isFinite, abs(x) < 1e9, abs(y) < 1e9 else { return nil }
        return SIMD2(Int(x), Int(y))
    }

    mutating func add(_ end: End) {
        guard let key = Self.key(end.point) else { return }
        cells[key, default: []].append(end)
    }

    /// The curves that start or end within `distance` (at most ``cell``) of `point`, other than
    /// the end `atStart` of the subpath `subpath` of `path` itself.
    func meeting(
        _ point: SIMD2<Double>, within distance: Double, path: Int, subpath: Int, atStart: Bool
    ) -> [End] {
        guard let centre = Self.key(point) else { return [] }
        var found: [End] = []
        for dx in -1...1 {
            for dy in -1...1 {
                for end in cells[SIMD2(centre.x + dx, centre.y + dy)] ?? []
                where !(end.path == path && end.subpath == subpath && end.atStart == atStart)
                    && ArcRecovery.distance(end.point, point) <= distance
                {
                    found.append(end)
                }
            }
        }
        return found
    }
}

extension PDF.Page {
    /// The curves the subpaths recovery looks in start and end with.
    func subpathEnds(searched: [[Bool]]) -> SubpathEnds {
        var ends = SubpathEnds()
        for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
            for (subpathIndex, subpath) in path.subpaths.enumerated()
            where searched[pathIndex][subpathIndex] {
                // A point the subpath repeats at its start or its end is a vertex written twice
                // and no element (``DrawnElements``): the curve next to it is what the subpath
                // starts or ends with.
                let drawn = elements(of: subpath).filter { !$0.isPoint }
                guard let first = drawn.first, let last = drawn.last else { continue }
                if first.isCurve {
                    ends.add(
                        SubpathEnds.End(
                            path: pathIndex, subpath: subpathIndex, atStart: true, element: first))
                }
                if last.isCurve {
                    ends.add(
                        SubpathEnds.End(
                            path: pathIndex, subpath: subpathIndex, atStart: false, element: last))
                }
            }
        }
        return ends
    }
}
