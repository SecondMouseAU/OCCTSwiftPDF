// DeviationHistogram.swift
// TypedScoring
//
// Distances gathered over many pairs, in fixed bins so that percentiles cost no memory.

/// A histogram of distances in bins of 0.0005 mm up to 2 mm.
public struct DeviationHistogram: Sendable {
    public static let step = 0.0005
    private var bins = [Double](repeating: 0, count: 4001)
    public private(set) var total: Double = 0
    public private(set) var maximum: Double = 0

    public init() {}

    public mutating func add(_ distance: Double, weight: Double = 1) {
        bins[min(bins.count - 1, Int(distance / Self.step))] += weight
        total += weight
        maximum = max(maximum, distance)
    }

    public mutating func add(_ other: DeviationHistogram) {
        for index in bins.indices { bins[index] += other.bins[index] }
        total += other.total
        maximum = max(maximum, other.maximum)
    }

    /// The upper edge of the bin that holds the point `share` of the weight (0 to 1) lies below.
    public func percentile(_ share: Double) -> Double {
        guard total > 0 else { return 0 }
        var seen = 0.0
        for (index, weight) in bins.enumerated() {
            seen += weight
            if seen >= total * share { return Double(index + 1) * Self.step }
        }
        return maximum
    }

    /// The distance of each piece of `curves` from `grid`, weighted by its length, where the
    /// nearest is within `cap`; returns the length with none, which is something else.
    @discardableResult
    public mutating func measure(
        _ curves: [SampledCurve], from grid: SegmentGrid, cap: Double = 1
    ) -> Double {
        var far = 0.0
        for curve in curves {
            for piece in curve.pieces {
                if let distance = grid.nearest(to: piece.mid, within: cap) {
                    add(distance, weight: piece.length)
                } else {
                    far += piece.length
                }
            }
        }
        return far
    }
}
