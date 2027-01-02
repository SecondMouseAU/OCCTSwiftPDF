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
    /// Such a run in chords of more than ``PDF/ArcFitting/gridMaximumChord`` grid steps
    /// passes that as a regular polygon does, and the plan gives it up
    /// (``isLongTurn(_:grid:_:)``, issue 108).
    ///
    /// A finer cut is not asked, and is read by the test as before. Two places of a cut less
    /// than the diagonal of a grid square apart can round to one vertex, and a driver that
    /// writes it once leaves a run that is no longer the places of the cut in turn. A circle
    /// so thinned measured 0.78 to 1.35 steps of its circumference to a chord.
    ///
    /// With `closed` the caller has asked that already, of a subpath whose last point is its
    /// first again: the test is given that vertex once, since it is one measurement, and
    /// reports on as few vertices as such a stroke may have (``fewestCoarseChords``), its chi
    /// square not being asked.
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
                length: length, sigma: sigma,
                fewest: closed ? fewestCoarseChords : CircleTest.fewestPoints),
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

    /// The fewest chords of a closed stroke that is asked whole where its mean step is over
    /// ``PDF/ArcFitting/maximumLineStepDeg``: with fewer, the question of the cut
    /// (``CircleTest/SteppedCut``) has too few vertices against its five unknowns to say
    /// much.
    static let fewestCoarseChords = 7

    /// Whether a closed stroke of `chords` chords, in steps of more than
    /// ``PDF/ArcFitting/maximumLineStepDeg`` on average, carries the two marks of a turn the
    /// driver cut (issue 90).
    ///
    /// A regular polygon is a circle stepped round by one angle, so the vertices of a whole
    /// turn do not tell a small circle from a polygon someone drew, and the fewer the chords
    /// the less the question of the cut has to go on. Two things that are not its vertices'
    /// places are asked first.
    ///
    /// The chords are those a driver at device resolution cuts: the chord of the turn over
    /// their number, on `circle`, is ``PDF/ArcFitting/gridMinimumChord`` to
    /// ``PDF/ArcFitting/gridMaximumChord`` steps of the grid, which is what the tolerances
    /// ask of a run the grid's tolerance lets through. A driver cuts to the device and not
    /// to an angle, so its small circles have few chords and its chords are no longer for
    /// that; a polygon of the size of a symbol has sides of many steps.
    ///
    /// The stroke starts with its first vertex written twice. On the paired sheets, which
    /// are of one application through one driver, every closed stroke of chords on a coarse
    /// grid that the reference has as a `CIRCLE` begins so (608, of 3 to 148 chords), as do
    /// the 6 it has as an ellipse and 19 where it has nothing, and none of the 29 it has as
    /// lines or as arcs. The reading of that is inferred from the output and nothing else: a
    /// routine that steps round a turn and draws to the place of each step from the place
    /// it moved to, the step of no angle included, begins with a segment of no length, and a
    /// stroke that only ends where it started does not. The mark was found by looking for
    /// what set 360 of those circles apart from 15 strokes of one symbol, so those sheets do
    /// not test it, and it is the mark of a turn, an ellipse's as much as a circle's.
    static func isDriverTurn(
        _ elements: [ArcElement], chords: Int, _ circle: Circle, grid: Double,
        _ options: PDF.ArcFitting
    ) -> Bool {
        guard elements.first?.isPoint == true else { return false }
        let chord = turnChord(chords, on: circle)
        return chord >= options.gridMinimumChord * grid
            && !isLongChord(chords, on: circle, grid: grid, options)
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
    /// ``ArcRecovery/firstRun`` (``fewestCoarseChords`` where it is a turn the driver cut,
    /// below, whatever the largest step is set to); at the default largest step it is the
    /// mean step that binds, at fifteen chords. Only on the grids of ``chordGrids``.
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
    /// A stroke whose mean step is over that (fewer than fifteen chords at the default) is
    /// asked too, where it has ``fewestCoarseChords`` chords or more and the fewest an arc may
    /// have, and carries the two marks of a turn the driver cut
    /// (``isDriverTurn(_:chords:_:grid:_:)``, issue 90): chords of the length a driver cuts,
    /// and a first vertex written twice. Each of its chords is then held to its own mean step
    /// and the same allowance. A driver cuts a circle of 2.1 to 4.6 grid steps in radius
    /// into 7 to 14 chords of two steps, so these are the circles of a quarter of a
    /// millimetre.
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
    ///
    /// A stroke that passes all of this in chords longer than a driver cuts is a polygon
    /// and no circle (``closedChordTurn(_:sigma:grid:_:)``).
    static func closedChordCircle(
        _ elements: [ArcElement], sigma: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> CurveCircle? {
        closedChordTurn(elements, sigma: sigma, grid: grid, options)?.circle
    }

    /// What the subpath `elements` is, where it is chords only, ends where it starts, and
    /// passes all that ``closedChordCircle(_:sigma:grid:_:)`` asks of the whole of it: the
    /// circle, or a polygon where its chords are longer than a driver cuts.
    ///
    /// The vertices of a regular polygon are exactly those of a circle cut in equal steps,
    /// so nothing asked of the vertices tells the two. A stroke with the marks of a turn the
    /// driver cut is in a driver's chords already; any other, of fifteen chords or more at
    /// the default, is asked the length of its chords here (``isLongChord(_:on:grid:_:)``,
    /// issue 108), last, so that only a stroke that would have been a circle is a polygon.
    ///
    /// `nil` where it is neither, and it is then read as any other subpath.
    static func closedChordTurn(
        _ elements: [ArcElement], sigma: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> ClosedChordTurn? {
        guard chordGrids.contains(grid), !elements.contains(where: \.isCurve) else { return nil }
        let chords = elements.filter { !$0.isPoint }
        guard let first = chords.first, let last = chords.last, first.start == last.end else {
            return nil
        }
        let mean = 360 / Double(chords.count)
        // The vertices once each: the last is the first again.
        let vertices = chords.map(\.start)
        guard chords.count >= max(fewestCoarseChords, options.minimumLineSegments),
            let circle = Circle.fitting(vertices), circle.radius > 0
        else { return nil }
        // A turn the driver cut is asked from seven chords whatever the largest step is, so
        // that a larger step never reads less; any other stroke from eight, and only where
        // its mean step is within the largest.
        let turn = isDriverTurn(elements, chords: chords.count, circle, grid: grid, options)
        guard turn || (chords.count >= ArcRecovery.firstRun && mean <= options.maximumLineStepDeg)
        else { return nil }
        var wide = chordSearch(options, sigma: sigma)
        wide.maximumLineStepDeg =
            max(wide.maximumLineStepDeg, mean) + 2 * wide.lineTolerance / circle.radius * 180 / .pi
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
        // The vertices of a regular polygon are those of a circle so cut. A turn the driver
        // cut is in its chords already.
        if !turn, isLongChord(chords.count, on: circle, grid: grid, options) { return .polygon }
        // A whole circle bows by its radius. Under the floor the stroke is read as any other.
        guard !ArcRecovery.isTooFlat(radius: circle.radius, sweep: 2 * .pi, options) else {
            return nil
        }
        arc.circle = circle
        arc.startAngle = atan2(vertices[0].y - circle.centre.y, vertices[0].x - circle.centre.x)
        arc.maxResidual = worst
        arc.rmsResidual = (squares / Double(vertices.count)).squareRoot()
        arc.range = 0..<elements.count
        arc.grid = grid
        return chordCircle(arc, elements, sigma: sigma, grid: grid, closed: true)
            .map { .circle($0) }
    }
}
