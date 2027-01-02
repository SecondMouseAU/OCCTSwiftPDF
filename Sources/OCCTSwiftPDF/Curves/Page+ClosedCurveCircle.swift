// Page+ClosedCurveCircle.swift
// OCCTSwiftPDF
//
// A subpath of curves that closes on itself and that the tolerances cut into arcs is read as one
// circle where the whole of it is one.

import Foundation

extension PDF.Page {
    /// Takes a subpath of curves that closes on itself as one circle, where the tolerances
    /// took arcs of it that are no whole circle and the test takes the whole of it for one
    /// (``CurveClassifier/closedCurveCircle(_:sigma:grid:_:)``).
    ///
    /// The arcs are released, as a closed subpath of chords releases its own: they are pieces of
    /// the circle, each fitted to a few of its curves. The subpath is left as it was read where the
    /// tolerances took no arc of it (one that bowed under ``PDF/ArcFitting/minimumSagitta`` counts
    /// as taken), where an arc of it is also drawn in another subpath (the arc was joined across
    /// strokes), where an ellipse took it, and where it is a circle already.
    func planClosedCurveCircle(
        _ work: SubpathWork, _ options: PDF.ArcFitting, _ arcs: inout ArcPlan, _ plan: CurvePlan
    ) {
        guard plan.items[work.pathIndex][work.subpathIndex].isEmpty else { return }
        var inside: [Int32: Int] = [:]
        let owner = arcs.owner[work.pathIndex][work.subpathIndex]
        for index in owner.indices where owner[index] >= 0 && !work.elements[index].isPoint {
            inside[owner[index], default: 0] += 1
        }
        let flat = arcs.refusedAsFlat.contains(SIMD2(work.pathIndex, work.subpathIndex))
        guard !inside.isEmpty || flat,
            inside.allSatisfy({
                let placed = arcs.arcs[Int($0.key)]
                return placed.segments == $0.value && !placed.arc.isCircle
            }),
            let circle = CurveClassifier.closedCurveCircle(
                work.elements, sigma: work.sigma, grid: work.grid, options)
        else { return }
        arcs.release(arcs: Set(inside.keys), path: work.pathIndex, subpath: work.subpathIndex)
        place(circle, work, &arcs, closed: true)
    }
}
