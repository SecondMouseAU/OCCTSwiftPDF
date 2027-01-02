// Comparison.swift
// OCCTSwiftPDF
//
// Spike tooling: how closely a PDF page's drawing matches the DXF of the same drawing, by
// coordinates. The DXF is placed on the paper by a similarity transform fitted to the texts the
// two have in common, then each drawing's geometry is sampled and measured against the other's.

import Foundation
import SwiftDXF

extension PDF {
    /// How a PDF drawing compares with a reference drawing of the same sheet.
    public struct Comparison: Sendable {
        /// Texts that occur exactly once in each drawing, used to place the reference.
        public var anchors: Int
        /// Anchors kept after outliers were dropped.
        public var anchorsUsed: Int
        /// Reference units to paper millimetres.
        public var scale: Double
        public var rotationDeg: Double
        /// Where the reference's origin lands on the paper, in millimetres: a reference point
        /// `(x, y)` lands at `scale * (x cos r - y sin r) + translationX` and
        /// `scale * (x sin r + y cos r) + translationY`, with `r` the rotation.
        public var translationX: Double
        public var translationY: Double
        /// Root mean square distance of the kept anchors after the text fit, in paper millimetres.
        public var anchorResidual: Double
        /// Root mean square distance of the matched geometry after the fit is refined on it.
        public var geometryResidual: Double
        /// The fraction of the reference's sampled geometry within `tolerance` of the PDF's.
        public var referenceCovered: Double
        /// The fraction of the PDF's sampled geometry within `tolerance` of the reference's.
        public var pdfCovered: Double
        /// Distances from reference samples to the PDF geometry, at the 50th, 90th and 99th
        /// percentiles, in paper millimetres (capped at the search radius).
        public var referenceDistances: [Double]
        public var tolerance: Double
        /// Reference texts whose string is found in the PDF within 2 mm of the placed position.
        public var textsMatched: Int
        public var referenceTexts: Int
        public var referenceSamples: Int
        public var pdfSamples: Int
        /// Reference samples farther than `tolerance` from the PDF's geometry, by the layer and
        /// entity type they come from (`"15 LINE"`), to tell what the PDF is missing.
        public var uncovered: [String: Int]
        /// The PDF drawing's samples farther than `tolerance` from the reference's geometry, by
        /// layer and entity type (`"0 SPLINE"`), to tell what the reference does not have.
        public var pdfUncovered: [String: Int]
        /// How many placements were tried: the one most anchors agree with, and those that
        /// fewer agree with and that lie somewhere else (issue 142).
        public var placementsTried = 1
        /// Which of them this is, in the order they were tried: 0 for the one most anchors
        /// agree with, which is the placement unless another covers much more of both
        /// drawings.
        public var placementTaken = 0

        /// ``translationX`` and ``translationY`` as a point.
        public var translation: DXF.Point2 { DXF.Point2(translationX, translationY) }

        /// A reference point on the paper: `point` through the fit (scale, rotation, translation).
        public func place(_ point: DXF.Point2) -> DXF.Point2 {
            Similarity(
                scale: scale, rotation: rotationDeg * .pi / 180, tx: translationX, ty: translationY
            ).apply(point)
        }
    }

