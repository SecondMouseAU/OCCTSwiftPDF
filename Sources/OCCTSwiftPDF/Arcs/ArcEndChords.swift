// ArcEndChords.swift
// OCCTSwiftPDF
//
// Takes the chord a driver leaves at the end of a flattened arc into the arc.

import Foundation

extension ArcRecovery {
    /// `found`, where an arc held to the grid's tolerance takes in the chord next to either end
    /// when that chord is no longer than the arc's longest and the circle fitted again over the
    /// longer run is still one the run fits.
    ///
    /// A driver at device resolution cuts an arc into equal chords and ends it with whatever is
    /// left, which the step ratio rejects: the arc is taken without that chord and ends a chord
    /// early. Only a chord that no other arc took, that is a straight segment, that keeps the
    /// run going the same way round, that leaves the run short of a full circle, and that moves
    /// the radius by no more than the grid's step is taken. A chord `taken` marks is another
    /// arc's, though that arc is not among `found`. The step ratio is not asked again of the
    /// longer run, so the chord is listed in ``RecoveredArc/endChords``, for a join to leave it
    /// out of the ratio as well where the ratio of all its chords is over their limit.
    static func absorbingEndChords(
        _ found: [RecoveredArc], _ elements: [ArcElement], _ samples: [[SIMD2<Double>]],
        _ options: PDF.ArcFitting, grid: Double, taken: [Bool]? = nil
    ) -> [RecoveredArc] {
        var arcs = found
        func length(_ element: ArcElement) -> Double { distance(element.start, element.end) }
        for (index, arc) in found.enumerated() {
            let allowance = noise(grid: grid, radius: arc.circle.radius, curves: 0, options)
            guard arc.curves == 0, !arc.isCircle, allowance > 0 else { continue }
            var current = arc
            let longest = current.range.map { length(elements[$0]) }.max() ?? 0
            for atEnd in [true, false] {
                let next = atEnd ? current.range.upperBound : current.range.lowerBound - 1
                guard next >= 0, next < elements.count, case .line = elements[next],
                    length(elements[next]) <= longest, taken?[next] != true,
                    !arcs.contains(where: { $0.range.contains(next) })
                else { continue }
                let range =
                    atEnd
                    ? current.range.lowerBound..<(current.range.upperBound + 1)
                    : (current.range.lowerBound - 1)..<current.range.upperBound
                if case .feasible(let longer) = evaluate(elements, samples, range, grid, options),
                    !longer.isCircle, longer.sweep * current.sweep > 0,
                    abs(longer.circle.radius - current.circle.radius) <= allowance
                {
                    // The ratio was asked of the run as found, not of this chord.
                    var marked = longer
                    marked.endChords =
                        atEnd
                        ? current.endChords + [range.count - 1]
                        : [0] + current.endChords.map { $0 + 1 }
                    current = marked
                }
            }
            arcs[index] = current
        }
        return arcs
    }
}
