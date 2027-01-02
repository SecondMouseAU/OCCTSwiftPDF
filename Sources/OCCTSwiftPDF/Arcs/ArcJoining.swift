// ArcJoining.swift
// OCCTSwiftPDF
//
// Joins arcs that a writer split between subpaths or paths: DraftingCAD through Quartz draws a
// circle as two arcs in two strokes, so no run inside one subpath is the circle. Arcs on one circle
// that meet end to start, in strokes of one style, are fitted again as one run.

import Foundation

enum ArcJoining {
    /// Arcs joined into one: the positions of the members (two or more, in order along the run)
    /// and the arc over all of them.
    struct Joined: Equatable {
        var members: [Int]
        var arc: RecoveredArc
    }

    /// The joins among `arcs`, where only arcs with the same `keys` are joined: the key of an arc
    /// is the style of its stroke (``StrokeStyle/key``: layer, colour and dash pattern), so a
    /// dashed arc is never joined to a solid one.
    ///
    /// Two arcs are neighbours when the first ends where the second starts, within the
    /// tolerance, and their circles agree within it. An arc with more than one neighbour at an end
    /// is left alone, since which continues it is not known. The joined run is fitted again over
    /// every point and must still be within the tolerance, go one way, and not go further than
    /// once round.
    static func join(_ arcs: [RecoveredArc], keys: [String], _ options: PDF.ArcFitting) -> [Joined]
    {
        precondition(arcs.count == keys.count)
        func ccwStart(_ arc: RecoveredArc) -> SIMD2<Double> {
            arc.sweep >= 0 ? arc.points[0] : arc.points[arc.points.count - 1]
        }
        func ccwEnd(_ arc: RecoveredArc) -> SIMD2<Double> {
            arc.sweep >= 0 ? arc.points[arc.points.count - 1] : arc.points[0]
        }
        func tolerance(_ arc: RecoveredArc) -> Double {
            ArcRecovery.tolerance(
                curves: arc.curves, radius: arc.circle.radius, grid: arc.grid, options)
        }
        // Start points by key and cell, so each end looks only at the starts near it: a cell is
        // wider than the slack of any arc, and the ends look in the cells round their own.
        let cell = max(0.5, arcs.map { 2 * tolerance($0) }.max() ?? 0)
        // No cell for a point that is not finite or too far out to number: its arc joins nothing.
        func cellOf(_ p: SIMD2<Double>) -> [Int]? {
            let x = (p.x / cell).rounded(.down)
            let y = (p.y / cell).rounded(.down)
            guard x.isFinite, y.isFinite, abs(x) < 1e15, abs(y) < 1e15 else { return nil }
            return [Int(x), Int(y)]
        }
        var starts: [String: [Int]] = [:]
        for (index, arc) in arcs.enumerated() where !arc.isCircle && arc.points.count >= 2 {
            guard let c = cellOf(ccwStart(arc)) else { continue }
            starts["\(keys[index])|\(c[0])/\(c[1])", default: []].append(index)
        }
        var successors: [[Int]] = Array(repeating: [], count: arcs.count)
        var predecessors: [[Int]] = Array(repeating: [], count: arcs.count)
        for (index, arc) in arcs.enumerated() where !arc.isCircle && arc.points.count >= 2 {
            let end = ccwEnd(arc)
            guard let c = cellOf(end) else { continue }
            let slack = 2 * tolerance(arc)
            for dx in -1...1 {
                for dy in -1...1 {
                    for other in starts["\(keys[index])|\(c[0] + dx)/\(c[1] + dy)"] ?? []
                    where other != index {
                        let o = arcs[other]
                        let circles =
                            ArcRecovery.distance(arc.circle.centre, o.circle.centre) <= slack
                            && abs(arc.circle.radius - o.circle.radius) <= slack
                        if circles && ArcRecovery.distance(end, ccwStart(o)) <= slack {
                            successors[index].append(other)
                            predecessors[other].append(index)
                        }
                    }
                }
            }
        }
        // Follow a link only where it is the one way on from the arc and the one way into the next.
        var next: [Int?] = Array(repeating: nil, count: arcs.count)
        for index in arcs.indices where successors[index].count == 1 {
            let other = successors[index][0]
            if predecessors[other].count == 1 { next[index] = other }
        }
        let followed = Set(next.compactMap { $0 })
        var chains: [[Int]] = []
        var seen = Set<Int>()
        func follow(from index: Int) {
            var chain = [index]
            seen.insert(index)
            var at = index
            while let following = next[at], !seen.contains(following) {
                chain.append(following)
                seen.insert(following)
                at = following
            }
            if chain.count >= 2 { chains.append(chain) }
        }
        for index in arcs.indices where next[index] != nil && !followed.contains(index) {
            follow(from: index)
        }
        // What is left follows itself round: a circle in two or more arcs.
        for index in arcs.indices where next[index] != nil && !seen.contains(index) {
            follow(from: index)
        }

        var joined: [Joined] = []
        for chain in chains {
            if let arc = refit(chain.map { arcs[$0] }, options) {
                joined.append(Joined(members: chain, arc: arc))
            }
        }
        return joined
    }

