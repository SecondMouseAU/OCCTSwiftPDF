// ArcFitting.swift
// OCCTSwiftPDF
//
// The public face of arc and circle recovery: the options, and what a fit reports.

import Foundation
import SwiftDXF

extension PDF {
    /// How `Page.fittedDrawing(_:)` decides that a run of curves, or of short straight lines, is one
    /// circle or arc.
    ///
    /// A run is accepted only if one circle, fitted over the whole run, passes within the
    /// tolerance of every vertex, of points sampled along every curve and of the middle of every
    /// chord in a run that has curves. The other limits keep polygons, ellipses, spirals and
    /// freehand curves from being taken for arcs; see the experiment page.
    public struct ArcFitting: Sendable, Equatable {
        /// The largest distance of a point of a run with curves from the circle, in millimetres
        /// on the paper.
        public var tolerance: Double
        /// The same as a fraction of the radius, used where it gives more than ``tolerance``.
        public var relativeTolerance: Double
        /// The same for a run of chords only, in millimetres on the paper.
        public var lineTolerance: Double
        /// The smallest sweep an arc may have, in degrees.
        ///
        /// It holds for a run of straight chords, and for one that has both chords and curves.
        public var minimumSweepDeg: Double
        /// The smallest sweep an arc of Bezier curves only may have, in degrees.
        ///
        /// Curves are held to less than chords: a circle's curves are exact, and a short arc of
        /// them is rarely a piece of something else. The experiment page has the measurements,
        /// among them that the radius of a short arc is rough where the writer's coordinates are
        /// on a coarse grid. It is never larger than ``minimumSweepDeg``, which a smaller value
        /// there lowers as well.
        public var minimumCurveSweepDeg: Double
        /// The largest angle one chord may subtend at the circle's centre, in degrees.
        ///
        /// A closed stroke of chords that is asked whole (``chainCircles``) is held to it by
        /// its mean step, and where that is over it, by the marks of a turn a driver cut
        /// instead.
        public var maximumLineStepDeg: Double
        /// The fewest chords a run with no curves may have.
        ///
        /// A chord is one that has length: a point the subpath repeats is none. The default is
        /// 7, which is what a driver at 300 to the inch cuts a quarter circle of a third of a
        /// millimetre into; the experiment page has what 8, 7 and 6 find on the paired sheets
        /// ("The least number of chords"). All that the read with 8 finds is found first, and a
        /// run of fewer chords only in the chords that left, so every circle, arc and ellipse
        /// of the read with 8 here is in the read with less, the same ("A longer arc before a
        /// run of seven"). The one exception is an arc that a run of fewer chords carries on
        /// in another stroke, or past a gap in its own: the two are joined, as arcs that meet
        /// on one circle are, so that arc is a longer one here, fitted over both. A spline of
        /// chords may differ too, where a run of fewer took chords it had.
        ///
        /// The read with 8 is not what releases up to 0.11.0 gave with 8. With
        /// ``chainCircles`` on, a stroke of chords alone that closes on itself, on a grid of
        /// 0.04 to 0.09 mm, is asked whole whether it is one circle, and where it is the read
        /// has one circle in place of the arcs of its pieces (the experiment page, "A closed
        /// run of chords, asked whole"). The stroke must have as many chords as this option
        /// asks, and no fewer than eight where its mean step is within
        /// ``maximumLineStepDeg`` or seven where it is over it, so 7 and 8 read the same
        /// strokes whole but for those of seven chords, and a larger value leaves the strokes
        /// of fewer chords than it to be read as before.
        public var minimumLineSegments: Int
        /// The largest sweep of one chord of a run of chords over the smallest.
        public var maximumStepRatio: Double
        /// The smallest radius of a circle or an arc, in millimetres on the paper.
        ///
        /// It is asked of every fit but one kind. With ``gridGapCircles`` on, on a page that
        /// shows a grid, a stroke of four curves that a driver started half a step off its end
        /// is a `CIRCLE` in a box of a whole number of steps, and the least such circle is half
        /// a step in radius: 0.042 mm at 300 to the inch and 0.021 at 600, under the default of
        /// 0.05. For that circle this option is not asked while it is at its default or under
        /// it. A value over the default is asked of it as of every other fit, and a stroke
        /// whose circle is smaller is then left as it was read.
        public var minimumRadius: Double
        /// The largest radius accepted, in millimetres on the paper.
        public var maximumRadius: Double
        /// The least an arc bows from the chord between its ends, in millimetres on the paper;
        /// 0, the default, for no limit.
        ///
        /// A bow of a few times the noise of the points is not told from a straight line, and
        /// the radius fitted to it means little. It is the limit to set for input whose noise
        /// is large, as a traced scan's is (``traced(pixel:)``). No `ARC`, `CIRCLE` or
        /// `ELLIPSE` that ``PDF/Page/fittedDrawing(_:)`` makes bows less than it, whichever
        /// rule found the shape, but for the one case last below. A shape it refuses is read as
        /// if that rule had not found it, which may leave lines, smaller arcs that pass, or a
        /// spline, which is no arc. What it leaves is free for the rules that come after, so a
        /// shape beside it can be read differently, or lost with it. A circle of
        /// ``closedCurveCircles`` is not lost because the arcs the tolerances took of it bow
        /// too little.
        ///
        /// - An arc of a circle of under half a turn bows by the distance of its middle from
        ///   its chord; a longer one, and a circle, by its radius.
        /// - An arc of an ellipse of under half a turn of its parameter bows by the distance
        ///   from the chord of the point at its middle parameter; a longer one, and a whole
        ///   ellipse, by its semi-minor axis.
        /// - Arcs that are joined are asked as the one they make, not each by itself.
        /// - A dashed circle or arc (``dashedLines``) is asked of all its dashes, from the
        ///   start of the first to the end of the last, and a dashed ellipse, which is only
        ///   taken whole, by its semi-minor axis. Dashes that are merged and claimed as no
        ///   shape are not asked.
        /// - Arcs of one circle stroked in different dash patterns stay separate arcs, and
        ///   where one circle fits them together they are asked of the whole they make, as
        ///   ``minimumSweepDeg`` asks them: one of them may bow less than this by itself.
        public var minimumSagitta: Double
        /// How far a point of a run of chords may lie from the circle, as a multiple of the step of
        /// the grid the writer rounded the subpath's coordinates to, where that is more than
        /// ``lineTolerance``; 0 for ``lineTolerance`` alone.
        ///
        /// A printer driver that draws a circle as chords at its device resolution leaves every
        /// vertex off the circle by up to 0.71 of a step, which is more than ``lineTolerance`` where
        /// the step is 0.12 point or more. The grid is found from the subpath's own
        /// coordinates (``ArcFit/gridStep``).
        public var gridLineTolerance: Double
        /// The finest grid step, in millimetres on the paper, that ``gridLineTolerance`` is applied
        /// to.
        ///
        /// A finer grid is a writer that keeps arcs as curves (Distiller's 1/1200 inch is 0.021
        /// mm), so the chords it draws are a CAD's own polylines. The default, with
        /// ``gridLineMaximumStep``, is the two grids measured against references: 1/600 inch
        /// (0.042 mm) and 1/300 inch (0.085 mm). A grid of 0.1 point (0.035 mm), which SOLIDWORKS
        /// and macOS write, has no reference and cuts a thread of chords into arcs, so it is left
        /// out.
        public var gridLineMinimumStep: Double
        /// The coarsest grid step that ``gridLineTolerance`` is applied to, in millimetres on the
        /// paper.
        public var gridLineMaximumStep: Double
        /// The smallest radius, in steps of that grid, at which ``gridLineTolerance`` is applied.
        public var gridMinimumRadius: Double
        /// The shortest mean chord, in steps of that grid, of a run that needs
        /// ``gridLineTolerance``.
        ///
        /// Chords of about two steps are what a driver at device resolution draws; finer chords say
        /// nothing about a circle. It is also the shortest chord, on its circle, of a closed
        /// stroke of fewer chords than ``maximumLineStepDeg`` allows that is asked whole
        /// (``chainCircles``).
        public var gridMinimumChord: Double
        /// The longest mean chord, in steps of that grid, of a run that needs
        /// ``gridLineTolerance``.
        ///
        /// A driver at device resolution draws chords of one and a half to three steps. Longer
        /// ones are a CAD's own polyline, which this was not measured on. It is also the longest
        /// chord, on its circle, of a whole turn of chords on such a grid that the calibrated
        /// test takes for a circle (``chainCircles``): a closed stroke asked whole, of any
        /// number of chords, and a run of the test's search that goes all the way round. A
        /// regular polygon has the vertices of a circle cut in equal steps, and one of the
        /// size of a symbol has sides of more steps than that, so a whole turn in longer
        /// chords is a polygon and stays its chords (issue 108), and so does a whole circle
        /// the tolerances made of such chords there. A true circle that a writer cut into
        /// longer chords stays its chords with it: `.infinity` reads such a turn as a circle
        /// again, polygons included.
        public var gridMaximumChord: Double
        /// Whether a run taken under ``gridLineTolerance`` takes in a shorter chord at either end
        /// that lies on its circle too.
        ///
        /// A driver at device resolution cuts a circle into equal chords and leaves a shorter one
        /// at the arc's end, which the rounding can push past the step ratio or the tolerance, so
        /// without this it stays a line and the arc ends a chord early. Runs held to
        /// ``lineTolerance`` alone leave an odd chord out, as they always did.
        public var gridAbsorbEndChords: Bool
        /// The standard deviation of one coordinate of the file on the paper, in millimetres, or
        /// `nil` (the default) to take it from the file.
        ///
        /// It sets how far a chain of curves may lie from a circle and how well a radius is known
        /// (``ArcFit/radiusSigma``). A writer that rounds coordinates to a grid of `g` leaves
        /// `g / sqrt(12)`. Where this is `nil` the grid is read from the file: the one the
        /// subpath's own coordinates lie on, else the one most of the page's subpaths lie on, else
        /// the producer's (Acrobat PDFWriter rounds to 0.1 point, 0.0353 mm on the paper, and
        /// Acrobat Distiller to 1/1200 inch, 0.0212 mm), else 0.0005 mm, which a writer that keeps
        /// six decimals still leaves. A value here replaces all of that.
        public var coordinateNoise: Double?
        /// Whether a chain of two or more Bezier curves that no circle or arc took is one spline
        /// instead of one for each curve (the default).
        ///
        /// The spline is the curves (no fit, no sampling): a double knot where two meet with one
        /// tangent, where a joint is smooth to within the writer's rounding the handles either side
        /// are first set along one direction. A joint that turns more than ``cornerDeg``, or more
        /// than the rounding explains, is a corner and ends the chain. A chain that is replaced is
        /// one entity tagged `FITTED`, and ``FittedDrawing/chains`` says whether the test of a
        /// circle takes it for one.
        public var splineChains: Bool
        /// Whether a chain of curves that the calibrated test takes for one circle or arc is
        /// one (the default), though arc recovery's tolerance did not.
        ///
        /// The test (``CircleTest``) reads the cubic and quartic terms of the chain's departure
        /// from its best circle against the file's noise; the chain must also lie within
        /// ``tolerance`` (or the relative one, or three and a half sigma, whichever is most) of the
        /// circle, sweep ``minimumCurveSweepDeg`` and go one way round. Such a fit has
        /// ``ArcFit/decidedBy`` `.test`.
        ///
        /// The option also governs the same test on runs of chords on a grid of 0.04 to 0.09
        /// mm, and one rule that comes before its search: a stroke of chords alone that closes
        /// on itself is asked whole whether it is one circle. It is one where one circle is
        /// within three and a half sigma of every vertex, the mean step of its chords is at
        /// most ``maximumLineStepDeg`` (15 chords or more at the default), it has at least
        /// ``minimumLineSegments`` chords and no fewer than eight, and its vertices are those
        /// of a circle a driver cut: some circle, stepped round by one angle, has a place
        /// within half a grid step, in x and in y, of each vertex in turn, the chord that
        /// closes the stroke being what the steps leave. The arcs that arc recovery's
        /// tolerances took of that stroke's chords are then released and the stroke is one
        /// circle, fitted to its vertices with the closing one counted once. A stroke that
        /// is refused is read as it is without the rule.
        ///
        /// The places are those of equal steps, so a true circle of under ten grid steps
        /// that a writer cut unevenly is refused with the ovals (issue 105): of 160
        /// hand-built ones of 5 to 9 steps, 139 are a circle where the steps are within 5
        /// in 100 of their mean, 76 within 10 and 16 within 20. No stroke of the paired
        /// sheets is such a circle, and asking only for a circle through the rounding of
        /// each vertex reads five times the ovals this does. From ten grid steps the
        /// tolerances read such a circle before the rule is asked.
        ///
        /// The vertices of a regular polygon are those of such a cut, so the length of the
        /// chords is asked too (issue 108): where the chord of the turn over their number, on
        /// the stroke's circle, is over ``gridMaximumChord`` grid steps, the stroke is a
        /// polygon. It stays its chords: the arcs the tolerances took of its sides are
        /// released, and neither the test's search nor the splines of chords make anything
        /// of them. Three things this does not reach. A stroke one arc of which is also
        /// drawn in another subpath is left as it was read. Where a polygon's stroke does
        /// not close and the tolerances took an arc of a few of its sides, the search does
        /// not see the turn whole and the arc stays. And the rule is of these grids only: on
        /// a finer one, or at full precision, the tolerances read a regular polygon of
        /// sixteen sides or more as a circle (issue 130). A driver
        /// cuts a circle of any size into chords of about two grid steps, and a polygon of
        /// sixteen sides has sides of over three from a circumradius of 7.7 steps, one of
        /// thirty-two from 15.3. A polygon in shorter sides is within 0.16 of a grid step of
        /// the circle through its corners, which is under the rounding, and is read as that
        /// circle.
        ///
        /// A stroke whose mean step is over ``maximumLineStepDeg`` (7 to 14 chords at the
        /// default: a circle of a quarter of a millimetre on a grid of 300 to the inch) is
        /// asked the same where it has seven chords or more and two marks of a turn a driver
        /// cut, since a regular polygon is a circle stepped by one angle too and the
        /// vertices alone do not tell them apart. Its chords are of the length a driver
        /// cuts: the chord of the turn over their number, on the stroke's circle, is
        /// ``gridMinimumChord`` to ``gridMaximumChord`` grid steps. And its first vertex is
        /// written twice, as the one driver this was measured on begins every circle and
        /// ellipse it draws: a stroke that only ends where it started, as a CAD's own
        /// polygon does, is not asked. Such a stroke is asked from seven chords whatever
        /// ``maximumLineStepDeg`` is, so a larger step reads no less.
        ///
        /// The marks do not tell everything. A polygon in such chords that does start so
        /// (an octagon of 2 to 3.9 grid steps of circumradius, twelve sides of 2.9 to 5.8;
        /// at the largest fourteen sides of 6.7 steps, which is 13.5 grid steps across or
        /// 1.14 mm at 300 to the inch) is read as the circle through its corners, which it
        /// stands off by 0.35 of a grid step at most. So is a small oval that starts so,
        /// since the driver's ellipses do: one of 3.0 by 2.6 grid steps at 33 placements of
        /// 40. A stroke of fifteen chords or more is asked without the marks, whatever its
        /// first vertex: only the length of its chords tells a polygon there.
        ///
        /// A run of chords that the test's own search finds going all the way round is asked
        /// the same of its vertices, and is no circle where they are not those of such a
        /// cut, or where its chords are over ``gridMaximumChord`` grid steps, provided its
        /// circle has 1.41 grid steps or more of circumference to a chord.
        /// A finer run is read by the test alone, since rounding can put two places of a
        /// finer cut on one vertex: a closed oval or a square with rounded corners in such
        /// chords can still be read as a circle.
        ///
        /// A stroke of curves alone that closes on itself, of which arc recovery's tolerances
        /// took arcs that are no whole circle, is asked whole as well where
        /// ``closedCurveCircles`` is on, which has the rule and its limit.
        public var chainCircles: Bool
        /// Whether a stroke of curves alone that closes on itself, of which arc recovery's
        /// tolerances took arcs that are no whole circle, is asked whole whether it is one
        /// circle (the default).
        ///
        /// It needs ``chainCircles``: with that off this is off. It is one circle, with
        /// `decidedBy == .test`, where all of it is within the tolerance in force (the larger
        /// of ``tolerance`` and ``relativeTolerance`` times the radius), or 3.5 noises where
        /// that is more, of one circle, and goes once round it with no part drawn twice. The
        /// arcs are then released. Without the rule a circle of a few grid steps is two arcs
        /// of two circles, and one that starts on the short curve a driver puts between two
        /// halves is an arc a degree short of the turn; `false` gives that read, which is that
        /// of 0.16.0.
        ///
        /// Where the 3.5 noises are at least the tolerance in force (at the defaults a grid
        /// of 0.0099 mm or coarser and a circle of up to 2,526 grid steps in radius, 53.5 mm
        /// on a grid of 0.0212 mm), the second to the sixth harmonic of the stroke's distance
        /// from the circle must also be together under a limit (``TurnHarmonics``).
        /// Otherwise the tolerance alone decides, as it does for a run of arc recovery: a
        /// rounded square that is within the tolerance of a circle all the way round is one.
        ///
        /// The level of the harmonics is nominal and errs towards refusing: of true circles
        /// rounded to a grid it refuses none in 4 curves, 6 per cent in 6, 22 in 8, 47 in 12
        /// and 66 in 32, and those stay the arcs they were.
        ///
        /// The stroke must also be cut as a circle is cut, where ``closedCurvePieces`` is on.
        ///
        /// The limit: a shape cut as a circle is, whose harmonics are no larger than a
        /// rounded circle's, is read as a circle. On a grid that is a shape with no sides
        /// (an oval, four curves with long handles, a lens of two arcs, an obround a tenth
        /// longer than wide), and a polygon with rounded corners while it is small: its
        /// sides are then curves of the cut whose sweep differs from the corners' by less
        /// than the rounding of two ends allows. Of hand-built shapes at 40 placements, the
        /// largest half-width at which any is a circle, on grids of 0.085, 0.042 and
        /// 0.021 mm: a square with corners of 0.8 of its half-width 0.42, 0.2 and 0.2 mm (5,
        /// 4.7 and 9.4 steps), a hexagon 0.75, 0.3 and 0.3 mm (8.9, 7.1 and 14.2 steps), a
        /// pentagon 0.3, 0.2 and 0.3 mm, a triangle 0.2, 0.1 and 0.075 mm, an octagon 2.5,
        /// 1.0 and 0.75 mm (2.5 mm is the largest tried), an obround a tenth longer than
        /// wide 0.75, 0.3 and 0.2 mm. Between 3 and 6 steps on the 0.085 mm grid a hexagon
        /// with corners of 0.6 of its half-width is a circle at 31, 22, 8 and 9 of 40. Such
        /// a circle is within about half a grid step of the outline (1.2 steps at most).
        /// The README and the experiment page have every figure.
        public var closedCurveCircles: Bool
        /// The largest turn, in degrees, that two curves may make where they meet and still be one
        /// chain, whatever the rounding of the file allows.
        public var cornerDeg: Double
        /// Whether a smooth stretch of curves or of short lines that is an ellipse or an elliptical
        /// arc is one (the default), as a DXF `ELLIPSE`, and not a spline or chords.
        ///
        /// See ``EllipseFit`` for what is asked of it. A circle is never an ellipse: the stretch
        /// must be beyond what the file's noise leaves a circle, and its axes at most
        /// ``maximumEllipseRatio`` apart.
        public var ellipses: Bool
        /// The smallest ratio of the minor axis to the major of an ellipse that is taken.
        public var minimumEllipseRatio: Double
        /// The largest ratio of the minor axis to the major of an ellipse that is taken: a
        /// rounder one is a circle, or nothing the file's noise says apart from one.
        public var maximumEllipseRatio: Double
        /// The least a chord run's ellipse must improve on its best circle, as a chi square over
        /// the file's noise: 25 is about one in a million where it is a circle.
        public var ellipseImprovement: Double
        /// The fewest points a stretch has for an ellipse to be fitted.
        public var minimumEllipsePoints: Int
        /// The least semi-minor axis an ellipse has, in units of 1.5 standard deviations of the
        /// writer's noise.
        ///
        /// A small oval is told from a shape that is no ellipse (a superellipse of exponent 2.5,
        /// say) by the noise alone: on the synthetic study such shapes were taken for ellipses
        /// 62 per cent of the time under 25 units, 36 per cent from 50 to 100, 11 per cent from
        /// 100 to 150 and 2 per cent from 150, where real ellipses were taken from 50 on. At the
        /// default of 100 an ellipse needs a semi-minor axis of about 1.5 mm on the 0.0353 mm
        /// grid of Acrobat PDFWriter and 0.9 mm on Distiller's. For curves the noise is the larger
        /// of the file's and a 3.5th of ``tolerance``, so a writer with exact coordinates is read
        /// at the tolerance (0.43 mm).
        public var minimumEllipseSize: Double
        /// Whether a run of many short straight segments that is no circle, arc or ellipse and
        /// runs smoothly is one spline, within ``smoothChordTolerance`` noise of its vertices
        /// (the default), where a writer drew a smooth curve as chords.
        ///
        /// A run is cut at every turn over ``cornerDeg`` (and what the writer's rounding of the
        /// vertices explains), must have ``minimumSmoothChords`` distinct vertices and turn by at
        /// least ``minimumSmoothTurnDeg`` from end to end, and the spline, which needs at most a
        /// third as many control points as there are vertices, may stand off a chord between its
        /// ends by no more than that and the chord's sagitta, and must stay within
        /// ``smoothChordTolerance`` noises of every vertex. A real polyline with corners stays
        /// lines, and so does a run whose spline swings away from a chord between its ends.
        public var smoothChords: Bool
        /// The fewest distinct vertices a run of chords has to become a spline.
        public var minimumSmoothChords: Int
        /// The least a run of chords turns, end to end, to become a spline, in degrees: a run that
        /// is nearly straight stays a polyline.
        public var minimumSmoothTurnDeg: Double
        /// How far the spline of a run of chords may stay from the vertices, in standard
        /// deviations of the writer's noise (read as an ellipse's chords are, at 1.5 times the
        /// rounding).
        public var smoothChordTolerance: Double
        /// How far, in standard deviations of the writer's noise, a single Bezier curve may lie
        /// from its circle, beyond the error of the usual approximation of an arc by one curve,
        /// to be an arc. `nil`, the default, holds it to ``tolerance`` as a longer run is held.
        ///
        /// A single curve of an elliptical arc or of a spline passes the tolerance as easily as
        /// an arc does, and 3.5 here (the bound `singleCurveBound` gives) rejects nearly all of
        /// them: on the synthetic pairs that raises the precision of arcs from 41 to 46 per cent
        /// to 58 per cent for the writers of Bezier curves with no loss of recall. On the real
        /// drawings it also rejects true arcs of writers whose rounding the file does not show
        /// (236 of 246,228 matched arcs in the TECS pairs, with 118 false fits): the experiment
        /// page has the numbers, and this is why it is off.
        public var singleCurveNoises: Double?
        /// When a run of Bezier curves that one circle fits is given back to the curve it is a
        /// piece of, and is no arc.
        public enum Continuation: String, Sendable {
            /// Never: a run is judged alone, by the tolerances.
            case never
            /// Where another curve carries the run on, and the run's own curvature changes along
            /// it.
            case changing
            /// Wherever another curve carries the run on.
            case always
        }

