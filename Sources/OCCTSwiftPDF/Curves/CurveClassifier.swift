// CurveClassifier.swift
// OCCTSwiftPDF
//
// What a stretch of Bezier curves is that no arc recovery took, tried in order: one circle or arc
// (the calibrated test of `CircleTest`, with the radius's standard error), and otherwise one
// spline that is the curves exactly. A stretch of one curve is left as the curve it is unless it is
// a circle.

import Foundation

/// A circle or arc that a chain of curves is.
struct CurveCircle: Sendable {
    var arc: RecoveredArc
    var test: CircleTest
}

/// A spline that a run of chords is smoothed to.
struct ChordSpline: Sendable {
    var spline: BSpline2D
    /// The chords it replaces.
    var chords: Int
    /// The farthest it is from the chords over its whole length, or a vertex from it, in
    /// millimetres on the paper: an upper bound.
    var maxError: Double
}

/// A spline that a chain of curves is.
struct CurveSpline: Sendable {
    var spline: BSpline2D
    /// The curves it replaces.
    var curves: Int
    /// The farthest a control point moved to make each joint exactly smooth, in millimetres on
    /// the paper: at most what the writer's rounding moved them.
    var adjustment: Double
    /// What the test of a circle makes of the chain, where it could run.
    var test: CircleTest?
}

enum CurveClassifier {
    /// The points a stretch of curves is tested on (its vertices and eight samples along each
    /// curve), and each one's distance along the stretch.
    static func samples(_ curves: [ArcElement]) -> (points: [SIMD2<Double>], positions: [Double]) {
        var points = [curves[0].start]
        for curve in curves { points += curve.samples }
        var positions = [0.0]
        for (a, b) in zip(points, points.dropFirst()) {
            let d = b - a
            positions.append(positions[positions.count - 1] + (d.x * d.x + d.y * d.y).squareRoot())
        }
        return (points, positions)
    }

    /// The circle or arc the curves in `range` of `elements` are, if the test takes them for one.
    ///
    /// It needs the curves' points to be taken for a circle by the test at noise `sigma`, to lie
    /// within the legacy tolerance or 3.5 sigma of it where that is more, to go one way round and
    /// not more than once, and to sweep at least the floor for curves. A point the subpath
    /// repeats between two of the curves is in `range` and is none of them.
    static func circle(
        _ elements: [ArcElement], range: Range<Int>, sigma: Double, grid: Double,
        _ options: PDF.ArcFitting
    ) -> CurveCircle? {
        let curves = elements[range].filter { !$0.isPoint }
        let (points, positions) = samples(curves)
        guard
            let test = CircleTest.run(
                points: points, positions: positions, length: positions[positions.count - 1],
                sigma: sigma),
            test.isCircular
        else { return nil }
        return built(
            test, points: points, curves: curves, range: range, sigma: sigma, grid: grid, options)
    }

