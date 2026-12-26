// CurveClassifier+ClosedRun.swift
// OCCTSwiftPDF
//
// How a run of chords is put to the calibrated test, and the one run that is put to it whole
// before any search: a subpath of chords that closes on itself.

import Foundation

extension CurveClassifier {
    /// The options the search for a circle among chords is made with: arc recovery's, with the
    /// tolerance widened to 3.5 `sigma`, the limit on the unevenness of the chords taken off,
    /// and no tolerance of its own for the grid.
    static func chordSearch(_ options: PDF.ArcFitting, sigma: Double) -> PDF.ArcFitting {
        var wide = options
        wide.lineTolerance = max(options.lineTolerance, 3.5 * sigma)
        wide.maximumStepRatio = .infinity
        wide.gridLineTolerance = 0
        wide.gridAbsorbEndChords = false
        return wide
    }

    /// The circle or arc that `arc`, a run of chords of `elements` that the search found, is if
    /// the test takes it for one at noise `sigma`, where its chords average a step of `grid` or
    /// more.
    ///
    /// The chords are counted as the driver cut them: a vertex written twice between two of
    /// them is a chord the rounding left no length, and it counts here, where the question is
    /// how long the chords were before they were rounded.
    ///
    /// A run that goes all the way round, whose circle is `2.squareRoot()` grid steps or more
    /// of its circumference to a chord, is asked what a closed stroke is asked, whether its
    /// vertices are those of a circle a driver cut (``isCut(_:grid:)``, issue 89), and is no
    /// circle otherwise: the test sees little of an oval or of a square with rounded corners
    /// over a whole turn. Of a run that is one the test's chi square is not asked. It takes
    /// the errors of rounding as independent, and round a circle centred on a point of the
    /// grid, or half a step from one, they repeat with the grid's symmetry: it refused up to
    /// 17 in 100 of such circles.
    ///
    /// A finer cut is not asked, and is read by the test as before. Two places of a cut less
    /// than the diagonal of a grid square apart can round to one vertex, and a driver that
    /// writes it once leaves a run that is no longer the places of the cut in turn. A circle
    /// so thinned measured 0.78 to 1.35 steps of its circumference to a chord.
    ///
    /// With `closed` the caller has asked that already, of a subpath whose last point is its
    /// first again: the test is given that vertex once, since it is one measurement.
    static func chordCircle(
        _ arc: RecoveredArc, _ elements: [ArcElement], sigma: Double, grid: Double,
        closed: Bool = false
    ) -> CurveCircle? {
        var positions = [0.0]
        for (a, b) in zip(arc.points, arc.points.dropFirst()) {
            let d = b - a
            positions.append(
                positions[positions.count - 1] + (d.x * d.x + d.y * d.y).squareRoot())
        }
        let length = positions[positions.count - 1]
        let written = elements[arc.range].drop(while: \.isPoint).reversed()
            .drop(while: \.isPoint).count
        let once = closed ? arc.points.count - 1 : arc.points.count
        guard written > 0, length / Double(written) >= grid else { return nil }
        // Each vertex once: one a writer repeats is no place of a finer cut.
        let chords = max(1, DistinctPoints.of(arc.points).points.count - 1)
        let step = 2 * .pi * arc.circle.radius / Double(chords)
        let asked = !closed && arc.isCircle && step >= grid * 2.squareRoot()
        let cut = closed || (asked && isCut(arc, grid: grid))
        guard cut || !asked,
            let test = CircleTest.run(
                points: Array(arc.points.prefix(once)), positions: Array(positions.prefix(once)),
                length: length, sigma: sigma),
            cut || test.isCircular
        else { return nil }
        return CurveCircle(arc: arc, test: test)
    }

    /// Whether `arc`, a run of chords that goes all the way round, is a circle a driver cut
    /// in steps of one angle and rounded to the grid (``CircleTest/SteppedCut``).
    ///
    /// Where its last point is its first again that vertex is read once and the chord that
    /// closes it is what the steps leave. Otherwise the run stops within a step short of its
    /// start, or just past it.
    static func isCut(_ arc: RecoveredArc, grid: Double) -> Bool {
        var vertices = DistinctPoints.of(arc.points).points
        guard let first = vertices.first, let last = vertices.last else { return false }
        let closes = ArcRecovery.distance(first, last) <= DistinctPoints.coincidence
        if closes { vertices.removeLast() }
        return CircleTest.SteppedCut.of(vertices, closed: closes, grid: grid)?.isRounding == true
    }