        /// When a run of Bezier curves that one circle fits is left to the curve it is a piece
        /// of, and is no arc.
        ///
        /// A writer draws an ellipse or a spline as several Bezier curves, and a short one of
        /// them lies within ``tolerance`` of a circle as easily as an arc does. An arc ends at a
        /// corner, on a line, or on a curve of another curvature; a piece of a longer curve is
        /// carried on, by the next curve of its subpath or by one of another subpath that ends
        /// where it does, with the same tangent and the same curvature
        /// (``continuationCurvature``), off its circle. Such a run is given back to the curves
        /// of its subpath, which with it may be one ellipse or one spline where they were
        /// several pieces; pieces in different subpaths stay a curve each. A whole circle is
        /// never given back, and of arcs joined across strokes only the one carried on is.
        ///
        /// ``Continuation/changing`` also asks that the curvature of the run's own curves change
        /// along it, by 15 per cent or more: a curve drawn as an arc has one curvature from end
        /// to end. ``Continuation/always`` does not ask, and so also gives back a piece too short
        /// to show a change. With it go true arcs: an arc that a curve of the same curvature at
        /// the joint runs on from (a transition curve, a blend, the next piece of a spiral), and
        /// the arcs of a writer that draws one circle in arcs that do not quite agree.
        ///
        /// It is ``Continuation/never`` by default. On the synthetic pairs `changing` lifts the
        /// precision of arcs for the writers of Bezier curves by 2 to 9 points and `always` by 4
        /// to 25, with no arc of the truth lost; on real drawings both also give back arcs the
        /// reference has (52 and 371 of 246,229 matched arcs in the TECS pairs, with 69 and 182
        /// unmatched fits). The experiment page has the numbers.
        ///
        /// A joint is read on the noise of the file's coordinates, and on the least a file has
        /// where ``coordinateNoise`` says there is none. A curve with no handle at the joint (the
        /// `v` and `y` operators) has no curvature there and carries nothing on.
        public var curveContinuation: Continuation
        /// How far apart the curvatures of two curves may be where they meet, as a fraction of the
        /// larger, for one to carry the other on (``curveContinuation``), beyond what the
        /// rounding of the file's coordinates does to them.
        ///
        /// Two pieces of one curve have one curvature where they meet; two arcs that meet with
        /// one tangent have the curvatures of their two radii, so arcs whose radii are within
        /// this of each other are not told from one curve. A negative value, or one that is
        /// no number, carries nothing on.
        public var continuationCurvature: Double
        /// Whether a dashed line, circle or arc that the writer drew dash by dash is taken for
        /// the one dashed entity it is.
        ///
        /// Such a line is short solid strokes with no dash array. The option says whether a run
        /// of them is recovered, and whether its strokes are then marked with its line type or
        /// made one `LINE`, `CIRCLE` or `ARC` (``DashRecovery``). Off by default.
        ///
        /// The Acrobat printer drivers write every dashed line so. On the TECS pairs the
        /// recovery gives a dashed line type to about four in five of the 164,889 entities that
        /// lie on a dashed reference entity, and to a few hundred that lie on a solid one,
        /// which is why it is an option: the experiment page has the counts and lists the
        /// cases ("Dashed lines drawn as strokes" and "Dashed circles and arcs drawn as
        /// strokes").
        public var dashedLines: DashRecovery
        /// Whether a stroke of curves alone whose start a driver rounded to the page's grid
        /// is a `CIRCLE` (the default): two rules, both off with `false`.
        ///
        /// A driver that lays a page out in whole device units writes the start of a circle
        /// as a whole number of them, half a unit from where its last curve ends (Acrobat
        /// PDFWriter does: 0.021 mm at 600 to the inch, 0.042 at 300). The grid is read from
        /// the page: the greatest step that the start of every stroked subpath and the end of
        /// every straight segment is a whole number of. A page that shows no grid is read as
        /// before.
        ///
        /// **The gap.** An arc that is the whole of its subpath, with no chord in it, is a
        /// circle where its ends are within 0.51 of a step of each other and the sweep it
        /// lacks is no more than 1.1 times what that gap subtends on its circle, nor than 20
        /// degrees. Nothing is fitted again: the circle is the fit the arc had, in the arc's
        /// place among the entities, and ``ArcFit/decidedBy`` is what it was. With `false`
        /// such a circle is an `ARC` of 341 to 359.7 degrees.
        ///
        /// **The start.** A subpath of four curves and nothing else, whose start is off the
        /// end of its last curve by no more than 0.51 of a step, is read with the start put
        /// where that curve ends. It is a circle where the four curves then go once round and
        /// close within a fifth of a per cent of the radius, in a box of a whole number of
        /// steps. This is the driver's circle of one unit, of which the tolerances take no
        /// whole arc. The circle is fitted anew, over the stroke read from its end. It
        /// replaces what the stroke was: an `ARC` of two of its curves and a `SPLINE` of the
        /// rest, so one entity where there were two, or a `SPLINE` alone, which had no fit.
        /// Its radius may be under ``minimumRadius`` at that option's default (half a step:
        /// 0.042 or 0.021 mm); a value of that option over its default is asked. With `false`
        /// the stroke is the arc and the spline, or the spline.
        public var gridGapCircles: Bool
        /// Whether an arc of curves whose strokes close on themselves in the file, with only
        /// a straight piece of curve one step of the page's grid long between its two ends,
        /// is a `CIRCLE` (the default).
        ///
        /// Acrobat Distiller draws some circles as two half strokes that meet exactly, one of
        /// them with a `c` operator one device step long at each end. The arc joined from the
        /// two lacks one of those pieces (2.2 degrees at 0.55 mm) and was an `ARC` of 357.8
        /// to 359.1 degrees with a gap of one step. It is a circle where its subpaths make
        /// one closed loop, all that they have beside the arc is one curve no longer than a
        /// step with its control points along its chord, that curve runs from one end of
        /// the arc to the other, and the arc is short of the turn by no more than 20
        /// degrees. With ``closedCurvePieces`` on, the loop must also be cut as a circle is
        /// cut, the one curve being a hook of the cut (issue 164): a small polygon with
        /// rounded corners can otherwise be all arc but one side of a step, and was a
        /// `CIRCLE`. The circle is the fit the arc had, and the piece is part of it and no
        /// entity of its own. A straight segment between the ends is not taken by this rule
        /// (arc recovery may have taken it already). A page that shows no grid is read as
        /// before. It is not an argument of the initialiser: set it on a value.
        ///
        /// With `false` this rule is off, which is the read of 0.21.0 on every page that was
        /// measured (2,426). It is not that read by construction: the page's grid is found
        /// on more pages than in 0.21.0 (``PageGrid``, issue 147) with no option, and
        /// ``gridGapCircles`` asks that grid. No fit changed by it on the pages measured; on
        /// another page, a caller who wants the older read of the strokes those two rules
        /// ask sets `gridGapCircles` to `false` as well.
        public var bridgedCircles = true
        /// Whether a closed stroke of curves that ``closedCurveCircles`` asks whole, and a loop
        /// that ``bridgedCircles`` closes, must be cut as a circle is cut (the default).
        ///
        /// A writer cuts a circle into curves of one sweep, and the one driver measured puts
        /// a piece of one device step where each of its two halves ends. So the stroke may
        /// have two hooks at most (a curve whose chord is no more than 1.5 steps of the
        /// file's rounding, or three times ``tolerance`` where that is more, and under a
        /// third of the stroke's longest chord; one curve of no length is not counted), and its
        /// other curves each sweep the same angle about the centre, to within what two
        /// ends moved by the bound on a point add to one. A square or a hexagon with rounded
        /// corners has a side between every two corners and fails one or the other. Where
        /// the tolerance decides and not the noise (numbers finer than the tolerance), the
        /// stroke is also within a fifth of a per cent of the radius of its circle, with 3.5
        /// noises and half its longest hook more. A stroke that is refused is read as with
        /// ``closedCurveCircles`` off: the arcs the tolerances took and the splines of the
        /// rest. The loop that ``bridgedCircles`` closes is asked for its hooks and sweeps
        /// only, with the step of the page's grid as the rounding, and a refused one is
        /// read as with that option off. `false` gives the read of 0.22.0. It is a
        /// property and not an argument of the initialiser: set it on a value.
        ///
        /// What it costs: a true circle cut into so many curves that rounding leaves three
        /// or more of them under a third of the longest stays the arcs it was before
        /// 0.17.0. Hand-built on a grid of 0.085 mm: 32 of 3,600 circles of 2 to 300 steps
        /// of radius, all in 16 or 32 curves at 2 to 5 steps, and 34 of 1,164 smaller ones,
        /// all in 8 or 12 curves at a radius of 1.2 steps or less; none on a grid of
        /// 0.021 mm. And a true circle that a writer cut into curves of unequal sweep (120,
        /// 120, 60 and 60 degrees, say) is refused where the difference is more than two
        /// ends moved by the bound add to a sweep. That matters only where the tolerances
        /// had already cut the stroke into arcs, and it then stays those arcs; none was
        /// found, and none was hand-built.
        ///
        /// Of the loops of ``bridgedCircles``, 9 hand-built true circles of 14 to 32 curves,
        /// 3 to 6 steps in radius, are refused. A polygon whose sides are written with `l` and
        /// rounded to nothing is not refused for those sides (issue 160).
        public var closedCurvePieces = true

