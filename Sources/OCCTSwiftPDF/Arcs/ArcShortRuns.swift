// ArcShortRuns.swift
// OCCTSwiftPDF
//
// The arcs of fewer chords than the first run the search tries, looked for last and only in the
// chords no longer arc took.

import Foundation

extension ArcRecovery {
    /// The arcs in the stretches of straight segments of `elements` that `taken` does not mark,
    /// where an arc of chords may have fewer than ``firstRun`` of them; none where it may not.
    ///
    /// This is the second search of
    /// ``recover(_:_:curveSweepDeg:grid:sigma:count:maximumRun:drawn:)``.
    /// The first finds the arcs as if no arc had fewer chords than ``firstRun``, and a caller
    /// may add to `taken` what else it found among the chords left: a page marks all that
    /// its read with ``firstRun`` as the least took, the ellipses and the circles and arcs of
    /// the calibrated test with the arcs of the tolerances. So a run of seven chords
    /// never stands where a longer arc over some of its chords was accepted: the seven are the
    /// first or the last chords of that arc as often as they are a fillet of their own, and one
    /// circle fits them either way.
    ///
    /// From each chord of a stretch a short run is tried only where the first search had
    /// nothing to judge: the ``firstRun`` chords from there do not fit one circle, or fit one
    /// only with a chord too unlike the others, or the stretch has fewer left. Where they fit
    /// evenly the run is the first search's to judge, and a run of fewer chords from there
    /// would be a piece of it. The run tried is otherwise the longest of under ``firstRun``
    /// chords, down to the fewest an arc may have, that fits and is cut evenly; where that is
    /// fewer than the most a short run has (the options allow an arc of six chords or under),
    /// it gives way to a run of more chords that starts on one of its chords. (The short
    /// run is fitted first and the ``firstRun`` chords only where it stands, which is one fit
    /// a chord where there is none.) It ends where its stretch does, though the chords past
    /// that are still read to tell whether the curve carries on there. A point the subpath
    /// repeats is no chord, as in the first search, and a run has in its range those next to
    /// it that are not marked.
    static func shortRuns(
        _ all: [ArcElement], _ options: PDF.ArcFitting, taken: [Bool], grid: Double = 0,
        count: SearchCount? = nil
    ) -> [RecoveredArc] {
        let least = max(1, options.minimumLineSegments)
        guard least < firstRun else { return [] }
        let drawn = DrawnElements(all)
        let elements = drawn?.elements ?? all
        let blocked = drawn?.drawn(taken) ?? taken
        guard elements.count >= least else { return [] }
        let samples = elements.map(\.samples)
        func isFree(_ index: Int) -> Bool { !blocked[index] && !elements[index].isCurve }
        // The run of `length` chords from `first` and how it stands, or `nil` where no circle
        // fits it.
        func judged(_ first: Int, _ length: Int) -> (RecoveredArc, Verdict)? {
            count?.fits += 1
            let range = first..<(first + length)
            guard case .feasible(let arc) = evaluate(elements, samples, range, grid, options)
            else { return nil }
            let verdict = verdict(
                arc, options, curveSweepDeg: nil, sigma: CoordinateNoise.floor,
                repeats: drawn?.repeats(in: range) ?? 0)
            return (arc, verdict)
        }
        // The short run from `first` in a stretch that ends before `bound`.
        func run(from first: Int, to bound: Int) -> RecoveredArc? {
            var candidate: RecoveredArc?
            search: for length in stride(
                from: min(bound - first, firstRun - 1), through: least, by: -1)
            {
                guard let (arc, verdict) = judged(first, length) else { continue }
                switch verdict {
                case .taken:
                    if !carriesOn(elements, arc) { candidate = arc }
                    break search
                case .tooShort: break search
                case .uneven: continue
                }
            }
            // An even run of the first run's chords is the first search's to judge. It is
            // asked last, since most chords start no short run at all.
            if candidate != nil, bound - first >= firstRun,
                let (_, verdict) = judged(first, firstRun), verdict != .uneven
            {
                return nil
            }
            return candidate
        }
        // Whether a run of more chords than `arc` has starts on one of its chords past the
        // first. Only a run of fewer chords than the most a short run has is asked.
        func givesWay(_ arc: RecoveredArc, to bound: Int) -> Bool {
            let length = arc.range.count
            guard length < firstRun - 1 else { return false }
            return ((arc.range.lowerBound + 1)..<arc.range.upperBound).contains { start in
                bound - start > length
                    && (run(from: start, to: bound).map { $0.range.count > length } ?? false)
            }
        }
        var found: [RecoveredArc] = []
        var first = 0
        while first < elements.count {
            guard isFree(first) else {
                first += 1
                continue
            }
            var bound = first + 1
            while bound < elements.count, isFree(bound) { bound += 1 }
            while bound - first >= least {
                if let arc = run(from: first, to: bound), !givesWay(arc, to: bound) {
                    found.append(arc)
                    first = arc.range.upperBound
                } else {
                    first += 1
                }
            }
            first = bound
        }
        if options.gridAbsorbEndChords && grid > 0 {
            found = absorbingEndChords(
                found, elements, samples, options, grid: grid, taken: blocked)
        }
        guard let drawn else { return found }
        // The points next to a run are its end vertices written again: those no arc took.
        var floor = 0
        return found.map { arc in
            var placed = arc
            let range = drawn.placed(arc.range)
            var lower = range.lowerBound
            var upper = range.upperBound
            while lower > floor, all[lower - 1].isPoint, !taken[lower - 1] { lower -= 1 }
            while upper < all.count, all[upper].isPoint, !taken[upper] { upper += 1 }
            floor = upper
            placed.range = lower..<upper
            return placed
        }
    }
}
