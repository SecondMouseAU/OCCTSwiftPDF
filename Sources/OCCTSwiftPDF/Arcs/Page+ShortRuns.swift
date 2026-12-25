// Page+ShortRuns.swift
// OCCTSwiftPDF
//
// The arcs of fewer chords than the first run the search tries, added to a page's plan after all
// that the read with that many as the least finds.

import Foundation

extension PDF.Page {
    /// Adds to `plan` the arcs of fewer chords than ``ArcRecovery/firstRun`` that the
    /// tolerances take, in the chords `taken` does not mark (by path, subpath and segment).
    ///
    /// `plan` and `taken` are what the read with ``ArcRecovery/firstRun`` as the least found:
    /// its arcs, and with them the chords of its ellipses and of what the calibrated test
    /// took. None of that is looked at again, so a short run can stand in no chord of it and
    /// can undo none of it (issue 78).
    ///
    /// Short runs that meet on one circle are joined, as the arcs before them were
    /// (``ArcJoining``), and so is a short run with an arc of `plan` that it carries on, where
    /// that is an arc the tolerances took: the arc is then fitted again over both, which is
    /// the one way an arc of that read is another arc here, and it is a longer one on its
    /// circle. Two arcs of `plan` are joined only through a short run between them.
    func planShortRuns(
        _ options: PDF.ArcFitting, arcs plan: inout ArcPlan, taken: [[[Bool]]], grids: [[Double]],
        searched: [[Bool]], noise: CoordinateNoise
    ) {
        struct Short {
            var arc: RecoveredArc
            var path: Int
            var subpath: Int
        }
        let least = max(1, options.minimumLineSegments)
        guard least < ArcRecovery.firstRun else { return }
        var shorts: [Short] = []
        var elementsOf: [SIMD2<Int>: [ArcElement]] = [:]
        for (pathIndex, path) in paths.enumerated() where path.paint != .fill {
            for (subpathIndex, subpath) in path.subpaths.enumerated()
            where searched[pathIndex][subpathIndex] {
                // A short run needs that many chords that nothing took.
                let marks = taken[pathIndex][subpathIndex]
                guard marks.count(where: { !$0 }) >= least else { continue }
                let elements = self.elements(of: subpath)
                let found = ArcRecovery.shortRuns(
                    elements, options, taken: marks, grid: grids[pathIndex][subpathIndex])
                guard !found.isEmpty else { continue }
                elementsOf[SIMD2(pathIndex, subpathIndex)] = elements
                shorts += found.map { Short(arc: $0, path: pathIndex, subpath: subpathIndex) }
            }
        }
        guard !shorts.isEmpty else { return }

        // The arcs a short run may carry on: those the tolerances took, each where it was
        // drawn first.
        var home: [Int32: SIMD2<Int>] = [:]
        for (pathIndex, subpaths) in plan.owner.enumerated() {
            for (subpathIndex, owners) in subpaths.enumerated() {
                for id in owners where id >= 0 && home[id] == nil {
                    home[id] = SIMD2(pathIndex, subpathIndex)
                }
            }
        }
        let anchors = home.keys.sorted().filter {
            !plan.arcs[Int($0)].byTest && !plan.arcs[Int($0)].arc.isCircle
        }
        var dashes = DashClasses()
        var keyOf: [Int: String] = [:]
        let styled = Set(shorts.map(\.path)).union(anchors.compactMap { home[$0]?.x }).sorted()
        for pathIndex in styled {
            let style = StrokeStyle(of: paths[pathIndex])
            keyOf[pathIndex] = style.key(dashClass: dashes.index(of: style.dash))
        }
        let pool = shorts.map(\.arc) + anchors.map { plan.arcs[Int($0)].arc }
        let keys =
            shorts.map { keyOf[$0.path] ?? "" }
            + anchors.map { keyOf[home[$0]?.x ?? 0] ?? "" }
        let joins = ArcJoining.join(pool, keys: keys, options).filter {
            $0.members.contains { $0 < shorts.count }
        }

        // Where each arc of `plan` that a short run carries on took its segments.
        let carried = Set(
            joins.flatMap(\.members).filter { $0 >= shorts.count }
                .map { anchors[$0 - shorts.count] })
        var places: [Int32: [(key: SIMD2<Int>, range: Range<Int>)]] = [:]
        if !carried.isEmpty {
            for (pathIndex, subpaths) in plan.owner.enumerated() {
                for (subpathIndex, owners) in subpaths.enumerated() {
                    var index = 0
                    while index < owners.count {
                        let id = owners[index]
                        var end = index + 1
                        while end < owners.count, owners[end] == id { end += 1 }
                        if carried.contains(id) {
                            places[id, default: []].append(
                                (SIMD2(pathIndex, subpathIndex), index..<end))
                        }
                        index = end
                    }
                }
            }
        }
        // The ends of the segments `range` of a subpath, each vertex once.
        func vertices(_ key: SIMD2<Int>, _ range: Range<Int>) -> [SIMD2<Double>] {
            let elements = elementsOf[key] ?? self.elements(of: paths[key.x].subpaths[key.y])
            guard let first = range.first else { return [] }
            return DistinctPoints.of([elements[first].start] + range.map { elements[$0].end })
                .points
        }
        func take(_ short: Short, as id: Int32) {
            for index in short.arc.range { plan.owner[short.path][short.subpath][index] = id }
        }
        func radiusSigma(_ arc: RecoveredArc, _ points: [SIMD2<Double>]) -> Double? {
            RadiusUncertainty.of(
                arc.circle, points: DistinctPoints.of(points).points,
                sigma: noise.sigma(grid: arc.grid).value)?.radius
        }
        var joined = Set<Int>()
        for join in joins {
            let members = join.members.filter { $0 < shorts.count }.map { shorts[$0] }
            let others = join.members.filter { $0 >= shorts.count }
                .map { anchors[$0 - shorts.count] }
            joined.formUnion(join.members.filter { $0 < shorts.count })
            var sources: [PDF.Source] = []
            var segments = 0
            var points: [SIMD2<Double>] = []
            for member in join.members {
                if member < shorts.count {
                    let short = shorts[member]
                    let source = paths[short.path].source
                    if !sources.contains(source) { sources.append(source) }
                    segments += short.arc.lines
                    points += vertices(SIMD2(short.path, short.subpath), short.arc.range)
                } else {
                    let id = anchors[member - shorts.count]
                    for source in plan.arcs[Int(id)].sources where !sources.contains(source) {
                        sources.append(source)
                    }
                    segments += plan.arcs[Int(id)].segments
                    for place in places[id] ?? [] { points += vertices(place.key, place.range) }
                }
            }
            // The width is that of the stroke drawn first, which is also where the entity goes.
            let firstShort = members.min { ($0.path, $0.subpath) < ($1.path, $1.subpath) }
            let firstOther = others.min {
                guard let a = home[$0], let b = home[$1] else { return false }
                return (a.x, a.y) < (b.x, b.y)
            }
            var width = firstShort.map { paths[$0.path].lineWidth * 25.4 / 72 } ?? 0
            if let firstOther, let place = home[firstOther] {
                let before = firstShort.map { ($0.path, $0.subpath) < (place.x, place.y) }
                if before != true { width = plan.arcs[Int(firstOther)].lineWidth }
            }
            let placed = ArcPlan.Placed(
                arc: join.arc, sources: sources, lineWidth: width, segments: segments,
                radiusSigma: radiusSigma(join.arc, points))
            // An arc of the plan that is carried on keeps its place there, and takes what the
            // others of the join had.
            let id: Int32
            if let kept = others.min() {
                id = kept
                plan.arcs[Int(kept)] = placed
                for other in others where other != kept {
                    for place in places[other] ?? [] {
                        for index in place.range {
                            plan.owner[place.key.x][place.key.y][index] = id
                        }
                    }
                }
            } else {
                id = Int32(plan.arcs.count)
                plan.arcs.append(placed)
            }
            for short in members { take(short, as: id) }
        }
        for (index, short) in shorts.enumerated() where !joined.contains(index) {
            let id = Int32(plan.arcs.count)
            plan.arcs.append(
                ArcPlan.Placed(
                    arc: short.arc, sources: [paths[short.path].source],
                    lineWidth: paths[short.path].lineWidth * 25.4 / 72,
                    segments: short.arc.lines,
                    radiusSigma: radiusSigma(
                        short.arc, vertices(SIMD2(short.path, short.subpath), short.arc.range))))
            take(short, as: id)
        }
    }
}
