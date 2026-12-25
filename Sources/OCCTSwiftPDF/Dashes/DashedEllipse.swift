// DashedEllipse.swift
// OCCTSwiftPDF
//
// The report of one dashed ellipse recovered from the short solid strokes a writer drew it as.

import Foundation
import SwiftDXF

extension PDF {
    /// One dashed ellipse that ``Page/fittedDrawing(_:)`` recovered from a run of short solid
    /// strokes (``DashRecovery``): the ellipse it lies on, what it was made of and the pattern
    /// read from it.
    ///
    /// It is to an ellipse what ``DashedArc`` is to a circle, with the same fields for the
    /// strokes and the pattern. It is always a whole ellipse: dashes along an arc of an
    /// ellipse are not recovered (``DashRecovery/ellipses``).
    public struct DashedEllipse: Sendable, Equatable {
        /// What the lengths of the dashes and gaps were measured along.
        public enum Spacing: String, Sendable {
            /// The circle of the major axis that the ellipse is a squashed copy of: the
            /// parameter swept times ``DashedEllipse/semiMajor``.
            ///
            /// A circle drawn dashed and then scaled along one axis has a pattern that is even
            /// in this measure, and dashes that shorten towards the ends of the major axis.
            case parameter
            /// The ellipse itself: the length of each stroke, and the distance from its end to
            /// the start of the next.
            case length
        }

        /// The entities of the drawing that are this ellipse: the one `ELLIPSE` it became
        /// (``DashRecovery/Mode/merged``), or its strokes, which follow one another
        /// (``DashRecovery/Mode/marked``).
        ///
        /// A merged one's identity ends in `:FITTED`; this is its report, and it has no
        /// ``EllipseFit``.
        public var entities: Range<Int>
        /// The centre, in millimetres on the paper.
        public var center: DXF.Point
        /// The major axis from the centre, in millimetres on the paper.
        public var majorAxis: DXF.Point
        /// The semi-major axis, in millimetres on the paper.
        public var semiMajor: Double
        /// The semi-minor axis, in millimetres on the paper.
        public var semiMinor: Double
        /// The largest distance of a vertex of a stroke from the ellipse, in millimetres on the
        /// paper.
        public var maxResidual: Double
        /// The largest distance of a vertex from the best circle through the vertices, in
        /// millimetres on the paper: how far the run is from a dashed circle.
        public var circleResidual: Double
        /// The identity of each stroke, in the order drawn, as the drawing names it where
        /// nothing is recovered from dashes: what the ellipse replaced, where it is merged.
        ///
        /// The last can be a stroke of no length, which is no dash
        /// (``DashRecovery/zeroLengthStrokes``).
        public var strokes: [DXF.Identity]
        /// What ``dashes``, ``gap``, ``measured`` and ``pattern`` are lengths along.
        public var spacing: Spacing
        /// The length of each dash, in order, in millimetres on the paper, measured as
        /// ``spacing`` says.
        ///
        /// A dash is a stroke, or two strokes or more that meet end to start, so there can be
        /// fewer dashes than ``strokes``.
        public var dashes: [Double]
        /// The gap between two dashes, the mean of them, in millimetres on the paper, measured
        /// as ``spacing`` says.
        public var gap: Double
        /// One period of the pattern as measured, as ``DashedLine/measured`` is.
        public var measured: [Double]
        /// One period of the line type the entities carry, as ``DashedLine/pattern`` is.
        public var pattern: [Double]
        /// The name of that line type: ``PDF/lineTypeName(ofDash:)`` of ``pattern``.
        public var lineType: String
        /// The stroke width, in millimetres on the paper, as ``DashedLine/lineWidth`` is.
        public var lineWidth: Double

        /// The minor axis over the major, from 0 to 1.
        public var ratio: Double { semiMinor / semiMajor }

        /// The point of the ellipse at parameter `t`, in radians counterclockwise from the
        /// major axis as a DXF `ELLIPSE` has it, in millimetres on the paper.
        public func point(atParameter t: Double) -> DXF.Point {
            let u = cos(t)
            let v = ratio * sin(t)
            // The minor axis is the major turned a quarter counterclockwise.
            return DXF.Point(
                center.x + majorAxis.x * u - majorAxis.y * v,
                center.y + majorAxis.y * u + majorAxis.x * v)
        }
    }
}