        public init(
            tolerance: Double = 0.01, relativeTolerance: Double = 0.0004,
            lineTolerance: Double = 0.003, minimumSweepDeg: Double = 45,
            minimumCurveSweepDeg: Double = 25, maximumLineStepDeg: Double = 24,
            minimumLineSegments: Int = 7, maximumStepRatio: Double = 1.5,
            minimumRadius: Double = 0.05, maximumRadius: Double = 2_000,
            gridLineTolerance: Double = 1, gridLineMinimumStep: Double = 0.04,
            gridLineMaximumStep: Double = 0.09, gridMinimumRadius: Double = 10,
            gridMinimumChord: Double = 1.5, gridMaximumChord: Double = 3,
            gridAbsorbEndChords: Bool = true,
            coordinateNoise: Double? = nil, splineChains: Bool = true, chainCircles: Bool = true,
            closedCurveCircles: Bool = true, cornerDeg: Double = 10, ellipses: Bool = true,
            minimumEllipseRatio: Double = 0.25,
            maximumEllipseRatio: Double = 0.97, ellipseImprovement: Double = 25,
            minimumEllipsePoints: Int = 12, minimumEllipseSize: Double = 100,
            smoothChords: Bool = true,
            minimumSmoothChords: Int = 24,
            minimumSmoothTurnDeg: Double = 20, smoothChordTolerance: Double = 3,
            singleCurveNoises: Double? = nil, curveContinuation: Continuation = .never,
            continuationCurvature: Double = 0.05, dashedLines: DashRecovery = .off,
            gridGapCircles: Bool = true, minimumSagitta: Double = 0
        ) {
            self.tolerance = tolerance
            self.relativeTolerance = relativeTolerance
            self.lineTolerance = lineTolerance
            self.minimumSweepDeg = minimumSweepDeg
            self.minimumCurveSweepDeg = minimumCurveSweepDeg
            self.maximumLineStepDeg = maximumLineStepDeg
            self.minimumLineSegments = minimumLineSegments
            self.maximumStepRatio = maximumStepRatio
            self.minimumRadius = minimumRadius
            self.maximumRadius = maximumRadius
            self.gridLineTolerance = gridLineTolerance
            self.gridLineMinimumStep = gridLineMinimumStep
            self.gridLineMaximumStep = gridLineMaximumStep
            self.gridMinimumRadius = gridMinimumRadius
            self.gridMinimumChord = gridMinimumChord
            self.gridMaximumChord = gridMaximumChord
            self.gridAbsorbEndChords = gridAbsorbEndChords
            self.coordinateNoise = coordinateNoise
            self.splineChains = splineChains
            self.chainCircles = chainCircles
            self.closedCurveCircles = closedCurveCircles
            self.cornerDeg = cornerDeg
            self.ellipses = ellipses
            self.minimumEllipseRatio = minimumEllipseRatio
            self.maximumEllipseRatio = maximumEllipseRatio
            self.ellipseImprovement = ellipseImprovement
            self.minimumEllipsePoints = minimumEllipsePoints
            self.minimumEllipseSize = minimumEllipseSize
            self.smoothChords = smoothChords
            self.minimumSmoothChords = minimumSmoothChords
            self.minimumSmoothTurnDeg = minimumSmoothTurnDeg
            self.smoothChordTolerance = smoothChordTolerance
            self.singleCurveNoises = singleCurveNoises
            self.curveContinuation = curveContinuation
            self.continuationCurvature = continuationCurvature
            self.dashedLines = dashedLines
            self.gridGapCircles = gridGapCircles
            self.minimumSagitta = minimumSagitta
        }

