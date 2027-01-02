// DashedLine.swift
// OCCTSwiftPDF
//
// The report of one dashed line recovered from the short solid strokes a writer drew it as.

import Foundation
import SwiftDXF

extension PDF {
    /// One dashed line that ``Page/fittedDrawing(_:)`` recovered from a run of short solid
    /// strokes (``DashRecovery``): where it runs, what it was made of and the pattern read from
    /// it.
    public struct DashedLine: Sendable, Equatable {
        /// The entities of the drawing that are this line: the one `LINE` it became
        /// (``DashRecovery/Mode/merged``), or its strokes, which follow one another
        /// (``DashRecovery/Mode/marked``).
        ///
        /// A merged line's identity ends in `:FITTED`, as that of every entity the typed read
        /// put in place of what the file drew; this is its report, and it has no ``ArcFit``.
        public var entities: Range<Int>
        /// The start of the first stroke and the end of the last, in millimetres on the paper.
        ///
        /// Where a stroke of no length past the last dash ends the line
        /// (``DashRecovery/zeroLengthStrokes``), that point is the end.
        public var start: DXF.Point
        public var end: DXF.Point
        /// The identity of each stroke, in order, as the drawing names it where nothing is
        /// recovered from dashes: what the line replaced, where it is merged.
        public var strokes: [DXF.Identity]
        /// The length of each dash along the line, in order, in millimetres on the paper.
        ///
        /// A dash is a stroke. A stroke of no length is a dash of length 0 where it stands a
        /// gap from its neighbours, and no dash where it lies on the end of one or ends the
        /// line (``DashRecovery/zeroLengthStrokes``), so there can be fewer dashes than
        /// ``strokes``.
        public var dashes: [Double]
        /// The gap between two strokes, the mean of them, in millimetres on the paper.
        public var gap: Double
        /// One period of the pattern as measured, drawn then skipped (`dash gap dash gap ...`),
        /// in millimetres on the paper: the middle length of each dash of the period among the
        /// strokes that are not at an end, the dashes of one length given their mean, and
        /// ``gap``.
        public var measured: [Double]
        /// One period of the line type the entities carry, as its record has it but with every
        /// length positive: ``measured`` to two significant figures, in the canonical form of
        /// ``PDF/lineTypePattern(ofDash:)``.
        public var pattern: [Double]
        /// The name of that line type: ``PDF/lineTypeName(ofDash:)`` of ``pattern``.
        public var lineType: String
        /// The stroke width, in millimetres on the paper: the width the strokes were given,
        /// under the transform they were stroked with, as ``ArcFit/lineWidth`` is.
        public var lineWidth: Double

        /// The length of the line, from ``start`` to ``end``.
        public var length: Double { hypot(end.x - start.x, end.y - start.y) }
    }
}
