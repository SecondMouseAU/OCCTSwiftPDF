// ReferencePlacer.swift
// OCCTSwiftPDF
//
// Spike tooling: where a reference drawing lies on a PDF drawing of the same sheet. The texts the
// two have in common give placements that some of them agree on; each is refined on the geometry,
// and the geometry is asked which one it is where the texts are nearly even (issue 142:
// `okf/experiments/option-1-spike.md`, "The placement of a reference, asked of the geometry").

import Foundation
import SwiftDXF

extension PDF {
    /// A reference placed on a PDF drawing by one agreement of their texts, refined on the
    /// geometry.
    struct PlacedReference {
        /// The placement.
        var fit: Similarity
        /// The least-squares fit to the anchors that agree, before the geometry was asked.
        var start: Similarity
        /// The anchors within 2 mm of their targets under ``start``.
        var anchorsUsed: Int
        /// Their root mean square distance under ``start``.
        var anchorResidual: Double
        /// The root mean square distance of the matched geometry after the last refit.
        var geometryResidual: Double
        /// How far each drawing's samples are from the other's geometry under ``fit``.
        var cover: CoverDistances

        /// The two covered shares together, from 0 to 2.
        var covered: Double { cover.share.pdf + cover.share.reference }
    }

    /// The placing of one reference on one PDF drawing.
    struct ReferencePlacer {
        /// How far, in millimetres on the paper, an anchor may land from its target to agree
        /// with a placement.
        static let anchorReach = 2.0
        /// How many agreements of the texts are tried after the one most anchors are in.
        static let alternatives = 5
        /// How far apart, in millimetres on the paper, two placements must put some corner of
        /// the PDF drawing's box to be tried as two.
        static let distinct = 0.5
        /// How much more of the two drawings together (the two covered shares, added) a
        /// placement of fewer anchors must cover to be taken in place of the one with the
        /// most; it must also cover more of each.
        ///
        /// On the paired sheets the first placement's two uncovered shares add to a tenth or
        /// more on 112, and 23 others are
        /// tried on 12 of those: one covers 1.265 more (`dd20-1.pdf`, 0.355 and 0.377 against
        /// 0.999 and 0.998) and none of the other 22 covers more at all. Tried on every
        /// sheet, the most another gains is 0.0006, which is two placements that the
        /// refining brings to one. A tenth of a drawing is far from both.
        static let gain = 0.1

        /// The texts in common: where each is in the reference, and on the paper.
        let pairs: [(from: DXF.Point2, to: DXF.Point2)]
        let reference: DXF.Drawing
        let pdfSegments: [(DXF.Point2, DXF.Point2)]
        let pdfIndex: SegmentIndex
        let tolerance: Double
        /// The corners of the box of the PDF drawing's geometry.
        let box: (low: DXF.Point2, high: DXF.Point2)

        init(
            pairs: [(from: DXF.Point2, to: DXF.Point2)], drawing: DXF.Drawing,
            reference: DXF.Drawing, tolerance: Double
        ) {
            self.pairs = pairs
            self.reference = reference
            self.tolerance = tolerance
            let pdfSegments = PDF.segments(drawing, transform: nil)
            self.pdfSegments = pdfSegments
            pdfIndex = SegmentIndex(pdfSegments, cell: CoverDistances.radius(for: tolerance))
            var low = DXF.Point2(Double.infinity, Double.infinity)
            var high = DXF.Point2(-Double.infinity, -Double.infinity)
            for (a, b) in pdfSegments {
                low = DXF.Point2(min(low.x, a.x, b.x), min(low.y, a.y, b.y))
                high = DXF.Point2(max(high.x, a.x, b.x), max(high.y, a.y, b.y))
            }
            box = pdfSegments.isEmpty ? (DXF.Point2(0, 0), DXF.Point2(0, 0)) : (low, high)
        }

        /// The least-squares fit to the anchors that agree with `consensus`, with how many
        /// agree with that fit and how far off they are, or `nil` where under two do.
        func anchored(_ consensus: Similarity.Consensus) -> (
            fit: Similarity, used: Int, residual: Double
        )? {
            var fit = consensus.fit
            var used = pairs.filter { fit.apply($0.from).distance(to: $0.to) <= Self.anchorReach }
            if used.count >= 2, let refit = Similarity.fit(used) { fit = refit }
            used = pairs.filter { fit.apply($0.from).distance(to: $0.to) <= Self.anchorReach }
            guard used.count >= 2 else { return nil }
            let residual = sqrt(
                used.map { pow(fit.apply($0.from).distance(to: $0.to), 2) }.reduce(0, +)
                    / Double(used.count))
            return (fit, used.count, residual)
        }