        /// The smallest sweep, in degrees, of an arc of curves only: ``minimumCurveSweepDeg``, or
        /// ``minimumSweepDeg`` where that is smaller.
        var curveFloorDeg: Double { min(minimumCurveSweepDeg, minimumSweepDeg) }

        /// These options with no arc of fewer chords than ``ArcRecovery/firstRun``.
        ///
        /// They are those of the first search of a page: all that is found with them is found
        /// before any run of fewer chords is looked for.
        var longRunsOnly: PDF.ArcFitting {
            var options = self
            options.minimumLineSegments = max(minimumLineSegments, ArcRecovery.firstRun)
            return options
        }
    }

    /// A circle or arc recovered from a run of curves or of short lines, with how well it fits.
    public struct ArcFit: Sendable, Equatable {
        /// A whole circle, or an arc of one.
        public enum Shape: String, Sendable {
            case circle, arc
        }

        /// What the run was made of.
        public enum Input: String, Sendable {
            /// Bezier curves only.
            case curves
            /// Straight segments only (a flattened circle).
            case lines
            /// Both.
            case mixed
        }

        /// The provenance a ledger records for a value read from this fit.
        ///
        /// It is fitted, never drawn, so it can not grade its own source.
        public static let provenance = "FITTED"

        /// The index of the circle or arc in the drawing's `entities`.
        public var entityIndex: Int
        public var shape: Shape
        public var input: Input
        /// The centre, in millimetres on the paper.
        public var center: DXF.Point
        /// The radius over the whole run, in millimetres on the paper.
        public var radius: Double
        /// For an arc, where it starts, in degrees from 0 to 360; 0 for a circle.
        ///
        /// The arc sweeps counterclockwise from here to ``endDeg``, as a DXF `ARC` does, whichever
        /// way it was drawn.
        public var startDeg: Double
        /// For an arc, where it ends, in degrees; 360 for a circle.
        public var endDeg: Double
        /// The largest distance of the fitted points from the circle, in millimetres on the paper.
        ///
        /// The points are the vertices and samples along curves, and, for a run with curves, the
        /// middles of its chords. The middle of a chord of a run of chords only is not counted:
        /// such a run is a polygon on the circle.
        public var maxResidual: Double
        /// The root mean square of the distances of the vertices and curve samples, in
        /// millimetres on the paper.
        public var rmsResidual: Double
        /// The largest sweep of one segment over the smallest, near 1 for a circle cut in equal
        /// steps.
        public var stepRatio: Double
        /// The number of segments (lines and curves) the run replaced: those that have length,
        /// so a point a subpath repeats among them is none.
        public var segments: Int
        /// The operators that drew them, in order, each once.
        public var sources: [Source]
        /// The width the path was stroked with, in millimetres on the paper: that of the stroke drawn
        /// first, where a circle was drawn in several.
        public var lineWidth: Double
        /// The dash pattern the run was stroked with, in millimetres on the paper, as the lengths
        /// of its shortest period, drawn then skipped; empty for a solid line.
        ///
        /// This is what tells a hidden (dashed) arc from a visible one, and the entity's line
        /// type in the drawing is ``PDF/lineTypeName(ofDash:)`` of it. Every stroke of a joined
        /// run has this pattern, to within a rounding: arcs of different patterns are not
        /// joined. The lengths are those of the stroke drawn first, as ``lineWidth`` is, and are
        /// not rounded. A dash array with no gap in it, or with a length that is not a length,
        /// is a solid line.
        public var dash: [Double] = []
        /// The step of the grid the coordinates of the subpath the run is in lie on, in millimetres
        /// on the paper, or 0 for a subpath of fewer than 8 points.
        ///
        /// A writer's rounding, which ``PDF/ArcFitting/gridLineTolerance`` allows for between
        /// ``PDF/ArcFitting/gridLineMinimumStep`` and ``PDF/ArcFitting/gridLineMaximumStep``.
        /// Coordinates written to three decimals or more give a step of a thousandth of a point,
        /// which is none.
        public var gridStep: Double = 0
        /// The standard error of ``radius``, in millimetres on the paper, from the noise of the
        /// coordinates (``ArcFitting/coordinateNoise``, or the file's) and where the run's vertices
        /// lie round the circle; `nil` where the run has too few vertices to say.
        ///
        /// A short arc leaves the radius loose however exactly it was drawn: this says by how
        /// much. It counts the vertices of the run, not the points sampled along its curves,
        /// which are not measurements of their own.
        public var radiusSigma: Double?
        /// What decided that the run is a circle or arc.
        public var decidedBy: Decision = .gates

