// Page+CurvePlan.swift
// OCCTSwiftPDF
//
// What the page's curves are, beyond the circles and arcs the tolerances of arc recovery found,
// planned before anything is put in the drawing, as the arcs are. Chords and curves that run
// smoothly are tried as an ellipse; what is left is tried as a circle or arc (the calibrated test,
// which takes what the tolerances rounded away), and a chain of curves that is none of these is
// one spline. A corner ends a stretch.

import Foundation

extension PDF.Page {
    /// An ellipse or elliptical arc that replaces a stretch of segments.
    struct EllipsePlaced {
        /// The segments it takes, the points the subpath repeats among them.
        var range: Range<Int>
        /// The segments (lines or curves) it replaces: those that have length.
        var segments: Int
        var found: StretchEllipse
        var input: PDF.ArcFit.Input
        var source: PDF.Source
        var lineWidth: Double
    }

    /// One spline that replaces a stretch of segments.
    struct SplinePlaced {
        /// The segments of the subpath it replaces.
        var range: Range<Int>
        var spline: BSpline2D
        var report: PDF.CurveChain
    }

    /// What replaces a stretch of segments.
    enum CurveItem {
        case ellipse(EllipsePlaced)
        case spline(SplinePlaced)

        var range: Range<Int> {
            switch self {
            case .ellipse(let placed): placed.range
            case .spline(let placed): placed.range
            }
        }
    }

    /// The ellipses and splines that replace stretches of the page's segments.
    struct CurvePlan {
        /// For each path and subpath: what starts at each segment index.
        var items: [[[Int: CurveItem]]] = []
        /// For each path and subpath: the stretches of its segments that are a polygon's
        /// turn, whose chords stay as they are.
        ///
        /// A closed stroke of chords that is one is such a stretch whole
        /// (``ClosedChordTurn/polygon``). So is a run of the test's search that goes all the
        /// way round in a polygon's chords (``CurveClassifier/isLongTurn(_:grid:_:)``), and
        /// a whole circle the tolerances made of such chords on a coarse grid.
        var polygons: [[[Range<Int>]]] = []
    }