        /// `start` refined on the geometry, with what each drawing then has of the other.
        ///
        /// Texts are placed by different reference points in different formats, so samples of
        /// the reference are matched to their nearest PDF geometry and the fit is made again
        /// on those, six times: within 1 mm twice, then within 0.5 mm.
        func refined(_ start: Similarity, used: Int, residual: Double) -> PlacedReference {
            var fit = start
            let step = CoverDistances.step
            // The reference is in its own units: sampled at the paper step through the scale.
            let raw = PDF.segments(reference, transform: nil, units: fit.scale)
            let rawSamples = PDF.samples(raw, step: step / fit.scale)
            let stride = max(1, rawSamples.count / 20_000)
            let probe = Swift.stride(from: 0, to: rawSamples.count, by: stride).map {
                rawSamples[$0]
            }
            var refinedResidual = residual
            for pass in 0..<6 {
                let reach = pass < 2 ? 1.0 : 0.5
                var matched: [(from: DXF.Point2, to: DXF.Point2)] = []
                for sample in probe {
                    if let near = pdfIndex.nearest(from: fit.apply(sample), within: reach) {
                        matched.append((sample, near))
                    }
                }
                guard matched.count >= 10, let refit = Similarity.fit(matched) else { break }
                fit = refit
                refinedResidual = sqrt(
                    matched.map { pow(refit.apply($0.from).distance(to: $0.to), 2) }
                        .reduce(0, +) / Double(matched.count))
            }
            let cover = CoverDistances(
                pdf: pdfSegments, reference: reference, placedBy: fit, tolerance: tolerance,
                pdfIndex: pdfIndex)
            return PlacedReference(
                fit: fit, start: start, anchorsUsed: used, anchorResidual: residual,
                geometryResidual: refinedResidual, cover: cover)
        }

        /// Every placement tried, the first being that of the agreement with the most
        /// anchors, or none where that agreement has under two anchors after its refit.
        ///
        /// Where the share of the PDF that the first leaves uncovered and the share of the
        /// reference that it leaves uncovered add to ``gain`` or more (5 per cent of each
        /// is enough, or 10 of one), after it come up to ``alternatives`` others, in the
        /// order of
        /// ``Similarity/agreements(_:within:)``: those of at least three anchors and half as
        /// many as the first has, that put a corner of the PDF drawing's box more than
        /// ``distinct`` from where each placement tried before puts it.
        func tried() -> [PlacedReference] {
            let agreements = Similarity.agreements(pairs, within: Self.anchorReach)
            guard let most = agreements.first, let first = anchored(most) else { return [] }
            var out = [refined(first.fit, used: first.used, residual: first.residual)]
            // Nothing can cover ``gain`` more of the two shares added than a placement
            // whose two uncovered shares add to less than that.
            guard out[0].covered + Self.gain <= 2 else { return out }
            let least = max(3, (most.inliers.count + 1) / 2)
            for consensus in agreements.dropFirst() where consensus.inliers.count >= least {
                guard out.count <= Self.alternatives else { break }
                guard let next = anchored(consensus),
                    !out.contains(where: {
                        next.fit.farthest(from: $0.start, overBoxFrom: box.low, to: box.high)
                            <= Self.distinct
                    })
                else { continue }
                out.append(refined(next.fit, used: next.used, residual: next.residual))
            }
            return out
        }

        /// Which of `tried` is the placement: the first, or the one that covers most of
        /// those that cover more of each drawing than the first and ``gain`` more of the
        /// two together.
        static func chosen(among tried: [PlacedReference]) -> Int? {
            guard let first = tried.first else { return nil }
            var best = 0
            for (place, other) in tried.enumerated().dropFirst() {
                guard other.cover.share.pdf > first.cover.share.pdf,
                    other.cover.share.reference > first.cover.share.reference,
                    other.covered >= first.covered + gain, other.covered > tried[best].covered
                else { continue }
                best = place
            }
            return best
        }
    }
}
