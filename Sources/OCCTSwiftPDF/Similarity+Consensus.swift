// Similarity+Consensus.swift
// OCCTSwiftPDF
//
// Spike tooling: every placement that the texts two drawings have in common agree on, and not
// only the one most of them do. The texts of a sheet stand a millimetre or two apart in the two
// files (each format places a text by another point of it), so the anchors that agree with a
// wrong placement can outnumber those that agree with the right one by one or two, and the
// geometry is then asked which it is (issue 142).

import Foundation
import SwiftDXF

extension PDF.Similarity {
    /// A placement that two or more anchors agree on.
    struct Consensus {
        /// The similarity fitted to the two anchors that were tried first of those that gave
        /// this agreement.
        var fit: PDF.Similarity
        /// The anchors it takes within the distance asked of their targets, in ascending order.
        var inliers: [Int]
    }

    /// The pairs of anchors that are tried, in order: every pair when there are up to 80
    /// anchors, otherwise 3,000 drawn by a fixed-seed generator.
    static func candidatePairs(_ count: Int) -> [(Int, Int)] {
        var candidates: [(Int, Int)] = []
        if count <= 80 {
            for i in 0..<count {
                for j in 0..<count where j > i { candidates.append((i, j)) }
            }
        } else {
            var generator = PDF.SplitMix64(seed: 0x9E37_79B9_7F4A_7C15)
            for _ in 0..<3_000 {
                let i = Int.random(in: 0..<count, using: &generator)
                let j = Int.random(in: 0..<count, using: &generator)
                if i != j { candidates.append((i, j)) }
            }
        }
        return candidates
    }

    /// The agreements among `pairs`: for each set of two or more anchors that some similarity
    /// fitted to two of them takes within `within` of their targets, the first such
    /// similarity tried, with the sets of the most anchors first and sets of as many in the
    /// order they were met.
    ///
    /// ``robustFit(_:within:)`` is the fit of the first. The pairs tried do not depend on
    /// anything but their number, so the result is the same each time.
    static func agreements(
        _ pairs: [(from: DXF.Point2, to: DXF.Point2)], within: Double
    ) -> [Consensus] {
        var met: [[Int]: Int] = [:]
        var found: [Consensus] = []
        for (i, j) in candidatePairs(pairs.count) {
            guard pairs[i].from.distance(to: pairs[j].from) > 1e-9,
                let fit = PDF.Similarity.fit([pairs[i], pairs[j]]), fit.scale > 0
            else { continue }
            let inliers = pairs.indices.filter {
                fit.apply(pairs[$0].from).distance(to: pairs[$0].to) <= within
            }
            guard inliers.count >= 2, met[inliers] == nil else { continue }
            met[inliers] = found.count
            found.append(Consensus(fit: fit, inliers: inliers))
        }
        // A stable order: the most anchors first, and of as many the one met first.
        return found.enumerated().sorted { a, b in
            a.element.inliers.count != b.element.inliers.count
                ? a.element.inliers.count > b.element.inliers.count : a.offset < b.offset
        }.map(\.element)
    }

    /// The point this similarity takes to `point`.
    func unapply(_ point: DXF.Point2) -> DXF.Point2 {
        let x: Double = (point.x - tx) / scale
        let y: Double = (point.y - ty) / scale
        let c: Double = cos(-rotation)
        let s: Double = sin(-rotation)
        return DXF.Point2(c * x - s * y, s * x + c * y)
    }

    /// The farthest apart this similarity and `other` put any one point that this one puts at a
    /// corner of the box from `low` to `high`.
    func farthest(from other: PDF.Similarity, overBoxFrom low: DXF.Point2, to high: DXF.Point2)
        -> Double
    {
        let corners = [
            low, DXF.Point2(high.x, low.y), DXF.Point2(low.x, high.y), high,
        ]
        return corners.map { other.apply(unapply($0)).distance(to: $0) }.max() ?? 0
    }
}
