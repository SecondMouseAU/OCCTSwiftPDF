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
    private struct SubpathWork {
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
    func curvePlan(
        _ options: PDF.ArcFitting, arcs: inout ArcPlan, grids: [[Double]], searched: [[Bool]],
        noise: CoordinateNoise, ends: SubpathEnds? = nil
    ) -> CurvePlan {
        var plan = CurvePlan()
        plan.items = paths.map { path in path.subpaths.map { _ in [:] } }
        guard
            options.splineChains || options.chainCircles || options.ellipses
                || options.smoothChords
        else { return plan }
        for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
            for (subpathIndex, subpath) in path.subpaths.enumerated()
            where searched[pathIndex][subpathIndex] {
                let grid = grids[pathIndex][subpathIndex]
                let work = SubpathWork(
                    path: path, pathIndex: pathIndex, subpathIndex: subpathIndex,
                    elements: elements(of: subpath), grid: grid,
                    sigma: noise.sigma(grid: grid).value, jointGrid: noise.jointGrid(grid: grid))
                if options.ellipses { planEllipses(work, options, &arcs, &plan) }
                if options.chainCircles { planChordCircles(work, options, &arcs, plan) }
                if options.smoothChords { planChordSplines(work, options, arcs, &plan) }
                planCurves(work, options, &arcs, &plan, ends: ends)
            }
        }
        return plan
    }

    /// What is still unclaimed in a subpath: an arc's id or the largest number for what an
    /// ellipse took.
    private func owners(_ work: SubpathWork, _ arcs: ArcPlan, _ plan: CurvePlan) -> [Int32] {
        var owners = arcs.owner[work.pathIndex][work.subpathIndex]
        for item in plan.items[work.pathIndex][work.subpathIndex].values {
            for index in item.range { owners[index] = .max }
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
                    points: points, curves: run.kind == .curves, sigma: work.sigma, options)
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

    private func planChordCircles(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan, _ plan: CurvePlan
    ) {
        // Where an arc may have fewer chords than the first run tried, the test was asked for
        // the runs of that many or more before any short run was looked for (`SubpathArcs`).
        // What it took is placed where no ellipse has the chords since, and what is asked for
        // now is the short runs in the chords left, off those of a longer run it refused.
        var refused: [Bool]?
        if options.minimumLineSegments < ArcRecovery.firstRun {
            let early = arcs.tested[SIMD2(work.pathIndex, work.subpathIndex)]
            let free = owners(work, arcs, plan)
            for found in early?.circles ?? []
            where found.arc.range.allSatisfy({ free[$0] < 0 }) {
                place(found, work, &arcs)
            }
            var marks = [Bool](repeating: false, count: work.elements.count)
            for range in early?.refused ?? [] {
                for index in range { marks[index] = true }
            }
            refused = marks
        }
        for run in CurveRuns.chords(
            work.elements, owners: owners(work, arcs, plan), minimum: options.minimumLineSegments)
        {
            for found in CurveClassifier.chordRuns(
                work.elements, range: run.range, sigma: work.sigma, grid: work.grid, options,
                shortBeside: refused)
            {
                guard let circle = found.circle else { continue }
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
    private func place(_ found: CurveCircle, _ work: SubpathWork, _ arcs: inout ArcPlan) {
        let range = found.arc.range
        let vertices = DistinctPoints.of(
            [work.elements[range.lowerBound].start] + range.map { work.elements[$0].end }
        ).points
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
