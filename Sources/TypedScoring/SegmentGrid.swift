// SegmentGrid.swift
// TypedScoring
//
// A grid over the pieces of many curves, to find those near a point.

import simd

/// The pieces of a list of curves in square cells, each piece in the cell of its middle.
public struct SegmentGrid: Sendable {
    private struct Segment: Sendable {
        var from: SIMD2<Double>
        var direction: SIMD2<Double>
        var length: Double
        var owner: Int32
    }

    private var segments: [Segment] = []
    private var cells: [Int64: [Int32]] = [:]
    private let cell: Double
    /// Half the longest piece: how far a piece reaches from the cell its middle is in.
    private var reach: Double = 0

    /// A grid over `curves`, whose pieces answer with the curve's place in the list.
    public init(_ curves: [SampledCurve], cell: Double = 1) {
        self.cell = cell
        for (owner, curve) in curves.enumerated() {
            for piece in curve.pieces {
                let index = Int32(segments.count)
                segments.append(
                    Segment(
                        from: piece.mid - piece.direction * (piece.length / 2),
                        direction: piece.direction, length: piece.length, owner: Int32(owner)))
                reach = max(reach, piece.length / 2)
                cells[key(column(piece.mid.x), column(piece.mid.y)), default: []].append(index)
            }
        }
    }

    private func column(_ value: Double) -> Int { Int((value / cell).rounded(.down)) }

    private func key(_ x: Int, _ y: Int) -> Int64 {
        (Int64(x) << 32) ^ (Int64(y) & 0xffff_ffff)
    }

    /// Calls `body` with the curve and distance of every piece within `radius` of `point` whose
    /// direction is within the angle of `direction` that `cosGate` is the cosine of.
    ///
    /// Either sense of a direction counts. A `nil` direction takes every piece.
    public func visit(
        near point: SIMD2<Double>, direction: SIMD2<Double>?, radius: Double, cosGate: Double,
        _ body: (Int, Double) -> Void
    ) {
        let far = radius + reach
        let lowX = column(point.x - far)
        let highX = column(point.x + far)
        let lowY = column(point.y - far)
        let highY = column(point.y + far)
        for x in lowX...highX {
            for y in lowY...highY {
                guard let list = cells[key(x, y)] else { continue }
                for index in list {
                    let segment = segments[Int(index)]
                    if let direction, abs(simd_dot(direction, segment.direction)) < cosGate {
                        continue
                    }
                    let along = min(
                        max(simd_dot(point - segment.from, segment.direction), 0), segment.length)
                    let distance = simd_length(point - segment.from - segment.direction * along)
                    if distance <= radius { body(Int(segment.owner), distance) }
                }
            }
        }
    }

    /// The distance from `point` to the nearest piece within `radius`, or `nil`.
    public func nearest(to point: SIMD2<Double>, within radius: Double) -> Double? {
        var best: Double?
        visit(near: point, direction: nil, radius: radius, cosGate: 0) { _, distance in
            if distance < (best ?? .infinity) { best = distance }
        }
        return best
    }
}