        /// What decided that a run is one circle or arc.
        public enum Decision: String, Sendable {
            /// One circle passes within the tolerances of ``PDF/ArcFitting`` of the run.
            case gates
            /// The calibrated test took a chain of curves for a circle where the tolerances did
            /// not (``PDF/ArcFitting/chainCircles``).
            case test
        }

        /// The point of the circle at `degrees` counterclockwise from the x axis, in millimetres
        /// on the paper.
        public func point(atDeg degrees: Double) -> DXF.Point {
            let angle: Double = degrees * Double.pi / 180
            return DXF.Point(center.x + radius * cos(angle), center.y + radius * sin(angle))
        }

        /// The sweep in degrees: 360 for a circle.
        public var sweepDeg: Double {
            shape == .circle ? 360 : (endDeg - startDeg + 720).truncatingRemainder(dividingBy: 360)
        }
    }

    /// A page as a drawing, with the circles and arcs recovered in it.
    public struct FittedDrawing: Sendable {
        /// The drawing, with the circles and arcs in place of the curves or lines they replaced.
        ///
        /// Each one's identity locator ends in `:FITTED`.
        public var drawing: DXF.Drawing
        /// One per circle or arc recovered, in the order of their entities.
        public var fits: [ArcFit]
        /// The number of Bezier curves the recovered circles and arcs replaced.
        public var curvesReplaced: Int
        /// The number of straight segments the recovered circles and arcs replaced.
        public var linesReplaced: Int
        /// The chains of curves taken as one spline each, in the order of their entities; empty
        /// unless ``ArcFitting/splineChains``.
        public var chains: [CurveChain] = []
        /// One per ellipse or elliptical arc recovered, in the order of their entities.
        public var ellipses: [EllipseFit] = []
        /// One per dashed line recovered from short solid strokes, in the order of their
        /// entities; empty unless ``ArcFitting/dashedLines`` asks for them.
        public var dashedLines: [DashedLine] = []
        /// One per dashed circle or arc recovered from short solid strokes, in the order of their
        /// entities; empty unless ``ArcFitting/dashedLines`` asks for them.
        ///
        /// They are not in ``fits``: a fit is a run of one stroke or of strokes that meet, and
        /// reports what an arc recovered from dashes has not (a step ratio, the segments
        /// replaced), while this reports the strokes and the pattern as ``dashedLines`` does.
        public var dashedArcs: [DashedArc] = []
        /// One per dashed ellipse recovered from short solid strokes, in the order of their
        /// entities; empty unless ``ArcFitting/dashedLines`` asks for them.
        ///
        /// A list of its own for the reason ``dashedArcs`` is; such an ellipse is not in
        /// ``ellipses``, which are the solid ones.
        public var dashedEllipses: [DashedEllipse] = []
        /// One per run of dashes that was given a line type and no shape, in the order of
        /// their entities; empty unless ``ArcFitting/dashedLines`` asks for them.
        ///
        /// Its strokes stay the entities they are in both modes. Every entity whose line type
        /// the recovery of dashes wrote is in one report of ``dashedLines``, ``dashedArcs``,
        /// ``dashedEllipses`` or this list, and in one only, so a line type on an entity that
        /// is in none of them is the one the file states.
        public var dashedStrokes: [DashedStrokes] = []

        /// The fit behind the entity at `index`, or `nil` when that entity was drawn as it is.
        public func fit(atEntity index: Int) -> ArcFit? {
            // ``fits`` are in the order of their entities, so look for the index by halving.
            var low = 0
            var high = fits.count
            while low < high {
                let middle = (low + high) / 2
                if fits[middle].entityIndex < index { low = middle + 1 } else { high = middle }
            }
            return low < fits.count && fits[low].entityIndex == index ? fits[low] : nil
        }

        /// The ellipse behind the entity at `index`, or `nil` when that entity is not one.
        public func ellipse(atEntity index: Int) -> EllipseFit? {
            ellipses.first { $0.entityIndex == index }
        }
    }
}