    /// The noise model of this page's coordinates: the caller's value, else the grid the
    /// subpaths lie on, else the producer's.
    func coordinateNoise(
        _ options: PDF.ArcFitting, grids: [[Double]], searched: [[Bool]]
    ) -> CoordinateNoise {
        var shown: [Double] = []
        for (pathIndex, row) in grids.enumerated() {
            for (subpathIndex, grid) in row.enumerated()
            where grid > 0 && searched[pathIndex][subpathIndex] {
                shown.append(grid)
            }
        }
        var model = CoordinateNoise(
            override: options.coordinateNoise, grids: shown, producer: producer)
        // What the writer left of a smooth joint says how it rounds, where nothing else does.
        if options.coordinateNoise == nil {
            var joined: [[ArcElement]] = []
            for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
                for (subpathIndex, subpath) in path.subpaths.enumerated()
                where searched[pathIndex][subpathIndex] && subpath.segments.count > 1 {
                    let hasCurves = subpath.segments.contains {
                        if case .curve = $0 { true } else { false }
                    }
                    if hasCurves { joined.append(elements(of: subpath)) }
                }
            }
            model.jointScatter = JointPrecision.scatter(
                of: joined, limit: options.cornerDeg * .pi / 180)
        }
        return model
    }

    /// One subpath being planned.
    struct SubpathWork {
        var path: PDF.Path
        var pathIndex: Int
        var subpathIndex: Int
        var elements: [ArcElement]
        var grid: Double
        var sigma: Double
        /// The step the joints of curves are rounded to.
        var jointGrid: Double
    }

    /// The ellipses, the circles and arcs (added to `arcs`) and the splines in the subpaths
    /// `arcs` left.
    ///
    /// The order is what keeps a longer arc from a run of few chords (issue 78). First, in
    /// every subpath, the ellipses and the circles and arcs the calibrated test takes, as if no
    /// arc of chords had fewer than ``ArcRecovery/firstRun`` (`arcs` is the plan of
    /// ``arcPlan(_:grids:searched:noise:ends:)``, which has none either). That is
    /// the whole read with that many as the least, as far as circles, arcs and ellipses go.
    /// A subpath of chords that closes on itself is asked whole before the test searches it
    /// (``CurveClassifier/closedChordCircle(_:sigma:grid:_:)``), which is part of that read,
    /// but for a stroke of seven chords that is a turn the driver cut: it has no run of eight
    /// to come first, and is asked here where the options allow seven.
    /// Only then, where the options allow fewer, the runs of fewer chords in what is left: by
    /// the tolerances, and then by the test, off the chords of a longer run it refused. The
    /// splines come last, in what all of these left.
    func curvePlan(
        _ options: PDF.ArcFitting, arcs: inout ArcPlan, grids: [[Double]], searched: [[Bool]],
        noise: CoordinateNoise, ends: SubpathEnds? = nil
    ) -> CurvePlan {
        var plan = CurvePlan()
        plan.items = paths.map { path in path.subpaths.map { _ in [:] } }
        plan.polygons = paths.map { path in path.subpaths.map { _ in [] } }
        let short = options.minimumLineSegments < ArcRecovery.firstRun
        guard
            options.splineChains || options.chainCircles || options.ellipses
                || options.smoothChords || short
        else { return plan }
        let long = options.longRunsOnly
        var works: [SubpathWork] = []
        // For each of `works`, the runs of chords one circle fits that the test did not take.
        var refused: [[Range<Int>]] = []
        for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
            for (subpathIndex, subpath) in path.subpaths.enumerated()
            where searched[pathIndex][subpathIndex] {
                let grid = grids[pathIndex][subpathIndex]
                let work = SubpathWork(
                    path: path, pathIndex: pathIndex, subpathIndex: subpathIndex,
                    elements: elements(of: subpath), grid: grid,
                    sigma: noise.sigma(grid: grid).value, jointGrid: noise.jointGrid(grid: grid))
                if options.ellipses { planEllipses(work, long, &arcs, &plan) }
                if options.chainCircles {
                    planToleranceTurns(work, options, &arcs, &plan)
                    planClosedChordCircle(work, options, &arcs, &plan)
                }
                if options.chainCircles && options.closedCurveCircles {
                    planClosedCurveCircle(work, long, &arcs, plan)
                }
                refused.append(
                    options.chainCircles ? planChordCircles(work, long, &arcs, &plan) : [])
                works.append(work)
            }
        }
        if short {
            var taken = arcs.owner.map { subpaths in subpaths.map { $0.map { $0 >= 0 } } }
            for (pathIndex, subpaths) in plan.items.enumerated() {
                for (subpathIndex, items) in subpaths.enumerated() {
                    for item in items.values {
                        for index in item.range { taken[pathIndex][subpathIndex][index] = true }
                    }
                    for range in plan.polygons[pathIndex][subpathIndex] {
                        for index in range { taken[pathIndex][subpathIndex][index] = true }
                    }
                }
            }
            planShortRuns(
                options, arcs: &arcs, taken: taken, grids: grids, searched: searched, noise: noise)
            if options.chainCircles {
                for (work, declined) in zip(works, refused) {
                    planShortChordCircles(work, options, &arcs, plan, refused: declined)
                }
            }
        }
        for work in works {
            if options.smoothChords { planChordSplines(work, options, arcs, &plan) }
            planCurves(work, options, &arcs, &plan, ends: ends)
        }
        return plan
    }

    /// What is still unclaimed in a subpath: an arc's id or the largest number for what an
    /// ellipse took, and for every chord of a polygon's turn that no arc has.
    private func owners(_ work: SubpathWork, _ arcs: ArcPlan, _ plan: CurvePlan) -> [Int32] {
        var owners = arcs.owner[work.pathIndex][work.subpathIndex]
        for item in plan.items[work.pathIndex][work.subpathIndex].values {
            for index in item.range { owners[index] = .max }
        }
        for range in plan.polygons[work.pathIndex][work.subpathIndex] {
            for index in range where owners[index] < 0 { owners[index] = .max }
        }
        return owners
    }

    private func planEllipses(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan,
        _ plan: inout CurvePlan
    ) {
        // The arcs the tolerances took out of an ellipse do not end it: the stretch is read whole,
        // and an ellipse that is found takes the arcs inside it, provided each lies wholly in it.
        let none = [Int32](repeating: -1, count: work.elements.count)
        for run in CurveRuns.smooth(
            work.elements, owners: none, grid: work.grid, jointGrid: work.jointGrid,
            chordStepDeg: options.maximumLineStepDeg, options)
        {
            // The points the subpath repeats between the stretch's elements are none of them.
            let stretch = work.elements[run.range].filter { !$0.isPoint }
            let points: [SIMD2<Double>]
            if run.kind == .curves {
                points = CurveClassifier.samples(stretch).points
            } else {
                points = [stretch[0].start] + stretch.map(\.end)
            }
            guard
                let found = EllipseTest.run(
                    points: points, curves: run.kind == .curves, sigma: work.sigma, options),
                !ArcRecovery.isTooFlat(bow: found.sagitta, options)
            else { continue }
            // An arc lies wholly in the stretch when it owns as many of its segments as it has:
            // the segments that have length, which are what an arc counts.
            var inside: [Int32: Int] = [:]
            let owner = arcs.owner[work.pathIndex][work.subpathIndex]
            for index in run.range where owner[index] >= 0 && !work.elements[index].isPoint {
                inside[owner[index], default: 0] += 1
            }
            guard inside.allSatisfy({ arcs.arcs[Int($0.key)].segments == $0.value }) else {
                continue
            }
            arcs.release(
                arcs: Set(inside.keys), path: work.pathIndex, subpath: work.subpathIndex)
            plan.items[work.pathIndex][work.subpathIndex][run.range.lowerBound] = .ellipse(
                EllipsePlaced(
                    range: run.range, segments: stretch.count, found: found,
                    input: run.kind == .curves ? .curves : .lines, source: work.path.source,
                    lineWidth: work.path.lineWidth * 25.4 / 72))
        }
    }

    /// Gives up a whole circle that the tolerances made of chords longer than a driver cuts,
    /// on a coarse grid, and marks its stretch as a polygon's turn (issue 108).
    ///
    /// Rounding to such a grid moves a vertex by up to half a step, so the corners of a
    /// polygon are within the tolerance of chords of one circle only where the grid happens
    /// to hold them, a polygon centred on a point of it for one: twenty sides of 20 steps
    /// at 2 placements of 40. It is the polygon the closed-stroke rule refuses at the
    /// other 38. A circle that is also drawn in another subpath is left as it was read.
    private func planToleranceTurns(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan,
        _ plan: inout CurvePlan
    ) {
        guard CurveClassifier.chordGrids.contains(work.grid) else { return }
        let owner = arcs.owner[work.pathIndex][work.subpathIndex]
        var inside: [Int32: (count: Int, range: Range<Int>)] = [:]
        for index in owner.indices where owner[index] >= 0 {
            let old = inside[owner[index]] ?? (0, index..<index)
            inside[owner[index]] = (
                old.count + (work.elements[index].isPoint ? 0 : 1),
                old.range.lowerBound..<(index + 1)
            )
        }
        for (id, held) in inside.sorted(by: { $0.key < $1.key }) {
            let placed = arcs.arcs[Int(id)]
            guard placed.arc.isCircle, !placed.byTest, placed.arc.curves == 0,
                placed.segments == held.count,
                CurveClassifier.isLongChord(
                    placed.segments, on: placed.arc.circle, grid: work.grid, options)
            else { continue }
            arcs.release(arcs: [id], path: work.pathIndex, subpath: work.subpathIndex)
            plan.polygons[work.pathIndex][work.subpathIndex].append(held.range)
        }
    }

    /// Takes a subpath of chords that closes on itself as one circle, where the test takes the
    /// whole of it for one (``CurveClassifier/closedChordCircle(_:sigma:grid:_:)``).
    ///
    /// The arcs the tolerances took of its chords are released, as an ellipse releases those
    /// in its stretch: they are pieces of the circle, each fitted to a few of its chords. It is
    /// left as it was read where an arc of it is also drawn in another subpath (the arc was
    /// joined across strokes), where an ellipse took chords of it, and where it is a circle
    /// already.
    ///
    /// Where the whole is a polygon (``ClosedChordTurn/polygon``, issue 108) the subpath is
    /// marked in `plan`, and what comes after leaves its chords as they are: the test's
    /// search, which would read a run of its sides as an arc where the rounding breaks the
    /// turn, the short runs, and the splines of chords. The arcs the tolerances took of its
    /// sides are released too.
    private func planClosedChordCircle(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan,
        _ plan: inout CurvePlan
    ) {
        guard CurveClassifier.chordGrids.contains(work.grid),
            plan.items[work.pathIndex][work.subpathIndex].isEmpty
        else { return }
        var inside: [Int32: Int] = [:]
        let owner = arcs.owner[work.pathIndex][work.subpathIndex]
        for index in owner.indices where owner[index] >= 0 && !work.elements[index].isPoint {
            inside[owner[index], default: 0] += 1
        }
        guard
            inside.allSatisfy({
                let placed = arcs.arcs[Int($0.key)]
                return placed.segments == $0.value && !placed.arc.isCircle
            }),
            let turn = CurveClassifier.closedChordTurn(
                work.elements, sigma: work.sigma, grid: work.grid, options)
        else { return }
        // Circle or polygon, the arcs are pieces of the whole and none of them stands.
        arcs.release(arcs: Set(inside.keys), path: work.pathIndex, subpath: work.subpathIndex)
        guard let circle = turn.circle else {
            plan.polygons[work.pathIndex][work.subpathIndex].append(work.elements.indices)
            return
        }
        place(circle, work, &arcs, closed: true)
    }

    /// Takes the circles and arcs the test finds in the chords still unclaimed, and gives the
    /// runs one circle fits that it did not take.
    ///
    /// A run that goes all the way round in a polygon's chords is refused and its stretch
    /// marked in `plan`, as a closed stroke that is a polygon is: the chords of the turn
    /// stay as they are, and no short run or spline is made of them. The rest of the
    /// subpath, a line that leads to the turn for one, is read as before.
    private func planChordCircles(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan,
        _ plan: inout CurvePlan
    ) -> [Range<Int>] {
        guard CurveClassifier.chordGrids.contains(work.grid) else { return [] }
        var refused: [Range<Int>] = []
        for run in CurveRuns.chords(
            work.elements, owners: owners(work, arcs, plan), minimum: options.minimumLineSegments)
        {
            for found in CurveClassifier.chordRuns(
                work.elements, range: run.range, sigma: work.sigma, grid: work.grid, options)
            {
                // A whole turn in a polygon's chords is no circle (issue 108).
                if CurveClassifier.isLongTurn(found.arc, grid: work.grid, options) {
                    plan.polygons[work.pathIndex][work.subpathIndex].append(found.arc.range)
                    refused.append(found.arc.range)
                } else if let circle = found.circle {
                    place(circle, work, &arcs)
                } else {
                    refused.append(found.arc.range)
                }
            }
        }
        return refused
    }

    /// Takes the circles and arcs of fewer chords than ``ArcRecovery/firstRun`` that the test
    /// finds in the chords still unclaimed, off those of the longer runs it `refused`: a piece
    /// of a run it did not take is not put to it again.
    private func planShortChordCircles(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan, _ plan: CurvePlan,
        refused: [Range<Int>]
    ) {
        guard CurveClassifier.chordGrids.contains(work.grid) else { return }
        var marks = [Bool](repeating: false, count: work.elements.count)
        for range in refused {
            for index in range { marks[index] = true }
        }
        for run in CurveRuns.chords(
            work.elements, owners: owners(work, arcs, plan), minimum: options.minimumLineSegments)
        {
            for found in CurveClassifier.chordRuns(
                work.elements, range: run.range, sigma: work.sigma, grid: work.grid, options,
                shortBeside: marks)
            {
                guard let circle = found.circle,
                    !CurveClassifier.isLongTurn(found.arc, grid: work.grid, options)
                else { continue }
                place(circle, work, &arcs)
            }
        }
    }

    private func planChordSplines(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: ArcPlan, _ plan: inout CurvePlan
    ) {
        let taken = owners(work, arcs, plan)
        for run in CurveRuns.smooth(
            work.elements, owners: taken, grid: work.grid, jointGrid: work.jointGrid,
            chordStepDeg: options.cornerDeg,
            windowSigma: work.sigma * EllipseTest.chordNoiseFactor, options)
        where run.kind == .chords {
            guard
                let found = CurveClassifier.chordSpline(
                    work.elements, range: run.range, sigma: work.sigma, options)
            else { continue }
            var report = PDF.CurveChain(
                entityIndex: 0, curves: found.chords, controlPoints: found.spline.control.count,
                sources: [work.path.source])
            report.input = .lines
            report.maxError = found.maxError
            plan.items[work.pathIndex][work.subpathIndex][run.range.lowerBound] = .spline(
                SplinePlaced(range: run.range, spline: found.spline, report: report))
        }
    }

    /// Takes a circle or arc the test found.
    ///
    /// With `closed` it is a whole subpath that ends where it starts, and that vertex is one
    /// measurement of the radius, not two.
    func place(
        _ found: CurveCircle, _ work: SubpathWork, _ arcs: inout ArcPlan, closed: Bool = false
    ) {
        let range = found.arc.range
        var vertices = DistinctPoints.of(
            [work.elements[range.lowerBound].start] + range.map { work.elements[$0].end }
        ).points
        if closed, vertices.count > 1 { vertices.removeLast() }
        let radiusSigma = RadiusUncertainty.of(
            found.arc.circle, points: vertices, sigma: work.sigma)?.radius
        arcs.add(
            ArcPlan.Placed(
                arc: found.arc, sources: [work.path.source],
                lineWidth: work.path.lineWidth * 25.4 / 72,
                segments: found.arc.curves + found.arc.lines,
                radiusSigma: radiusSigma, byTest: true),
            path: work.pathIndex, subpath: work.subpathIndex, range: range)
    }

    /// Whether a circle the test found in a stretch of curves is only a piece of a longer curve
    /// that another subpath carries on (within its own subpath a stretch ends at a corner, a
    /// line or an arc).
    private func isPiece(
        _ found: CurveCircle, _ work: SubpathWork, _ options: PDF.ArcFitting, ends: SubpathEnds?
    ) -> Bool {
        guard let ends, !found.arc.isCircle else { return false }
        return CurveContinuation.isPiece(
            work.elements, range: found.arc.range, circle: found.arc.circle,
            path: work.pathIndex, subpath: work.subpathIndex, ends: ends, grid: work.jointGrid,
            options)
    }

    private func planCurves(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan,
        _ plan: inout CurvePlan, ends: SubpathEnds?
    ) {
        guard work.elements.contains(where: \.isCurve) else { return }
        let runs = CurveRuns.curves(
            work.elements, owners: owners(work, arcs, plan), grid: work.jointGrid, options)
        for run in runs {
            if options.chainCircles,
                let found = CurveClassifier.circle(
                    work.elements, range: run.range, sigma: work.sigma, grid: work.grid, options),
                !isPiece(found, work, options, ends: ends)
            {
                place(found, work, &arcs)
                continue
            }
            guard options.splineChains,
                let found = CurveClassifier.spline(
                    work.elements, range: run.range, sigma: work.sigma, grid: work.jointGrid,
                    options)
            else { continue }
            var report = PDF.CurveChain(
                entityIndex: 0, curves: found.curves,
                controlPoints: found.spline.control.count, sources: [work.path.source],
                adjustment: found.adjustment)
            if let test = found.test {
                report.isCircular = test.isCircular
                report.radius = test.circle.radius
                report.radiusSigma = test.radiusSigma
                report.curvatureVariation = test.curvatureVariation
                report.chiSquare = test.chiSquare
            }
            plan.items[work.pathIndex][work.subpathIndex][run.range.lowerBound] = .spline(
                SplinePlaced(range: run.range, spline: found.spline, report: report))
        }
    }
}
