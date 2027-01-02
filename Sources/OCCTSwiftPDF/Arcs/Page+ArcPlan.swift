// Page+ArcPlan.swift
// OCCTSwiftPDF
//
// Where a page's circles and arcs are: the runs of curves and of short lines in its paths that one
// circle fits, across subpaths and strokes, before anything is put in the drawing.

import Foundation

extension PDF.Page {
    /// Where one recovered circle or arc was drawn.
    struct ArcPlan {
        /// A circle or arc and the stroke or strokes it replaces.
        struct Placed {
            var arc: RecoveredArc
            /// The operators that drew it, in order along the run, each once.
            var sources: [PDF.Source]
            /// The width of the stroke drawn first, in millimetres on the paper.
            var lineWidth: Double
            /// The segments (lines and curves) it replaces: those that have length.
            ///
            /// The points a subpath repeats among them and next to them are the arc's in
            /// `owner` too, and are not counted here.
            var segments: Int
            /// The standard error of the radius.
            var radiusSigma: Double?
            /// Whether the calibrated test took it, not the tolerances.
            var byTest = false
        }

        var arcs: [Placed] = []
        /// For each path, each subpath and each segment of it: the arc that takes the segment, or
        /// `-1`.
        var owner: [[[Int32]]] = []
        /// The subpaths, by path and subpath, of which the tolerances took an arc that
        /// ``PDF/ArcFitting/minimumSagitta`` then refused.
        ///
        /// What is asked only where an arc was taken is asked there too: the whole of such a
        /// subpath can bow enough where its pieces do not.
        var refusedAsFlat: Set<SIMD2<Int>> = []

        /// Gives up all that the arcs `ids` took of a subpath, their segments and the points it
        /// repeats among and next to them: the arcs no longer take them.
        mutating func release(arcs ids: Set<Int32>, path: Int, subpath: Int) {
            for index in owner[path][subpath].indices
            where ids.contains(owner[path][subpath][index]) {
                owner[path][subpath][index] = -1
            }
        }

        /// Adds an arc that takes the segments `range` of a subpath.
        mutating func add(_ placed: Placed, path: Int, subpath: Int, range: Range<Int>) {
            let id = Int32(arcs.count)
            arcs.append(placed)
            for index in range { owner[path][subpath][index] = id }
        }
    }

    /// The step of the grid each subpath's coordinates lie on, in millimetres on the paper, by
    /// path and subpath: 0 for a subpath with too few points to show one.
    func subpathGrids() -> [[Double]] {
        let transform = toPaper
        // Millimetres on the paper to a page unit: the grid of a subpath is found in the latter.
        let scale = (transform.a * transform.a + transform.b * transform.b).squareRoot()
        return paths.map { path in path.subpaths.map { CoordinateGrid.step(of: $0) * scale } }
    }

    /// The subpaths of the page that recovery looks in, by path and subpath: those of a stroked
    /// path that are not the page's border and not a shape that text recovered by OCR was drawn
    /// with.
    func searchedSubpaths() -> [[Bool]] {
        let text = ocrShapes
        return paths.enumerated().map { pathIndex, path in
            path.subpaths.enumerated().map { subpathIndex, subpath in
                path.paint != .fill && !isPageBorder(subpath)
                    && text[pathIndex]?.contains(subpathIndex) != true
            }
        }
    }

    /// The segments of `subpath` in millimetres on the paper.
    func elements(of subpath: PDF.Subpath) -> [ArcElement] {
        let transform = toPaper
        func paper(_ p: CGPoint) -> SIMD2<Double> {
            let q = p.applying(transform)
            return SIMD2(q.x, q.y)
        }
        var elements: [ArcElement] = []
        var from = paper(subpath.start)
        for segment in subpath.segments {
            switch segment {
            case .line(let to):
                elements.append(.line(from, paper(to)))
            case .curve(let c1, let c2, let to):
                elements.append(.curve(from, paper(c1), paper(c2), paper(to)))
            }
            from = elements[elements.count - 1].end
        }
        return elements
    }