    /// For each of `arcs`, the sweep of the whole it is a piece of, in radians: that of the run
    /// it is joined into under `keys`, or its own where it is joined to nothing.
    ///
    /// With keys that leave the dash pattern out, this is the sweep a piece is held to the
    /// minimum by: the dashed and the solid parts of one circle are entities of their own, and a
    /// short one of them is still an arc, because one circle fits it and its neighbours together.
    static func wholeSweeps(
        _ arcs: [RecoveredArc], keys: [String], _ options: PDF.ArcFitting
    ) -> [Double] {
        var sweeps = arcs.map { abs($0.sweep) }
        for joined in join(arcs, keys: keys, options) {
            for member in joined.members {
                sweeps[member] = max(sweeps[member], abs(joined.arc.sweep))
            }
        }
        return sweeps
    }

    /// The arcs, in the order they go round counterclockwise, as one run fitted over all their
    /// points, or `nil` when no circle fits them all.
    private static func refit(_ arcs: [RecoveredArc], _ options: PDF.ArcFitting) -> RecoveredArc? {
        var points: [SIMD2<Double>] = []
        for arc in arcs {
            let ordered = arc.sweep >= 0 ? arc.points : arc.points.reversed()
            points.append(contentsOf: points.isEmpty ? ordered : Array(ordered.dropFirst()))
        }
        guard let circle = Circle.fitting(points),
            circle.radius >= options.minimumRadius, circle.radius <= options.maximumRadius
        else { return nil }
        let curves = arcs.reduce(0) { $0 + $1.curves }
        let lines = arcs.reduce(0) { $0 + $1.lines }
        let grid = arcs.map(\.grid).max() ?? 0
        let tolerance = ArcRecovery.tolerance(
            curves: curves, radius: circle.radius, grid: grid, options)
        let middles = arcs.flatMap(\.chordMiddles)
        let (worst, squares) = ArcRecovery.residuals(of: points, and: middles, about: circle)
        guard worst <= tolerance else { return nil }
        let (total, steps) = ArcRecovery.walk(points, about: circle)
        let backwards = ArcRecovery.backwardsBound(tolerance: tolerance, radius: circle.radius)
        guard total > 0, !steps.contains(where: { $0 < -backwards }),
            total <= 2 * .pi + ArcRecovery.overdraw
        else { return nil }
        // Chords only: the joined run must be cut in steps like any other run of chords. The
        // ratio of all its chords against their limit is asked first. Where that fails, it is
        // asked of the chords it was asked of in the members, against the limit of those: a
        // chord taken in at an end of one (`RecoveredArc.endChords`) was not held to it there
        // and is not here. Either will do, so marking a chord never takes a join away.
        var stepRatio = arcs.map(\.stepRatio).max() ?? 1
        let endChords = Self.endChords(of: arcs)
        if curves == 0 {
            let sizes = steps.map { abs($0) }.filter { $0 > 1e-12 }
            let moved =
                2
                * ArcRecovery.noise(
                    grid: grid, radius: circle.radius, curves: curves, options) / circle.radius
            guard let largest = sizes.max(), let smallest = sizes.min(),
                largest <= options.maximumLineStepDeg * .pi / 180 + moved + 1e-9
            else { return nil }
            stepRatio = largest / smallest
            let whole = ArcRecovery.stepRatioLimit(
                grid: grid, radius: circle.radius, lines: lines, sweep: total, options)
            if stepRatio > whole {
                let left = Set(endChords)
                let asked = steps.indices.filter { !left.contains($0) }.map { steps[$0] }
                let askedSizes = asked.map { abs($0) }.filter { $0 > 1e-12 }
                guard !left.isEmpty, let most = askedSizes.max(), let least = askedSizes.min()
                else { return nil }
                let limit = ArcRecovery.stepRatioLimit(
                    grid: grid, radius: circle.radius, lines: lines - left.count,
                    sweep: asked.reduce(0, +), options)
                guard most / least <= limit else { return nil }
            }
        }
        let closes = ArcRecovery.closed(
            first: points[0], last: points[points.count - 1], sweep: total, tolerance)
        return RecoveredArc(
            range: 0..<0, circle: circle,
            startAngle: atan2(points[0].y - circle.centre.y, points[0].x - circle.centre.x),
            sweep: total, isCircle: closes, maxResidual: worst,
            rmsResidual: (squares / Double(points.count)).squareRoot(), curves: curves,
            lines: lines, stepRatio: stepRatio, points: points, chordMiddles: middles, grid: grid,
            endChords: endChords)
    }

    /// The chords the members of a joined run took in at an end, by position among the steps of
    /// the joined run: `arcs` in the order they go round counterclockwise, each from its start
    /// or, where it was drawn clockwise, from its end.
    private static func endChords(of arcs: [RecoveredArc]) -> [Int] {
        var out: [Int] = []
        var offset = 0
        for arc in arcs {
            let count = arc.points.count - 1
            out += arc.endChords.map { offset + (arc.sweep >= 0 ? $0 : count - 1 - $0) }.sorted()
            offset += count
        }
        return out
    }
}