    /// Compare `drawing` (from a PDF page, in paper millimetres) with `reference` (the same sheet
    /// from a DXF, JWW or DWG, in any units), or `nil` when fewer than two texts are in common.
    public static func compare(
        _ drawing: DXF.Drawing, with reference: DXF.Drawing, tolerance: Double = 0.2
    ) -> Comparison? {
        let pdfTexts = texts(drawing)
        let refTexts = texts(reference)
        let pdfUnique = Dictionary(grouping: pdfTexts, by: \.key).compactMapValues {
            $0.count == 1 ? $0[0] : nil
        }
        let refUnique = Dictionary(grouping: refTexts, by: \.key).compactMapValues {
            $0.count == 1 ? $0[0] : nil
        }
        // In key order, so the robust fit's sampling sees the same list every run.
        var pairs: [(from: DXF.Point2, to: DXF.Point2)] = []
        for key in refUnique.keys.sorted() {
            if let ref = refUnique[key], let pdf = pdfUnique[key] { pairs.append((ref.at, pdf.at)) }
        }
        // Many values repeat on a sheet, so some texts that occur once in each drawing are
        // different texts that happen to match. Take the transform that most anchors agree with:
        // fitted to each pair of anchors, kept where the most land within 2 mm on the paper.
        // Where another that fewer agree with covers much more of both drawings once it is
        // refined on the geometry, that one is the placement (issue 142).
        guard pairs.count >= 2 else { return nil }
        let placer = ReferencePlacer(
            pairs: pairs, drawing: drawing, reference: reference, tolerance: tolerance)
        let tried = placer.tried()
        guard let taken = ReferencePlacer.chosen(among: tried) else { return nil }
        let placed = tried[taken]
        let fit = placed.fit
        let residual = placed.anchorResidual
        let refinedResidual = placed.geometryResidual
        let step = CoverDistances.step
        let pdfIndex = placer.pdfIndex
        let cover = placed.cover
        let refIndex = cover.referenceIndex
        let refDistances = cover.reference

        var matched = 0
        let pdfByKey = Dictionary(grouping: pdfTexts, by: \.key)
        for ref in refTexts {
            let placed = fit.apply(ref.at)
            if pdfByKey[ref.key]?.contains(where: { $0.at.distance(to: placed) <= 2 }) == true {
                matched += 1
            }
        }
        let sorted = refDistances.sorted()
        func percentile(_ p: Double) -> Double {
            sorted.isEmpty ? .nan : sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))]
        }
        return Comparison(
            anchors: pairs.count, anchorsUsed: placed.anchorsUsed, scale: fit.scale,
            rotationDeg: fit.rotation * 180 / .pi, translationX: fit.tx, translationY: fit.ty,
            anchorResidual: residual,
            geometryResidual: refinedResidual,
            referenceCovered: cover.fraction(cover.reference),
            pdfCovered: cover.fraction(cover.pdf),
            referenceDistances: [percentile(0.5), percentile(0.9), percentile(0.99)],
            tolerance: tolerance, textsMatched: matched, referenceTexts: refTexts.count,
            referenceSamples: cover.reference.count, pdfSamples: cover.pdf.count,
            uncovered: uncovered(
                reference, fit: fit, index: pdfIndex, step: step, tolerance: tolerance),
            pdfUncovered: uncovered(
                drawing, fit: Similarity(scale: 1, rotation: 0, tx: 0, ty: 0), index: refIndex,
                step: step, tolerance: tolerance), placementsTried: tried.count,
            placementTaken: taken)
    }

    /// A drawing's samples, placed by `fit`, that are farther than `tolerance` from the geometry in
    /// `index`, entity by entity, keyed by layer and type.
    static func uncovered(
        _ reference: DXF.Drawing, fit: Similarity, index: SegmentIndex, step: Double,
        tolerance: Double
    ) -> [String: Int] {
        var out: [String: Int] = [:]
        for entity in reference.entities {
            let (layer, type) = describe(entity)
            let one = DXF.Drawing(entities: [entity])
            let missing = samples(segments(one, transform: fit), step: step)
                .filter { index.distance(from: $0, within: tolerance * 2) > tolerance }.count
            if missing > 0 { out["\(layer) \(type)", default: 0] += missing }
        }
        return out
    }

    /// The layer an entity is on, for leaving layers out of a comparison.
    public static func describe(layerOf entity: DXF.Entity) -> String { describe(entity).layer }

    static func describe(_ entity: DXF.Entity) -> (layer: String, type: String) {
        switch entity {
        case .line(_, _, let layer, _): (layer, "LINE")
        case .circle(_, _, let layer, _): (layer, "CIRCLE")
        case .arc(_, _, _, _, let layer, _): (layer, "ARC")
        case .ellipse(_, _, _, _, _, let layer, _): (layer, "ELLIPSE")
        case .polyline(_, _, let layer, _): (layer, "POLYLINE")
        case .spline(let spline): (spline.layer, "SPLINE")
        case .text(_, _, _, _, let layer, _): (layer, "TEXT")
        case .point(_, let layer, _): (layer, "POINT")
        default: ("?", "OTHER")
        }
    }

    struct PlacedText {
        var key: String
        var at: DXF.Point2
    }

    /// Texts with their whitespace removed, so the same value written differently still pairs.
    static func texts(_ drawing: DXF.Drawing) -> [PlacedText] {
        drawing.entities.compactMap { entity in
            guard case .text(let at, _, _, let string, _, _) = entity else { return nil }
            let key = string.filter { !$0.isWhitespace }
            return key.isEmpty ? nil : PlacedText(key: key, at: DXF.Point2(at.x, at.y))
        }
    }

}

extension PDF {
    /// Where a reference drawing lies on the paper: a similarity, as ``Comparison`` fitted it.
    public struct Placement: Sendable, Equatable {
        /// Reference units to paper millimetres.
        public var scale: Double
        public var rotationDeg: Double
        /// Where the reference's origin lands, in millimetres on the paper.
        public var translationX: Double
        public var translationY: Double

        public init(scale: Double, rotationDeg: Double, translationX: Double, translationY: Double)
        {
            self.scale = scale
            self.rotationDeg = rotationDeg
            self.translationX = translationX
            self.translationY = translationY
        }
    }
}

extension PDF.Comparison {
    /// Where the comparison placed the reference on the paper.
    public var placement: PDF.Placement {
        PDF.Placement(
            scale: scale, rotationDeg: rotationDeg, translationX: translationX,
            translationY: translationY)
    }
}
