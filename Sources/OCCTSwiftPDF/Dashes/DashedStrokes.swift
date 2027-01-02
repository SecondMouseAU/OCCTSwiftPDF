// DashedStrokes.swift
// OCCTSwiftPDF
//
// The report of one run of dashes that was given a line type and no shape: the strokes a writer
// drew a dashed curve as, where the typed read can say that they are dashes and not what curve
// they are the dashes of.

import Foundation
import SwiftDXF

extension PDF {
    /// One run of short solid strokes that ``Page/fittedDrawing(_:)`` took for the dashes of
    /// one curve and gave a line type, without saying what the curve is (``DashRecovery``).
    ///
    /// Its strokes stay the entities they are in both modes, each with ``lineType``. It is to
    /// such a run what ``DashedArc`` is to a circle or arc: the report that says the line type
    /// was read from the strokes and not stated by the file, and which strokes are one run.
    /// With it every entity whose line type the recovery wrote is in one report of
    /// ``FittedDrawing/dashedLines``, ``FittedDrawing/dashedArcs``,
    /// ``FittedDrawing/dashedEllipses`` or ``FittedDrawing/dashedStrokes``, and in one only.
    public struct DashedStrokes: Sendable, Equatable {
        /// Why a run of dashes has no shape.
        public enum Reason: String, Sendable {
            /// One circle passes within the tolerance of every stroke, and an ellipse fits
            /// their vertices markedly better (``DashRecovery/ellipses``): the run is a piece
            /// of an ellipse, or dashes that run from one curve on to the next, and an arc of
            /// an ellipse is not recovered. A run found with strokes of no length that holds
            /// such a run has this reason too, by the run it holds.
            case ellipseFitsBetter
        }

        /// The entities of the drawing that are this run: its strokes, which follow one
        /// another, in ``DashRecovery/Mode/merged`` as in ``DashRecovery/Mode/marked``.
        public var entities: Range<Int>
        /// Why no shape is given.
        public var reason: Reason
        /// The centre of the circle that was refused, in millimetres on the paper.
        ///
        /// The circle is what ``dashes`` and ``gap`` are measured along. It is not offered as
        /// the shape of the run: it is the circle a ``DashedArc`` would have had. Where the
        /// run was found with strokes of no length and holds a run that was refused, the
        /// circle is the one through all of it, points included.
        public var circleCenter: DXF.Point
        /// The radius of the circle that was refused, in millimetres on the paper.
        public var circleRadius: Double
        /// The largest distance of a vertex of a stroke from the circle that was refused, in
        /// millimetres on the paper.
        public var circleResidual: Double
        /// The identity of each stroke, in the order drawn: those of ``entities``, which are
        /// what they are where nothing is recovered from dashes.
        public var strokes: [DXF.Identity]
        /// The length of each dash along the circle that was refused, in order, in
        /// millimetres on the paper, as ``DashedArc/dashes`` are.
        public var dashes: [Double]
        /// The gap between two strokes along that circle, the mean of them, in millimetres on
        /// the paper.
        public var gap: Double
        /// One period of the pattern as measured, as ``DashedLine/measured`` is.
        public var measured: [Double]
        /// One period of the line type the entities carry, as ``DashedLine/pattern`` is.
        public var pattern: [Double]
        /// The name of that line type: ``PDF/lineTypeName(ofDash:)`` of ``pattern``.
        public var lineType: String
        /// The stroke width, in millimetres on the paper, as ``DashedLine/lineWidth`` is.
        public var lineWidth: Double
    }
}
