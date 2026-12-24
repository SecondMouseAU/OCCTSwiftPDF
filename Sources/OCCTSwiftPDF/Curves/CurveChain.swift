// CurveChain.swift
// OCCTSwiftPDF
//
// What `fittedDrawing(_:)` reports for a chain of Bezier curves it drew as one spline.

import Foundation

extension PDF {
    /// A chain of two or more Bezier curves, or a run of many short chords, that no circle, arc
    /// or ellipse took, drawn as one spline, with what the test of a circle makes of it.
    ///
    /// The spline is the curves, with a double knot at each joint where the two have the same
    /// tangent: where a writer's rounding left a joint a little off, the handles either side are
    /// set along one direction first (``adjustment``). The test reads the cubic and quartic terms
    /// of the chain's departure from its best circle, over points sampled along it: whether they
    /// are significant, and how much the curvature changes along it. The noise it assumes is
    /// ``ArcFitting/coordinateNoise``, or the file's (see ``NoiseSource``), and the sampled points
    /// are not independent measurements, so ``chiSquare`` and ``radiusSigma`` are not calibrated
    /// for a chain as they are for the vertices of a run of chords.
    public struct CurveChain: Sendable, Equatable {
        /// The index of the spline in the drawing's `entities`.
        public var entityIndex: Int
        /// The Bezier curves it replaced.
        public var curves: Int
        /// The control points it has, where the curves had `3 * curves + 1`: one fewer for each
        /// joint where the curves have the same tangent.
        public var controlPoints: Int
        /// The operators that drew the curves, in order, each once.
        public var sources: [Source]
        /// What the spline replaced: ``ArcFit/Input/curves`` for a chain of Bezier curves, which
        /// the spline is exactly, or ``ArcFit/Input/lines`` for a run of chords (``curves`` is
        /// then the number of chords), which it smooths.
        public var input: ArcFit.Input = .curves
        /// For a run of chords, an upper bound, in millimetres on the paper, on how far the spline
        /// is from the chords anywhere along it, and on how far a vertex is from the spline; 0 for
        /// curves.
        ///
        /// Between two vertices the spline stands off the chord by about its sagitta, so this is
        /// commonly larger than the tolerance the vertices are held to.
        public var maxError: Double = 0
        /// The farthest a control point of the curves moved to make a joint exactly smooth, in
        /// millimetres on the paper; 0 where every joint was.
        ///
        /// A joint is made smooth only where the writer's rounding of its coordinates (the grid
        /// found in the file, or the producer's) explains the turn, so this is at most about the
        /// rounding.
        public var adjustment: Double = 0
        /// Whether the chain is one circle, by the test; `nil` where there were too few points
        /// to run it.
        public var isCircular: Bool?
        /// The best circle's radius over the chain, in millimetres on the paper.
        public var radius: Double?
        /// The standard error of ``radius``, from the noise of the coordinates.
        public var radiusSigma: Double?
        /// The largest change of curvature along the chain as a fraction of the circle's.
        public var curvatureVariation: Double?
        /// The significance of the cubic and quartic terms (two degrees of freedom: 9.21 is the
        /// 1 per cent point).
        public var chiSquare: Double?
        /// The dash pattern the curves or chords were stroked with, in millimetres on the paper,
        /// as the lengths of one period, drawn then skipped; empty for a solid line.
        ///
        /// A chain lies in one subpath, so it has one pattern, read as ``ArcFit/dash`` is. The
        /// entity's line type in the drawing is ``PDF/lineTypeName(ofDash:)`` of it.
        public var dash: [Double] = []
    }
}
