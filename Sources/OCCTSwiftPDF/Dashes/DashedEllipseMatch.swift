// DashedEllipseMatch.swift
// OCCTSwiftPDF
//
// Spike tooling: what a reference drawing of the same sheet has along one ellipse recovered from
// dashes.

import Foundation

extension PDF {
    /// Measurement tooling, not part of the reader: what a reference drawing has along one
    /// ellipse of ``FittedDrawing/dashedEllipses``.
    ///
    /// The references this was measured on hold a dashed ellipse as short lines, each a chord
    /// of it, and not as an `ELLIPSE`. So the measure is the chords: the lines of the
    /// reference whose two ends lie within the bound of the ellipse, and that are no longer
    /// than its semi-minor axis.
    public struct DashedEllipseMatch: Sendable, Equatable {
        /// The fewest chord ends that say a reference has the ellipse.
        public static let leastEnds = 8
        /// The widest stretch of the ellipse a reference that has it may leave without a
        /// chord end, in degrees of the parameter.
        public static let widestGap = 90.0

        /// The position of the ellipse in ``FittedDrawing/dashedEllipses``.
        public var ellipse: Int
        /// How many distinct ends the reference's chords of the ellipse have.
        public var ends: Int
        /// The largest distance of one of those ends from the ellipse, in millimetres on the
        /// paper; 0 where there are none.
        public var maxDistance: Double
        /// The median of those distances.
        public var medianDistance: Double
        /// The widest stretch of the ellipse with none of those ends on it, in degrees of the
        /// parameter; 360 where there are none.
        public var widestGapDeg: Double
        /// The reference's own `ELLIPSE` here, where it has one: its index among the
        /// reference's entities, with its centre and the ends of both axes within the bound
        /// of the recovered ellipse's.
        public var referenceEllipse: Int?

        /// Whether the reference has this ellipse: an `ELLIPSE` of its own, or at least
        /// ``leastEnds`` chord ends that leave no more than ``widestGap`` of it bare.
        public var isConfirmed: Bool {
            referenceEllipse != nil
                || (ends >= Self.leastEnds && widestGapDeg <= Self.widestGap)
        }
    }
}
