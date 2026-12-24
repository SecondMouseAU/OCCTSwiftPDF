// DashedArc.swift
// OCCTSwiftPDF
//
// The report of one dashed circle or arc recovered from the short solid strokes a writer drew it
// as.

import Foundation
import SwiftDXF

extension PDF {
    /// One dashed circle or arc that ``Page/fittedDrawing(_:)`` recovered from a run of short
    /// solid strokes (``DashRecovery``): the circle it lies on, what it was made of and the
    /// pattern read from it.
    ///
    /// It is to a circle or arc what ``DashedLine`` is to a line, with the same fields for the
    /// strokes and the pattern, and the lengths measured along the circle.
    public struct DashedArc: Sendable, Equatable {
        /// The entities of the drawing that are this circle or arc: the one `CIRCLE` or `ARC`
        /// it became (``DashRecovery/Mode/merged``), or its strokes, which follow one another
        /// (``DashRecovery/Mode/marked``).
        ///
        /// A merged one's identity ends in `:FITTED`; this is its report, and it has no
        /// ``ArcFit``.
        public var entities: Range<Int>
        /// A whole circle, or an arc of one.
        public var shape: ArcFit.Shape
        /// The centre, in millimetres on the paper.
        public var center: DXF.Point
        /// The radius of the circle fitted to every vertex of every stroke, in millimetres on
        /// the paper.
        public var radius: Double
        /// For an arc, where it starts, in degrees from 0 to 360: the start of the first stroke
        /// or the end of the last, since the arc sweeps counterclockwise from here to
        /// ``endDeg`` whichever way it was drawn. 0 for a circle.
        public var startDeg: Double
        /// For an arc, where it ends, in degrees; 360 for a circle.
        ///
        /// An arc ends on the point of a stroke of no length past its last dash, where one
        /// ends it (``DashRecovery/zeroLengthStrokes``), whichever of the two angles that is.
        public var endDeg: Double
        /// The largest distance of a vertex of a stroke from the circle, in millimetres on the
        /// paper.
        public var maxResidual: Double
        /// The standard error of ``radius``, in millimetres on the paper.
        ///
        /// It comes from the rounding of the page's coordinates and where the strokes' vertices
        /// lie round the circle, as ``ArcFit/radiusSigma`` does. A run whose vertices are too
        /// few to say is not taken, so every circle and arc has one, and it is at most
        /// ``DashRecovery/maximumArcRadiusError`` of the radius. A few dashes of a wide arc
        /// leave the radius loose: this says by how much.
        public var radiusSigma: Double
        /// The identity of each stroke, in the order drawn, as the drawing names it where
        /// nothing is recovered from dashes: what the circle or arc replaced, where it is merged.
        public var strokes: [DXF.Identity]
        /// The length of each dash along the circle, in order, in millimetres on the paper.
        ///
        /// A dash is a stroke, or two strokes or more that meet end to start (a writer that
        /// draws a circle in halves cuts the dash across each seam in two), so there can be
        /// fewer dashes than ``strokes``. A stroke of no length is a dash of length 0 where it
        /// stands a gap from its neighbours, and no dash where it lies on the end of one or
        /// ends the arc (``DashRecovery/zeroLengthStrokes``).
        public var dashes: [Double]
        /// The gap between two strokes along the circle, the mean of them, in millimetres on the
        /// paper.
        public var gap: Double
        /// One period of the pattern as measured, as ``DashedLine/measured`` is.
        public var measured: [Double]
        /// One period of the line type the entities carry, as ``DashedLine/pattern`` is.
        public var pattern: [Double]
        /// The name of that line type: ``PDF/lineTypeName(ofDash:)`` of ``pattern``.
        public var lineType: String
        /// The stroke width, in millimetres on the paper, as ``DashedLine/lineWidth`` is.
        public var lineWidth: Double

        /// The sweep in degrees: 360 for a circle.
        public var sweepDeg: Double {
            shape == .circle ? 360 : (endDeg - startDeg + 720).truncatingRemainder(dividingBy: 360)
        }

        /// The length along the circle, in millimetres on the paper.
        public var length: Double { sweepDeg * .pi / 180 * radius }
    }
}
