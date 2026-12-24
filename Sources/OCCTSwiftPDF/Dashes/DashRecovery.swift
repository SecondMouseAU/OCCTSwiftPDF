// DashRecovery.swift
// OCCTSwiftPDF
//
// Whether, and how, the typed read takes a dashed line that a writer drew dash by dash, as short
// solid strokes with no dash array, for the one dashed line it is.

import Foundation

extension PDF {
    /// How ``Page/fittedDrawing(_:)`` treats a dashed line drawn as its dashes: a run of short
    /// solid strokes along one straight line, which some writers (the Acrobat printer drivers
    /// most of all) write in place of one stroke with a dash array.
    ///
    /// A run is taken for one dashed line only where all of this holds:
    ///
    /// - its strokes are straight, solid, in one layer, colour and line width, reached through
    ///   the same Form XObjects, and follow one another in the file with nothing painted between
    ///   them (no other entity, and no fill, image or text), each ahead of the one before on one
    ///   line;
    /// - there are at least ``minimumDashes`` of them, and every gap between two of them is the
    ///   same, as the gaps of a line type are;
    /// - their lengths repeat as a line type's do, in a period of at most four dashes and two
    ///   lengths (plain dashes; long and short ones in an order that repeats), a stroke at
    ///   either end being free to be cut short, and the run shows one of those lengths twice,
    ///   so that two whole dashes and a cut one are a dashed line;
    /// - the gap is between ``minimumGapRatio`` and ``maximumGapRatio`` of the longest stroke;
    /// - a run of three is not a short stroke each side of a long one, which is what a line
    ///   broken twice looks like;
    /// - fewer than half of the stroke ends inside the run have other geometry meeting them: the
    ///   ends of dashes are free, and those of a row of separate lines (the rungs of a ladder
    ///   between its rails, a line broken where others cross it) are not.
    ///
    /// Lengths are compared within ``tolerance``, or ``gridSteps`` steps of the grid the page's
    /// coordinates are rounded to where that is more, plus three per cent of the longer.
    ///
    /// Curved dashed lines (the dashes of a circle or an arc) are not recovered, and neither is
    /// a line whose dots are strokes of no length: such a stroke ends a run.
    ///
    /// The tolerance goes by the grid the page shows or its producer is known for, never by
    /// ``ArcFitting/coordinateNoise``.
    public struct DashRecovery: Sendable, Equatable {
        /// What becomes of a run that is taken for one dashed line.
        public enum Mode: String, Sendable {
            /// Nothing is looked for: each dash stays the short `Continuous` line it is in the
            /// file.
            case off
            /// The strokes stay as the entities they are, each with the line type of the run.
            case marked
            /// The strokes become ONE `LINE`, from the start of the first to the end of the last,
            /// with the line type of the run.
            case merged
        }

        /// What is done; ``Mode/off`` unless it is given, so that setting a bound alone turns
        /// nothing on.
        public var mode: Mode
        /// How far apart two lengths may be and still be one, and how far a stroke's ends may
        /// lie off the line of its run, in millimetres on the paper.
        public var tolerance: Double
        /// The same in steps of the grid the page's coordinates are rounded to; the larger of
        /// the two is used.
        public var gridSteps: Double
        /// The fewest strokes that make a dashed line.
        public var minimumDashes: Int
        /// The longest gap between two dashes, in millimetres on the paper.
        public var maximumGap: Double
        /// The longest stroke that is a dash, in millimetres on the paper.
        public var maximumDash: Double
        /// The least and the most the gap may be, as a fraction of the longest stroke of the run.
        public var minimumGapRatio: Double
        public var maximumGapRatio: Double

        public init(
            mode: Mode = .off, tolerance: Double = 0.02, gridSteps: Double = 2.2,
            minimumDashes: Int = 3, maximumGap: Double = 10, maximumDash: Double = 30,
            minimumGapRatio: Double = 0.12, maximumGapRatio: Double = 1.5
        ) {
            self.mode = mode
            self.tolerance = tolerance
            self.gridSteps = gridSteps
            self.minimumDashes = minimumDashes
            self.maximumGap = maximumGap
            self.maximumDash = maximumDash
            self.minimumGapRatio = minimumGapRatio
            self.maximumGapRatio = maximumGapRatio
        }

        /// Nothing is looked for.
        public static let off = DashRecovery(mode: .off)
        /// Each stroke of a run keeps its entity and takes the run's line type.
        public static let marked = DashRecovery(mode: .marked)
        /// The strokes of a run become one `LINE` with the run's line type.
        public static let merged = DashRecovery(mode: .merged)

        /// The tolerance on a page whose coordinates are rounded to a grid of `step` millimetres.
        func tolerance(step: Double) -> Double {
            let grid = gridSteps * step
            return grid.isFinite && grid > tolerance ? grid : tolerance
        }
    }
}