    /// The circle or arc of `test` as the fit of `curves`, whose samples are `points`, if it is
    /// of a size the options allow, the points lie within the legacy tolerance or 3.5 sigma of
    /// it where that is more, and they go one way round, not more than once, over at least the
    /// floor for curves.
    ///
    /// Whether the points are a circle's is the caller's to ask: by the test's own verdict for
    /// a chain (``circle(_:range:sigma:grid:_:)``), by the harmonics of a whole turn for a
    /// stroke that closes (``closedCurveCircle(_:sigma:grid:_:)``).
    static func built(
        _ test: CircleTest, points: [SIMD2<Double>], curves: [ArcElement], range: Range<Int>,
        sigma: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> CurveCircle? {
        guard test.circle.radius >= options.minimumRadius,
            test.circle.radius <= options.maximumRadius
        else { return nil }
        let tolerance = max(
            options.tolerance, options.relativeTolerance * test.circle.radius, 3.5 * sigma)
        guard test.maxResidual <= tolerance else { return nil }
        let keptIndices = DistinctPoints.indices(points)
        let kept = keptIndices.map { points[$0] }
        let (total, steps) = ArcRecovery.walk(kept, about: test.circle)
        // One curve is held to what an arc drawn as one leaves, as arc recovery holds it, where
        // the options ask.
        if let noises = options.singleCurveNoises, curves.count == 1,
            test.maxResidual
                > ArcRecovery.singleCurveBound(
                    radius: test.circle.radius, sweep: total, sigma: sigma, noises: noises)
        {
            return nil
        }
        let direction: Double = total >= 0 ? 1 : -1
        let backwards = ArcRecovery.backwardsBound(tolerance: tolerance, radius: test.circle.radius)
        guard !steps.contains(where: { $0 * direction < -backwards }),
            abs(total) <= 2 * .pi + ArcRecovery.overdraw,
            abs(total) >= options.curveFloorDeg * .pi / 180 - 1e-9,
            !ArcRecovery.isTooFlat(radius: test.circle.radius, sweep: total, options)
        else { return nil }
        // The sweep of each curve, to say how evenly the chain is cut. A step belongs to the curve
        // that owns the point it arrives at. `steps` has one entry per point kept, which is fewer
        // than the samples where a repeated vertex was taken out, so a step is placed by the
        // point it ends on and not counted off curve by curve.
        var owner = [0]
        for (index, curve) in curves.enumerated() {
            owner += [Int](repeating: index, count: curve.samples.count)
        }
        var sweeps = [Double](repeating: 0, count: curves.count)
        for (index, step) in steps.enumerated() {
            sweeps[owner[keptIndices[index + 1]]] += step
        }
        sweeps = sweeps.map { abs($0) }
        let largest = sweeps.max() ?? 0
        let smallest = sweeps.filter { $0 > 1e-12 }.min() ?? 0
        let closes = ArcRecovery.closed(
            first: kept[0], last: kept[kept.count - 1], sweep: total, tolerance)
        let arc = RecoveredArc(
            range: range, circle: test.circle,
            startAngle: atan2(
                kept[0].y - test.circle.centre.y, kept[0].x - test.circle.centre.x),
            sweep: total, isCircle: closes, maxResidual: test.maxResidual,
            rmsResidual: test.rmsResidual, curves: curves.count, lines: 0,
            stepRatio: smallest > 1e-12 ? largest / smallest : .infinity, points: points,
            chordMiddles: [], grid: grid)
        return CurveCircle(arc: arc, test: test)
    }

    /// The spline that is the curves in `range` of `elements` exactly, with each joint the grid's
    /// rounding left a little off made smooth, or `nil` for fewer than two curves.
    ///
    /// A point the subpath repeats between two of the curves is in `range` and is none of them:
    /// the two meet there as they would without it.
    static func spline(
        _ elements: [ArcElement], range: Range<Int>, sigma: Double, grid: Double,
        _ options: PDF.ArcFitting
    ) -> CurveSpline? {
        let curves = elements[range].filter { !$0.isPoint }
        guard curves.count >= 2 else { return nil }
        let healed = CurveJoints.healed(
            curves, grid: grid, limit: options.cornerDeg * .pi / 180)
        guard let spline = BezierChain.spline(healed.curves) else { return nil }
        let (points, positions) = samples(curves)
        let test = CircleTest.run(
            points: points, positions: positions, length: positions[positions.count - 1],
            sigma: sigma)
        return CurveSpline(
            spline: spline, curves: curves.count, adjustment: healed.moved, test: test)
    }

    /// The grids, in millimetres, on which chords are taken for a circle by the test.
    ///
    /// They are those of a writer that rounds to a coarse grid (the Acrobat PDFWriter's, 0.042 and
    /// 0.085 mm), where the rounding is most of what a chord run leaves over. On a finer grid (Distiller's 0.021 mm) the
    /// test took chord runs the reference draws as something else more often than not (22 per cent
    /// matched in the corpus), and it is not run there.
    static let chordGrids = 0.04...0.09

    /// Each run of the straight segments `range` of `elements` that the search for a circle
    /// finds where the tolerances of arc recovery found none, and the circle or arc it is if
    /// the test takes it for one.
    ///
    /// Only on a coarse grid (``chordGrids``), and only where the chords are at least one grid
    /// step long: shorter than that, what the rounding does to a vertex is as large as the chord
    /// and nothing in the run tells a circle from a polyline (8 per cent matched). The chords
    /// are counted as they were written, the points the subpath repeats between them with them,
    /// since two distinct vertices on a grid are never less than a step apart. The search is
    /// arc recovery's, from the left, for the longest run one circle fits, with its tolerance
    /// widened to 3.5 sigma and its limit on the unevenness of the chords taken off; each run it
    /// finds is then held to the test, which reads what the circle leaves over against the noise
    /// and does not mind the chords' unevenness. A run the test does not take comes back with
    /// no circle.
    ///
    /// With `refused`, one flag for each of `elements`, the search is only that for the runs
    /// of fewer chords than ``ArcRecovery/firstRun``, in the chords it does not mark
    /// (``ArcRecovery/shortRuns(_:_:taken:grid:count:)``): the caller has asked for the longer
    /// runs already, before any short run was taken, and marks those the test did not take.
    static func chordRuns(
        _ elements: [ArcElement], range: Range<Int>, sigma: Double, grid: Double,
        _ options: PDF.ArcFitting, shortBeside refused: [Bool]? = nil
    ) -> [(arc: RecoveredArc, circle: CurveCircle?)] {
        guard chordGrids.contains(grid) else { return [] }
        let wide = chordSearch(options, sigma: sigma)
        let base = range.lowerBound
        var found: [(arc: RecoveredArc, circle: CurveCircle?)] = []
        let chords = Array(elements[range])
        let arcs =
            if let refused {
                ArcRecovery.shortRuns(chords, wide, taken: Array(refused[range]))
            } else {
                ArcRecovery.recover(chords, wide, grid: 0)
            }
        for arc in arcs {
            var placed = arc
            placed.range = (arc.range.lowerBound + base)..<(arc.range.upperBound + base)
            placed.grid = grid
            // A run that bows too little is not put to the test, and counts as one it refused.
            let circle =
                ArcRecovery.isTooFlat(radius: arc.circle.radius, sweep: arc.sweep, options)
                ? nil : chordCircle(placed, elements, sigma: sigma, grid: grid)
            found.append((placed, circle))
        }
        return found
    }

    /// The spline a run of chords is smoothed to, if it may be.
    ///
    /// The run is smooth (the caller cut it at corners), has at least
    /// ``PDF/ArcFitting/minimumSmoothChords`` distinct vertices and turns by at least
    /// ``PDF/ArcFitting/minimumSmoothTurnDeg`` from its first eighth to its last. A cubic B-spline is
    /// fitted to the vertices and kept where it needs at most a third as many control points as
    /// there are vertices, stays within ``PDF/ArcFitting/smoothChordTolerance`` noises (1.5
    /// times the rounding, as the ellipse test reads chords) of every one of them, and nowhere
    /// between them stands further off a chord than that and the chord's sagitta
    /// (``ChordStandOff``).
    static func chordSpline(
        _ elements: [ArcElement], range: Range<Int>, sigma: Double, _ options: PDF.ArcFitting
    ) -> ChordSpline? {
        let chords = Array(elements[range])
        let points = DistinctPoints.of([chords[0].start] + chords.map(\.end)).points
        guard points.count >= options.minimumSmoothChords, points.count >= 8 else { return nil }
        guard endToEndTurn(points) >= options.minimumSmoothTurnDeg * .pi / 180 else { return nil }
        let tolerance = options.smoothChordTolerance * EllipseTest.chordNoiseFactor * sigma
        guard
            let fit = BSplineFit.fit(
                points, tolerance: tolerance, maximumControlPoints: points.count / 3),
            fit.maxError <= tolerance, fit.spline.control.count * 3 <= points.count
        else { return nil }
        // Within the tolerance at every vertex says nothing of what the spline does between two.
        func standOff(_ allowances: [Double]) -> Double {
            ChordStandOff.largest(
                of: fit.spline, over: fit.points, at: fit.parameters, allowing: allowances,
                resolution: max(tolerance / 10, 1e-4))
        }
        let sagittae = ChordStandOff.sagittae(
            of: fit.points, turnLimit: options.cornerDeg * .pi / 180)
        guard standOff(sagittae) <= tolerance else { return nil }
        let off = standOff([Double](repeating: 0, count: sagittae.count))
        // A vertex written twice is no chord.
        return ChordSpline(
            spline: fit.spline, chords: chords.count { !$0.isPoint },
            maxError: max(off, fit.maxError))
    }

    /// How far the heading of `points` turns from the start to the end, in radians from 0 to
    /// pi: the heading over the first eighth of the points against the heading over the last.
    static func endToEndTurn(_ points: [SIMD2<Double>]) -> Double {
        guard points.count >= 6 else { return 0 }
        let window = max(2, points.count / 8)
        func heading(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
            atan2(b.y - a.y, b.x - a.x)
        }
        var turn = abs(
            heading(points[points.count - 1 - window], points[points.count - 1])
                - heading(points[0], points[window]))
        if turn > .pi { turn = 2 * .pi - turn }
        return turn
    }
}
