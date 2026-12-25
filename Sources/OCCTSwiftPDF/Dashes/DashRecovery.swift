// DashRecovery.swift
// OCCTSwiftPDF
//
// Whether, and how, the typed read takes a dashed line, circle, arc or ellipse that a writer drew
// dash by dash, as short solid strokes with no dash array, for the one dashed entity it is.

import Foundation

extension PDF {
    /// How ``Page/fittedDrawing(_:)`` treats a dashed line, circle or arc drawn as its dashes: a
    /// run of short solid strokes along one straight line or round one circle, which some
    /// writers (the Acrobat printer drivers most of all) write in place of one stroke with a
    /// dash array.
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
    /// A run is taken for one dashed circle or arc (unless ``arcs`` is `false`) under the same
    /// rules of style, order, gaps, lengths and free ends, the lengths and gaps measured along
    /// the circle, and where:
    ///
    /// - its strokes are lines or open polylines, since a writer that flattens its curves draws
    ///   a dash of an arc as a chord or a few, and ONE circle passes within the tolerance of
    ///   every vertex of every stroke and of the middle of every chord: no dash says which
    ///   circle it is on, the run does;
    /// - they go one way round it, no further than once;
    /// - there are at least ``minimumArcDashes`` dashes, two strokes that meet end to start
    ///   being one dash (a circle drawn in halves has a dash cut in two at each seam);
    /// - the run bends enough to say what its circle is: where it goes less than a quarter of
    ///   the way round it rises off the line through its ends by more than three tolerances,
    ///   its radius is three tolerances or more, and the standard error of the radius is no
    ///   more than ``maximumArcRadiusError`` of it.
    ///
    /// Dashes that go all the way round become a `CIRCLE`, others an `ARC` from the start of
    /// the first dash to the end of the last. A straight dashed line that lies wholly within
    /// the strokes of such a run is a piece of the arc and is not kept as a line; a line that
    /// reaches past the run is kept, and the arc is not taken.
    ///
    /// A run is taken for one dashed ellipse (unless ``ellipses`` or ``arcs`` is `false`) under
    /// the same rules of style, order, lengths and free ends, and where:
    ///
    /// - ONE ellipse passes within the tolerance of every vertex of every stroke and of the
    ///   middle of every chord, and no circle does;
    /// - its minor axis is between a quarter and 0.97 of its major, and three tolerances or
    ///   more;
    /// - there are at least ``minimumEllipseDashes`` dashes, and they go all the way round it,
    ///   once: an arc of an ellipse is not taken;
    /// - each gap between two strokes is within half as much again of the gap before it (the
    ///   gaps of a squashed circle shorten towards the ends of the major axis, and so are not
    ///   all one);
    /// - the lengths and gaps show a line type measured round the circle the ellipse is a
    ///   squashed copy of (a circle drawn dashed and then scaled along one axis, whose dashes
    ///   shorten towards the ends of the major axis) or, failing that, along the strokes
    ///   (``DashedEllipse/Spacing``).
    ///
    /// It becomes an `ELLIPSE`. The circles, arcs and lines that the same strokes make in
    /// pieces (a few dashes of an ellipse lie within the tolerance of one circle) are not
    /// kept beside it; an arc or line that reaches past the ellipse's strokes is kept, and
    /// the ellipse is not taken. No stroke is in two of the runs that are kept. A stroke or
    /// two before the first dash or after the last that are not the ellipse's are left out
    /// of it, and dashes that have come back to where they began end there, so two ellipses
    /// drawn one after the other are two, and an ellipse drawn after a dashed circle or after
    /// the dashes of a line that turn a corner into it is found. Not found: an ellipse
    /// between the dashes of two lines of its style, the first of which runs straight into
    /// its first dash.
    ///
    /// A run that one circle fits within the tolerance is also not taken for a circle or arc
    /// where ``ellipses`` is `true` and an ellipse fits its vertices markedly better: where
    /// the ellipse leaves no more than the page's noise and the circle leaves what the ellipse
    /// test for solid curves asks by default (``ArcFitting/ellipseImprovement``). It is then
    /// a piece of an ellipse, or dashes that run from one curve on to the next. Its strokes
    /// are dashes all the same: they take the run's line type and stay the entities they are,
    /// in either mode, and the run is reported as a ``DashedStrokes``
    /// (``FittedDrawing/dashedStrokes``), with no shape to its name.
    ///
    /// Lengths are compared within ``tolerance``, or ``gridSteps`` steps of the grid the page's
    /// coordinates are rounded to where that is more, plus three per cent of the longer.
    ///
    /// Not recovered: dashes along an arc of an ellipse or along a spline (they stay strokes,
    /// unless one circle fits them all within the tolerance and no ellipse fits them markedly
    /// better), a dash that was drawn as a curve or that the arc recovery has already made an
    /// arc by itself, and a row of strokes of no length alone.
    ///
    /// A stroke of no length (a move and a line to one point) is part of a run it follows
    /// where ``zeroLengthStrokes`` is `true`, as it is by default: on the end of the run's
    /// last dash it is more of that dash, and the run goes on; on the run's start, or nearer
    /// than the run's gap ahead of it, it is where the line or arc ends, and the run ends
    /// there; the run's gap ahead it is a dash of no length, a dot of the line type or a dash
    /// that the page's grid rounded to nothing. Of a dashed ellipse it is part only where it
    /// follows the last dash on that dash's end or on the start of the first: among the
    /// dashes of an ellipse it ends the run, and the ellipse is not taken.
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
            /// or ONE `CIRCLE`, `ARC` or `ELLIPSE`, with the line type of the run.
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
        /// Whether the dashes of a circle or an arc are looked for as those of a line are;
        /// `false` leaves them the strokes they are.
        public var arcs: Bool
        /// The fewest dashes that make a dashed circle or arc.
        ///
        /// 4 by default, where a line needs 3, since a circle has one more freedom than a line
        /// to pass through a few strokes. It is a bound of its own and does not follow
        /// ``minimumDashes``.
        public var minimumArcDashes: Int
        /// The most the standard error of a dashed circle's or arc's radius may be, as a
        /// fraction of the radius (``DashedArc/radiusSigma``): a few dashes that hardly bend
        /// leave the radius loose, and a row that is two lines at a small angle bends as
        /// little.
        public var maximumArcRadiusError: Double
        /// Whether a stroke of no length may be part of a run; `false` has every such stroke
        /// end a run, as it did up to 0.7.0.
        ///
        /// A writer that draws its dashes one by one draws a stroke of no length (a move and a
        /// line to the same point) for a dash that the page's grid rounds to nothing, and for
        /// the end of a dashed line or arc, whether its pattern stops there in a dash or in a
        /// gap. Such a stroke that follows a run in the file, on the run's line or circle, is
        /// taken into it:
        ///
        /// - on the end of the run's last stroke, it is more of that dash;
        /// - the run's gap ahead, it is a dash of no length, and the run goes on (the line
        ///   type then has a `0` in its record, a dot, as ``PDF/lineTypeName(ofDash:)`` names
        ///   a dash of no length in a dash array);
        /// - nearer than a gap ahead, or on the start of the run's first stroke, it is where
        ///   the line or arc ends: the run ends there, and a merged `LINE` or `ARC` reaches
        ///   to it.
        ///
        /// It starts no run, a run needs two strokes with length (a circle or arc
        /// ``minimumArcDashes`` dashes with length), and every stroke that is part of a run
        /// without this is part of one with it, the same run or a longer one.
        public var zeroLengthStrokes: Bool
        /// Whether the dashes of an ellipse are looked for; `false` leaves them to the search
        /// for circles and arcs, as up to 0.8.0.
        ///
        /// With it, dashes that go all the way round one ellipse are a ``DashedEllipse`` (an
        /// `ELLIPSE` where merged), and a run that one circle fits within the tolerance but an
        /// ellipse fits markedly better is no ``DashedArc``: its strokes take the line type
        /// and stay strokes, and the run is a ``DashedStrokes``. Nothing is looked for where
        /// ``arcs`` is `false`.
        public var ellipses: Bool
        /// The fewest dashes that make a dashed ellipse.
        ///
        /// 6 by default, where a circle needs 4: an ellipse has two more freedoms than a
        /// circle to pass through a few strokes.
        public var minimumEllipseDashes: Int

