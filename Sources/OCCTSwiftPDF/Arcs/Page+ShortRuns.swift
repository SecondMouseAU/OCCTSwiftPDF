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
    /// (``ArcJoining``), and then what they make with an arc of `plan` that it carries on,
    /// where that is an arc the tolerances took: the arc is fitted again over both, which is
    /// the one way an arc of that read is another arc here, and it is a longer one on its
    /// circle. Two arcs of `plan` are joined only through a short run between them, never
    /// end to end. What is placed bows at least ``PDF/ArcFitting/minimumSagitta``.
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
        // Short runs are joined with one another first, so that no arc of the plan stands
        // between two of them and what they make: each run, or each join of runs, is one unit.
        let shortKeys = shorts.map { keyOf[$0.path] ?? "" }
        var units: [(arc: RecoveredArc, shorts: [Int])] = ArcJoining.join(
            shorts.map(\.arc), keys: shortKeys, options
        ).map { ($0.arc, $0.members) }
        let together = Set(units.flatMap(\.shorts))
        units += shorts.indices.filter { !together.contains($0) }.map { (shorts[$0].arc, [$0]) }
        // Then the units with the arcs of the plan. A join that would put two of those arcs
        // end to end is left out: the plan did not join them, and a short run is no reason to.
        let pool = units.map(\.arc) + anchors.map { plan.arcs[Int($0)].arc }
        let keys =
            units.map { shortKeys[$0.shorts[0]] } + anchors.map { keyOf[home[$0]?.x ?? 0] ?? "" }
        let joins = ArcJoining.join(pool, keys: keys, options).filter { join in
            let isAnchor = join.members.map { $0 >= units.count }
            guard isAnchor.contains(false), isAnchor.contains(true) else { return false }
            let ring = join.arc.isCircle ? isAnchor + [isAnchor[0]] : isAnchor
            return !zip(ring, ring.dropFirst()).contains { $0 && $1 }
        }

        // Where each arc of `plan` that a short run carries on took its segments.
        let carried = Set(
            joins.flatMap(\.members).filter { $0 >= units.count }
                .map { anchors[$0 - units.count] })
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
        // Puts `arc` in the plan for `parts`, in order along it: each a short run, or an arc
        // of the plan.
        func place(_ arc: RecoveredArc, _ parts: [(short: Int?, other: Int32?)]) {
            // The floor is asked of the whole a join makes, as ``arcPlan`` asks it. An arc of
            // the plan that the join carries on stands as it was.
            if ArcRecovery.isTooFlat(radius: arc.circle.radius, sweep: arc.sweep, options) {
                return
            }
            let members = parts.compactMap(\.short)
            let others = parts.compactMap(\.other)
            var sources: [PDF.Source] = []
            var segments = 0
            var points: [SIMD2<Double>] = []
            for part in parts {
                if let id = part.other {
                    for source in plan.arcs[Int(id)].sources where !sources.contains(source) {
                        sources.append(source)
                    }
                    segments += plan.arcs[Int(id)].segments
                    for place in places[id] ?? [] { points += vertices(place.key, place.range) }
                } else if let short = part.short.map({ shorts[$0] }) {
                    let source = paths[short.path].source
                    if !sources.contains(source) { sources.append(source) }
                    segments += short.arc.lines
                    points += vertices(SIMD2(short.path, short.subpath), short.arc.range)
                }
            }
            // The width is that of the stroke drawn first, which is also where the entity goes.
            var drawn: (path: Int, subpath: Int, width: Double)?
            func offer(_ path: Int, _ subpath: Int, _ width: Double) {
                if let first = drawn, (first.path, first.subpath) <= (path, subpath) { return }
                drawn = (path, subpath, width)
            }
            for id in others {
                if let at = home[id] { offer(at.x, at.y, plan.arcs[Int(id)].lineWidth) }
            }
            for short in members.map({ shorts[$0] }) {
                offer(short.path, short.subpath, paths[short.path].lineWidth * 25.4 / 72)
            }
            let placed = ArcPlan.Placed(
                arc: arc, sources: sources, lineWidth: drawn?.width ?? 0, segments: segments,
                radiusSigma: RadiusUncertainty.of(
                    arc.circle, points: DistinctPoints.of(points).points,
                    sigma: noise.sigma(grid: arc.grid).value)?.radius)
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
            for short in members.map({ shorts[$0] }) {
                for index in short.arc.range { plan.owner[short.path][short.subpath][index] = id }
            }
        }
        var carrying = Set<Int>()
        for join in joins {
            carrying.formUnion(join.members.filter { $0 < units.count })
            place(
                join.arc,
                join.members.flatMap { member -> [(short: Int?, other: Int32?)] in
                    member < units.count
                        ? units[member].shorts.map { ($0, nil) }
                        : [(nil, anchors[member - units.count])]
                })
        }
        for (index, unit) in units.enumerated() where !carrying.contains(index) {
            place(unit.arc, unit.shorts.map { ($0, nil) })
        }
    }
}