    /// The circles and arcs of this page's stroked paths.
    ///
    /// Each subpath is searched for runs one circle fits; arcs that meet on one circle, in one
    /// subpath or several, are joined and fitted again over the whole, where their strokes have
    /// one style (``StrokeStyle``): a dashed arc and a solid one stay two entities, each held to
    /// the minimum sweep by the whole they make. A run of curves and chords
    /// that still sweeps less than the general minimum gives up its chords, and its curves are
    /// searched again on their own; then arcs with curves that sweep less than their minimum are
    /// dropped, and arcs that bow less than ``PDF/ArcFitting/minimumSagitta``.
    ///
    /// No arc of chords here has fewer than ``ArcRecovery/firstRun`` of them, whatever the
    /// options allow: the page's ellipses and what the calibrated test takes come before a
    /// shorter run, which ``curvePlan(_:arcs:grids:searched:noise:ends:)`` adds after them
    /// (``planShortRuns(_:arcs:taken:grids:searched:noise:)``).
    func arcPlan(
        _ given: PDF.ArcFitting, grids: [[Double]], searched searchedSubpaths: [[Bool]],
        noise: CoordinateNoise, ends: SubpathEnds? = nil
    ) -> ArcPlan {
        let options = given.longRunsOnly
        struct Candidate {
            var arc: RecoveredArc
            var path: Int
            var subpath: Int
            var style: String
            /// The style without the dash pattern.
            var outline: String
        }
        struct Run {
            var arc: RecoveredArc
            var members: [Int]
        }
        // Pieces of a circle can each be short; the minimum applies to the whole.
        let curveSweepDeg = min(options.curveFloorDeg, 10)
        var candidates: [Candidate] = []
        // The elements of each subpath that has a candidate, by path and subpath.
        var searched: [SIMD2<Int>: [ArcElement]] = [:]
        var gridOf: [SIMD2<Int>: Double] = [:]
        var dashes = DashClasses()
        for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
            let style = StrokeStyle(of: path)
            for (subpathIndex, subpath) in path.subpaths.enumerated()
            where searchedSubpaths[pathIndex][subpathIndex] {
                let elements = self.elements(of: subpath)
                let grid = grids[pathIndex][subpathIndex]
                for arc in ArcRecovery.recover(
                    elements, options, curveSweepDeg: curveSweepDeg, grid: grid,
                    sigma: noise.sigma(grid: grid).value)
                {
                    candidates.append(
                        Candidate(
                            arc: arc, path: pathIndex, subpath: subpathIndex,
                            style: style.key(dashClass: dashes.index(of: style.dash)),
                            outline: style.outlineKey))
                    searched[SIMD2(pathIndex, subpathIndex)] = elements
                    gridOf[SIMD2(pathIndex, subpathIndex)] = grid
                }
            }
        }

        // Join what meets on one circle; what does not stays as it was found.
        func joined() -> [Run] {
            let joins = ArcJoining.join(
                candidates.map(\.arc), keys: candidates.map(\.style), options)
            var members = Set<Int>()
            var runs: [Run] = []
            for join in joins {
                runs.append(Run(arc: join.arc, members: join.members))
                members.formUnion(join.members)
            }
            for index in candidates.indices where !members.contains(index) {
                runs.append(Run(arc: candidates[index].arc, members: [index]))
            }
            return runs
        }
        // The ends of the segments a candidate replaces, each vertex once.
        func vertices(of candidate: Candidate) -> [SIMD2<Double>] {
            let elements = searched[SIMD2(candidate.path, candidate.subpath)] ?? []
            guard let first = candidate.arc.range.first else { return [] }
            var points = DistinctPoints.of(
                [elements[first].start] + candidate.arc.range.map { elements[$0].end }
            ).points
            // A circle that closes on itself has its first vertex last as well.
            if candidate.arc.isCircle, let first = points.first, let last = points.last,
                points.count > 1, hypot(last.x - first.x, last.y - first.y) <= 1e-7
            {
                points.removeLast()
            }
            return points
        }
        // The arcs of each unbroken stretch of curves in a candidate, its chords left out. A
        // point the subpath repeats is no chord and breaks no stretch.
        func curvesAlone(_ candidate: Candidate) -> [Candidate] {
            let elements = searched[SIMD2(candidate.path, candidate.subpath)] ?? []
            var stretches: [Range<Int>] = []
            for index in candidate.arc.range
            where elements[index].isCurve || elements[index].isPoint {
                if let last = stretches.last, last.upperBound == index {
                    stretches[stretches.count - 1] = last.lowerBound..<(index + 1)
                } else {
                    stretches.append(index..<(index + 1))
                }
            }
            return stretches.flatMap { stretch in
                ArcRecovery.recover(
                    Array(elements[stretch]), options, curveSweepDeg: curveSweepDeg,
                    grid: gridOf[SIMD2(candidate.path, candidate.subpath)] ?? 0,
                    sigma: noise.sigma(grid: gridOf[SIMD2(candidate.path, candidate.subpath)] ?? 0)
                        .value
                ).map {
                    var found = candidate
                    found.arc = $0
                    let offset = stretch.lowerBound
                    let (lower, upper) = ($0.range.lowerBound, $0.range.upperBound)
                    found.arc.range = (lower + offset)..<(upper + offset)
                    return found
                }
            }
        }
        // The sweep a run is held to a minimum by: the dashed and the solid parts of one circle are
        // runs of their own, and each is judged by the sweep of the whole they make.
        // A candidate in `apart` is part of no whole: it has a key of its own.
        func wholeSweeps(apart: Set<Int> = []) -> [Double] {
            ArcJoining.wholeSweeps(
                candidates.map(\.arc),
                keys: candidates.indices.map {
                    apart.contains($0) ? "\($0)\n" : candidates[$0].outline
                }, options)
        }
        var runs = joined()
        var whole = wholeSweeps()
        func sweep(_ run: Run) -> Double {
            max(abs(run.arc.sweep), run.members.map { whole[$0] }.max() ?? 0)
        }