        public init(
            mode: Mode = .off, tolerance: Double = 0.02, gridSteps: Double = 2.2,
            minimumDashes: Int = 3, maximumGap: Double = 10, maximumDash: Double = 30,
            minimumGapRatio: Double = 0.12, maximumGapRatio: Double = 1.5, arcs: Bool = true,
            minimumArcDashes: Int = 4, maximumArcRadiusError: Double = 0.02,
            zeroLengthStrokes: Bool = true, ellipses: Bool = true,
            minimumEllipseDashes: Int = 6
        ) {
            self.mode = mode
            self.tolerance = tolerance
            self.gridSteps = gridSteps
            self.minimumDashes = minimumDashes
            self.maximumGap = maximumGap
            self.maximumDash = maximumDash
            self.minimumGapRatio = minimumGapRatio
            self.maximumGapRatio = maximumGapRatio
            self.arcs = arcs
            self.minimumArcDashes = minimumArcDashes
            self.maximumArcRadiusError = maximumArcRadiusError
            self.zeroLengthStrokes = zeroLengthStrokes
            self.ellipses = ellipses
            self.minimumEllipseDashes = minimumEllipseDashes
        }

        /// Nothing is looked for.
        public static let off = DashRecovery(mode: .off)
        /// Each stroke of a run keeps its entity and takes the run's line type.
        public static let marked = DashRecovery(mode: .marked)
        /// The strokes of a run become one `LINE`, `CIRCLE`, `ARC` or `ELLIPSE` with the run's
        /// line type.
        public static let merged = DashRecovery(mode: .merged)

        /// The tolerance on a page whose coordinates are rounded to a grid of `step` millimetres.
        func tolerance(step: Double) -> Double {
            let grid = gridSteps * step
            return grid.isFinite && grid > tolerance ? grid : tolerance
        }
    }
}
