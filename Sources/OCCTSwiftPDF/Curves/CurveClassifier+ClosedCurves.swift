// CurveClassifier+ClosedCurves.swift
// OCCTSwiftPDF
//
// The one stroke of curves that is asked whole whether it is a circle: a subpath of curves that
// closes on itself, which the tolerances of arc recovery cut into arcs.

import Foundation

extension CurveClassifier {
    /// The circle that the subpath `elements` is, where it is curves only, ends where it
    /// starts, and the whole of it is one circle.
    ///
    /// This is asked of a stroke the tolerances cut into arcs (issue 98). A writer that rounds
    /// to a grid leaves a circle of a few steps in radius further from any circle than the
    /// tolerance: on `es06.pdf` a circle of 4 steps of 0.021 mm, in six curves, is 0.0135 mm
    /// from its best circle, where 0.01 is allowed. The search from the left then takes the
    /// longest run that does fit, and what is left is an arc of another circle: four curves
    /// over 270 degrees at 0.086 mm and one over 106 at 0.056, or two over 165 and three over
    /// 195 where the same stroke starts at its other joint. And a stroke that starts on a
    /// curve too small to be an arc (a step or two between a driver's two halves) is an arc
    /// of all its curves but that one, a degree or two short of the turn. A subpath that
    /// closes needs no search, since the run it would be is known: all of it.
    ///
    /// The whole is held to what a chain of curves is held to
    /// (``built(_:points:curves:range:sigma:grid:_:)``): within the tolerance, or 3.5 `sigma`
    /// where that is more, of every vertex and of the points sampled along every curve, going
    /// one way and once round, with no part of the circle drawn twice. The points are given
    /// once each, the last being the first again.
    ///
    /// Where 3.5 `sigma` are at least the tolerance in force (the larger of the tolerance and
    /// the relative tolerance times the radius), the stroke must also leave nothing a circle
    /// does not: the second to the sixth harmonic of its distance from the circle are
    /// together under a limit at that noise (``TurnHarmonics``). That is what
    /// tells the circle from a square or a hexagon with rounded corners a few steps across,
    /// which is as near its circle as the rounding puts a circle's own points, and the
    /// answer is the same wherever the stroke starts. Where the tolerance is the wider (a
    /// file whose numbers are finer than it, a circle large enough for the relative
    /// tolerance, or a wide tolerance of the caller's), nothing more is asked, as arc
    /// recovery asks nothing more of a run: the harmonics of points that are known that well
    /// are all significant, and the tolerance is what says how far from a circle a circle
    /// may be.
    ///
    /// With ``PDF/ArcFitting/closedCurvePieces`` the stroke must also be cut as a circle is
    /// cut (``ClosedCurvePieces``, issue 125): no more than two hooks, and its other curves
    /// of one sweep. That is asked whatever the noise, since it is of how the writer cut the
    /// stroke and not of how far its points are from a circle: a polygon with rounded corners
    /// has a side between every two corners, and a side is a hook where the rounding left it
    /// a step, or nothing of it but a repeated point (issue 160), and a curve of another
    /// sweep where it is longer. And where the tolerance is the
    /// wider, the stroke is within a fifth of a per cent of the radius of its circle, with
    /// 3.5 `sigma` and half its longest hook more: in a file of numbers finer than the
    /// tolerance, nothing else moves a point of a circle that far.
    static func closedCurveCircle(
        _ elements: [ArcElement], sigma: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> CurveCircle? {
        let curves = elements.filter { !$0.isPoint }
        guard let first = curves.first, let last = curves.last, curves.allSatisfy(\.isCurve),
            first.start == last.end
        else { return nil }
        let (points, positions) = samples(curves)
        // Once round: the points that close the stroke are its first again. A curve of no
        // length at the end leaves more than one of them.
        var once = points.count
        while once > 1,
            ArcRecovery.distance(points[once - 1], points[0]) <= DistinctPoints.coincidence
        {
            once -= 1
        }
        guard
            let test = CircleTest.run(
                points: Array(points[..<once]), positions: Array(positions[..<once]),
                length: positions[positions.count - 1], sigma: sigma)
        else { return nil }
        let allowed = max(options.tolerance, options.relativeTolerance * test.circle.radius)
        // How the stroke is cut, and how round it is where the tolerance is the wider.
        if options.closedCurvePieces {
            let pieces = ClosedCurvePieces(
                elements, about: test.circle, step: sigma * 12.0.squareRoot(),
                tolerance: options.tolerance)
            guard pieces.isCut(bound: max(allowed, 3.5 * sigma), radius: test.circle.radius)
            else { return nil }
            let round =
                ClosedCurvePieces.roundness * test.circle.radius + 3.5 * sigma
                + pieces.longestHook / 2
            guard 3.5 * sigma >= allowed || test.maxResidual <= round else { return nil }
        }
        if 3.5 * sigma >= allowed {
            let distinct = DistinctPoints.indices(Array(points[..<once])).map { points[$0] }
            guard
                let chiSquare = TurnHarmonics.chiSquare(
                    of: distinct, about: test.circle, sigma: sigma),
                chiSquare < TurnHarmonics.chiSquareLimit
            else { return nil }
        }
        // Once round is once over every part of the circle. The walk of a chain asks that no
        // point falls behind the one before it by more than the noise of two points; a stroke
        // a few steps across that backs up and draws a part again does that in steps each
        // smaller than the noise, so here no point may fall that far behind the furthest
        // point reached.
        let (turn, steps) = ArcRecovery.walk(
            DistinctPoints.indices(points).map { points[$0] }, about: test.circle)
        let backwards = ArcRecovery.backwardsBound(
            tolerance: max(allowed, 3.5 * sigma), radius: test.circle.radius)
        var place = 0.0
        var furthest = 0.0
        for step in steps {
            place += turn >= 0 ? step : -step
            furthest = max(furthest, place)
            guard furthest - place <= backwards else { return nil }
        }
        return built(
            test, points: points, curves: curves, range: 0..<elements.count, sigma: sigma,
            grid: grid, options)
    }
}
