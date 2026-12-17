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
            /// The segments (lines and curves) it replaces.
            var segments: Int
            /// The standard error of the radius, where the options give the noise.
            var radiusSigma: Double?
        }

        var arcs: [Placed] = []
        /// For each path, each subpath and each segment of it: the arc that takes the segment, or
        /// `-1`.
        var owner: [[[Int32]]] = []
    }

    /// The circles and arcs of this page's stroked paths.
    ///
    /// Each subpath is searched for runs one circle fits; arcs that meet on one circle, in one
    /// subpath or several, are joined and fitted again over the whole. A run of curves and chords
    /// that still sweeps less than the general minimum gives up its chords, and its curves are
    /// searched again on their own; then arcs with curves that sweep less than their minimum are
    /// dropped.
    func arcPlan(_ options: PDF.ArcFitting) -> ArcPlan {
        struct Candidate {
            var arc: RecoveredArc
            var path: Int
            var subpath: Int
            var style: String
        }
        struct Run {
            var arc: RecoveredArc
            var members: [Int]
        }
        let transform = toPaper
        // Millimetres on the paper to a page unit: the grid of a subpath is found in the latter.
        let scale = (transform.a * transform.a + transform.b * transform.b).squareRoot()
        func paper(_ p: CGPoint) -> SIMD2<Double> {
            let q = p.applying(transform)
            return SIMD2(q.x, q.y)
        }
        // Pieces of a circle can each be short; the minimum applies to the whole.
        let curveSweepDeg = min(options.curveFloorDeg, 10)
        var candidates: [Candidate] = []
        // The elements of each subpath that has a candidate, by path and subpath.
        var searched: [SIMD2<Int>: [ArcElement]] = [:]
        var grids: [SIMD2<Int>: Double] = [:]
        // Shapes that are text recovered by OCR are not in the drawing, so no arc is in them.
        let text = ocrShapes
        for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
            let style = "\(path.layer ?? "0")|\(Self.aci(path.strokeColour))"
            for (subpathIndex, subpath) in path.subpaths.enumerated()
            where !isPageBorder(subpath) && text[pathIndex]?.contains(subpathIndex) != true {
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
                let grid = CoordinateGrid.step(of: subpath) * scale
                for arc in ArcRecovery.recover(
                    elements, options, curveSweepDeg: curveSweepDeg, grid: grid)
                {
                    candidates.append(
                        Candidate(arc: arc, path: pathIndex, subpath: subpathIndex, style: style))
                    searched[SIMD2(pathIndex, subpathIndex)] = elements
                    grids[SIMD2(pathIndex, subpathIndex)] = grid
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
        // The arcs of each unbroken stretch of curves in a candidate, its chords left out.
        func curvesAlone(_ candidate: Candidate) -> [Candidate] {
            let elements = searched[SIMD2(candidate.path, candidate.subpath)] ?? []
            var stretches: [Range<Int>] = []
            for index in candidate.arc.range where elements[index].isCurve {
                if let last = stretches.last, last.upperBound == index {
                    stretches[stretches.count - 1] = last.lowerBound..<(index + 1)
                } else {
                    stretches.append(index..<(index + 1))
                }
            }
            return stretches.flatMap { stretch in
                ArcRecovery.recover(
                    Array(elements[stretch]), options, curveSweepDeg: curveSweepDeg,
                    grid: grids[SIMD2(candidate.path, candidate.subpath)] ?? 0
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
        var runs = joined()

        // Runs of curves only are held to the curve floor; runs with chords, to the general one.
        let minimum = options.minimumSweepDeg * .pi / 180 - 1e-9
        let curveMinimum = options.curveFloorDeg * .pi / 180 - 1e-9
        // A short chord beside a short arc of curves makes a mixed run, held to the general
        // minimum: the chords are given up, so that the curves are judged as they would be alone.
        let short = Set(
            runs.filter { $0.arc.curves > 0 && $0.arc.lines > 0 && abs($0.arc.sweep) < minimum }
                .flatMap(\.members))
        if !short.isEmpty {
            candidates = candidates.indices.flatMap {
                short.contains($0) ? curvesAlone(candidates[$0]) : [candidates[$0]]
            }
            runs = joined()
        }

        var plan = ArcPlan()
        plan.owner = paths.map { path in
            path.subpaths.map { [Int32](repeating: -1, count: $0.segments.count) }
        }
        for run in runs {
            let floor = run.arc.lines == 0 ? curveMinimum : minimum
            if run.arc.curves > 0 && abs(run.arc.sweep) < floor { continue }
            var sources: [PDF.Source] = []
            var segments = 0
            for member in run.members {
                let source = paths[candidates[member].path].source
                if !sources.contains(source) { sources.append(source) }
                segments += candidates[member].arc.range.count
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
            let sigma = options.coordinateNoise.flatMap { noise in
                RadiusUncertainty.of(
                    run.arc.circle,
                    points: DistinctPoints.of(run.members.flatMap { vertices(of: candidates[$0]) })
                        .points, sigma: noise)?.radius
            }
            plan.arcs.append(
                ArcPlan.Placed(
                    arc: run.arc, sources: sources, lineWidth: width * 25.4 / 72,
                    segments: segments, radiusSigma: sigma))
        }
        return plan
    }
}