    /// The circle that the subpath `elements` is, where it is chords only, ends where it
    /// starts, and the test takes the whole of it for one circle.
    ///
    /// This is asked before the runs of ``chordRuns(_:range:sigma:grid:_:shortBeside:)`` and
    /// without a search (issues 80 and 74). The search grows a run from its first chords, and
    /// the tolerances that come before the test take a few chords of a circle under ten grid
    /// steps in radius as an arc of a larger one, which cuts the stretch the test is given:
    /// thirty chords were read as arcs of 153, 91 and 109 degrees. Where the first eight
    /// chords of a larger circle fit one of under ten steps, the tolerances give that start
    /// up and take the rest as an arc of some 340 degrees. A subpath that closes needs no
    /// search, since the run it would be is known: all of it.
    ///
    /// The whole is held to what a run of the search is held to: one circle within 3.5 `sigma`
    /// of every vertex, going one way and once round, and chords that average a grid step or
    /// more. It has at least the fewest chords an arc may have and no fewer than
    /// ``ArcRecovery/firstRun``; at the default largest step it is the mean step that binds,
    /// at fifteen chords. Only on the grids of ``chordGrids``.
    ///
    /// The largest step is read as the tolerances read it under the grid's tolerance, and not
    /// as the search does: a whole turn says how the driver cut it, since the mean step is the
    /// turn over the number of chords whatever the rounding did to each, so the mean is held
    /// to ``PDF/ArcFitting/maximumLineStepDeg`` and each chord to that and what two ends moved
    /// by the tolerance add to its angle. That allowance is every chord's, and grows as the
    /// circle shrinks: 22 degrees more at 5.3 steps in radius and 29 more at 4. A circle of
    /// 5.7 steps in radius cut into eighteen chords of 20 degrees has chords of up to 28.6
    /// once they are rounded, and the search, which holds each chord to 24, reads it as one
    /// or two arcs or as none.
    ///
    /// So wide a step lets in strokes that are no circle, and a whole turn shows what a piece
    /// does not: the vertices must be those of a circle cut in steps of one angle, each
    /// rounded to the grid (``CircleTest/SteppedCut``). A closed oval of six grid steps by
    /// five, a square of three steps a side cut into sixteen chords and a square with rounded
    /// corners are each within the tolerance of a circle, and none is a circle so cut. It
    /// costs the circles a driver did not cut in equal steps. The search asks the same of a
    /// whole turn in chords of `2.squareRoot()` grid steps of the circle or more, so such a
    /// circle in those chords stays the arcs of its pieces or its chords; in finer chords the
    /// search does not ask, and it can still be a circle by the test.
    ///
    /// The circle is fitted to the vertices once each, the last being the first again, and
    /// the test is given the same. The points the subpath repeats are in the circle's range
    /// and are none of its chords.
    static func closedChordCircle(
        _ elements: [ArcElement], sigma: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> CurveCircle? {
        guard chordGrids.contains(grid), !elements.contains(where: \.isCurve) else { return nil }
        let chords = elements.filter { !$0.isPoint }
        let least = max(ArcRecovery.firstRun, options.minimumLineSegments)
        guard chords.count >= least, let first = chords.first, let last = chords.last,
            first.start == last.end, 360 / Double(chords.count) <= options.maximumLineStepDeg
        else { return nil }
        // The vertices once each: the last is the first again.
        let vertices = chords.map(\.start)
        guard let circle = Circle.fitting(vertices), circle.radius > 0 else { return nil }
        var wide = chordSearch(options, sigma: sigma)
        wide.maximumLineStepDeg += 2 * wide.lineTolerance / circle.radius * 180 / .pi
        guard
            case .feasible(var arc) = ArcRecovery.evaluate(
                chords, chords.map(\.samples), 0..<chords.count, 0, wide),
            arc.isCircle,
            ArcRecovery.verdict(
                arc, wide, curveSweepDeg: nil, sigma: sigma, repeats: elements.count - chords.count)
                == .taken
        else { return nil }
        // The search counted the closing vertex twice: the circle is that of the vertices.
        let (worst, squares) = ArcRecovery.residuals(of: vertices, and: [], about: circle)
        guard worst <= wide.lineTolerance,
            CircleTest.SteppedCut.of(vertices, closed: true, grid: grid)?.isRounding == true
        else { return nil }
        arc.circle = circle
        arc.startAngle = atan2(vertices[0].y - circle.centre.y, vertices[0].x - circle.centre.x)
        arc.maxResidual = worst
        arc.rmsResidual = (squares / Double(vertices.count)).squareRoot()
        arc.range = 0..<elements.count
        arc.grid = grid
        return chordCircle(arc, elements, sigma: sigma, grid: grid, closed: true)
    }
}