        // Runs of curves only are held to the curve floor; runs with chords, to the general one.
        let minimum = options.minimumSweepDeg * .pi / 180 - 1e-9
        let curveMinimum = options.curveFloorDeg * .pi / 180 - 1e-9
        // A short chord beside a short arc of curves makes a mixed run, held to the general
        // minimum: the chords are given up, so that the curves are judged as they would be alone.
        let short = Set(
            runs.filter { $0.arc.curves > 0 && $0.arc.lines > 0 && sweep($0) < minimum }
                .flatMap(\.members))
        if !short.isEmpty {
            candidates = candidates.indices.flatMap {
                short.contains($0) ? curvesAlone(candidates[$0]) : [candidates[$0]]
            }
            runs = joined()
            whole = wholeSweeps()
        }

        var plan = ArcPlan()
        plan.owner = paths.map { path in
            path.subpaths.map { [Int32](repeating: -1, count: $0.segments.count) }
        }
        // A run of curves that another curve carries on off its circle is a piece of that curve.
        func isPiece(_ member: Int, on circle: Circle, of ends: SubpathEnds) -> Bool {
            let candidate = candidates[member]
            let key = SIMD2(candidate.path, candidate.subpath)
            return CurveContinuation.isPiece(
                searched[key] ?? [], range: candidate.arc.range, circle: circle,
                path: candidate.path, subpath: candidate.subpath, ends: ends,
                grid: noise.jointGrid(grid: gridOf[key] ?? 0), options)
        }
        func mayBePiece(_ run: Run) -> Bool {
            run.arc.curves > 0 && run.arc.lines == 0 && !run.arc.isCircle
        }
        // Of arcs joined across strokes only the one carried on is given back: the others are
        // joined again without it, and that is asked again of what they make.
        if let ends {
            for _ in 0..<4 {
                var pieces = Set<Int>()
                for run in runs where run.members.count > 1 && mayBePiece(run) {
                    pieces.formUnion(
                        run.members.filter { isPiece($0, on: run.arc.circle, of: ends) })
                }
                if pieces.isEmpty { break }
                candidates = candidates.indices.filter { !pieces.contains($0) }
                    .map { candidates[$0] }
                runs = joined()
                whole = wholeSweeps()
            }
        }
        // A run given back as a piece of a longer curve is drawn as no arc, and it is part of no
        // whole either: the run beside it in another dash pattern is judged without it.
        var givenBack = Set<Int>()
        if let ends {
            for run in runs where mayBePiece(run) {
                if run.members.contains(where: { isPiece($0, on: run.arc.circle, of: ends) }) {
                    givenBack.formUnion(run.members)
                }
            }
            if !givenBack.isEmpty { whole = wholeSweeps(apart: givenBack) }
        }
        for run in runs {
            let floor = run.arc.lines == 0 ? curveMinimum : minimum
            if run.arc.curves > 0 && sweep(run) < floor { continue }
            if run.members.contains(where: givenBack.contains) { continue }
            // Too flat to tell from a line at the noise the caller gave, judged by the whole too.
            if ArcRecovery.isTooFlat(
                radius: run.arc.circle.radius, sweep: sweep(run), options)
            {
                // One drawn in several subpaths is the whole of none of them.
                let within = Set(
                    run.members.map { SIMD2(candidates[$0].path, candidates[$0].subpath) })
                if within.count == 1 { plan.refusedAsFlat.formUnion(within) }
                continue
            }
            var sources: [PDF.Source] = []
            var segments = 0
            for member in run.members {
                let source = paths[candidates[member].path].source
                if !sources.contains(source) { sources.append(source) }
                segments += candidates[member].arc.curves + candidates[member].arc.lines
            }
            let id = Int32(plan.arcs.count)
            for member in run.members {
                let candidate = candidates[member]
                for index in candidate.arc.range {
                    plan.owner[candidate.path][candidate.subpath][index] = id
                }
            }
            // The width is that of the stroke drawn first, which is also where the entity goes.
            let firstDrawn = run.members.min {
                (candidates[$0].path, candidates[$0].subpath)
                    < (candidates[$1].path, candidates[$1].subpath)
            }
            let width = firstDrawn.map { paths[candidates[$0].path].lineWidth } ?? 0
            // The vertices of the run are the measurements; the points sampled along a curve are
            // not.
            let sigma = RadiusUncertainty.of(
                run.arc.circle,
                points: DistinctPoints.of(run.members.flatMap { vertices(of: candidates[$0]) })
                    .points, sigma: noise.sigma(grid: run.arc.grid).value)?.radius
            plan.arcs.append(
                ArcPlan.Placed(
                    arc: run.arc, sources: sources, lineWidth: width * 25.4 / 72,
                    segments: segments, radiusSigma: sigma))
        }
        return plan
    }
}
