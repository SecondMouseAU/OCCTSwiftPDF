// CoveredShare.swift
// OCCTSwiftPDF
//
// Spike tooling: how much of each of two drawings of one sheet the other has, by length, for a
// reference that is already placed on the paper. A reference that holds another revision of the
// drawing than the PDF covers less of it, and what it lacks is counted against the reader by any
// score that asks the reference (issue 149), so the share is reported beside such a score.

import Foundation
import SwiftDXF

extension PDF {
    /// How much of a PDF drawing and of its reference the other has, by length.
    ///
    /// Each drawing is sampled every 0.25 mm on the paper along all it draws (lines, and
    /// circles, arcs, ellipses, polylines and splines cut into chords), and a sample is covered
    /// where the other drawing has geometry of any kind within ``tolerance`` of it. Texts and
    /// points have no length and are not asked.
    public struct CoveredShare: Sendable, Equatable {
        /// The fraction of the PDF drawing's length that the reference has, from 0 to 1; 0 for
        /// a drawing with no length.
        public var pdf: Double
        /// The fraction of the reference's length that the PDF drawing has, from 0 to 1; 0 for
        /// a reference with no length.
        public var reference: Double
        /// The number of samples along the PDF drawing.
        public var pdfSamples: Int
        /// The number of samples along the reference.
        public var referenceSamples: Int
        /// How near the other drawing's geometry a sample must be, in millimetres on the paper.
        public var tolerance: Double

        public init(
            pdf: Double, reference: Double, pdfSamples: Int, referenceSamples: Int,
            tolerance: Double
        ) {
            self.pdf = pdf
            self.reference = reference
            self.pdfSamples = pdfSamples
            self.referenceSamples = referenceSamples
            self.tolerance = tolerance
        }
    }

    /// The share of `drawing` (from a PDF page, in paper millimetres) that `reference` has and
    /// the share of `reference` that `drawing` has, with `reference` placed on the paper by
    /// `location`.
    ///
    /// With the placement ``compare(_:with:tolerance:)`` made of the same two drawings and its
    /// tolerance these are its ``Comparison/pdfCovered`` and ``Comparison/referenceCovered``,
    /// without the placing, which is most of what a comparison costs.
    public static func coveredShare(
        of drawing: DXF.Drawing, with reference: DXF.Drawing, placedBy location: Placement,
        tolerance: Double = 0.2
    ) -> CoveredShare {
        let placement = Similarity(
            scale: location.scale, rotation: location.rotationDeg * .pi / 180,
            tx: location.translationX, ty: location.translationY)
        let measured = CoverDistances(
            pdf: segments(drawing, transform: nil), reference: reference, placedBy: placement,
            tolerance: tolerance)
        return measured.share
    }

    /// The distances from the samples of each of two drawings to the other's geometry.
    struct CoverDistances {
        /// The step between samples, in millimetres on the paper.
        static let step = 0.25

        let tolerance: Double
        /// The PDF drawing's segments by position.
        let pdfIndex: SegmentIndex
        /// The placed reference's segments by position.
        let referenceIndex: SegmentIndex
        /// From each sample of the reference to the PDF drawing's geometry, capped at the
        /// search radius.
        let reference: [Double]
        /// From each sample of the PDF drawing to the reference's geometry, capped likewise.
        let pdf: [Double]

        /// How far a search for the other drawing's geometry goes, in millimetres on the paper.
        static func radius(for tolerance: Double) -> Double { max(tolerance * 10, 2) }

        init(
            pdf pdfSegments: [(DXF.Point2, DXF.Point2)], reference: DXF.Drawing,
            placedBy placement: Similarity, tolerance: Double, pdfIndex: SegmentIndex? = nil
        ) {
            let radius = Self.radius(for: tolerance)
            let pdfIndex = pdfIndex ?? SegmentIndex(pdfSegments, cell: radius)
            let referenceSegments = PDF.segments(reference, transform: placement)
            let referenceIndex = SegmentIndex(referenceSegments, cell: radius)
            self.tolerance = tolerance
            self.pdfIndex = pdfIndex
            self.referenceIndex = referenceIndex
            self.reference = PDF.samples(referenceSegments, step: Self.step).map {
                pdfIndex.distance(from: $0, within: radius)
            }
            self.pdf = PDF.samples(pdfSegments, step: Self.step).map {
                referenceIndex.distance(from: $0, within: radius)
            }
        }

        /// The fraction of `distances` within the tolerance; 0 for none.
        func fraction(_ distances: [Double]) -> Double {
            distances.isEmpty
                ? 0 : Double(distances.filter { $0 <= tolerance }.count) / Double(distances.count)
        }

        var share: CoveredShare {
            CoveredShare(
                pdf: fraction(pdf), reference: fraction(reference), pdfSamples: pdf.count,
                referenceSamples: reference.count, tolerance: tolerance)
        }
    }
}
