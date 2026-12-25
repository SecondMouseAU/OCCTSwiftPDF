// SubpathArcs.swift
// OCCTSwiftPDF
//
// The arcs of one subpath in the order that keeps a longer arc from a shorter one: the arcs of
// the first run's chords or more by the tolerances, then those the calibrated test takes among
// the chords left, and only then the runs of fewer chords.

import Foundation

/// What one subpath's runs are where an arc of chords may have fewer than
/// ``ArcRecovery/firstRun`` of them.
///
/// A run of seven chords that one circle fits within the grid's tolerance is as often the end
/// of a longer arc as it is a fillet of its own, and the longer arc may be one the tolerances
/// do not take and the calibrated test does
/// (``CurveClassifier/chordRuns(_:range:sigma:grid:_:shortBeside:)``), which is asked later,
/// of the chords the tolerances left. Were the seven taken first, the
/// test would be asked of what remains of the longer arc and find a shorter one of another
/// radius, or none (issue 78). So the search is made in the order of the read with
/// ``ArcRecovery/firstRun`` as the least: first that read's arcs, then what its test takes,
/// and the short runs in the chords neither took.
struct SubpathArcs: Sendable {
    /// What the calibrated test made of the runs of ``ArcRecovery/firstRun`` chords or more
    /// among the chords that the arcs of that many left.
    struct Tested: Sendable {
        /// The circles and arcs it takes, which no short run may take a chord of.
        ///
        /// They are placed when the test's turn comes, where an ellipse has not taken their
        /// chords.
        var circles: [CurveCircle] = []
        /// The runs one circle fits that it does not take: no shorter run on their chords is
        /// put to the test either.
        var refused: [Range<Int>] = []

        var isEmpty: Bool { circles.isEmpty && refused.isEmpty }
    }

    /// The runs the tolerances take, in order along the subpath.
    var arcs: [RecoveredArc]
    /// What the test was asked early, before the short runs were looked for; empty where an
    /// arc may have no fewer chords than ``ArcRecovery/firstRun``, since the test is then
    /// asked in its turn, as it always was.
    var tested = Tested()

    /// The runs of `elements`, as
    /// ``ArcRecovery/recover(_:_:curveSweepDeg:grid:sigma:count:maximumRun:drawn:)`` finds
    /// them but for the chords the test takes.
    static func find(
        _ elements: [ArcElement], _ options: PDF.ArcFitting, curveSweepDeg: Double?,
        grid: Double, sigma: Double
    ) -> SubpathArcs {
        guard options.minimumLineSegments < ArcRecovery.firstRun, options.chainCircles else {
            return SubpathArcs(
                arcs: ArcRecovery.recover(
                    elements, options, curveSweepDeg: curveSweepDeg, grid: grid, sigma: sigma))
        }
        var longer = options
        longer.minimumLineSegments = ArcRecovery.firstRun
        let long = ArcRecovery.recover(
            elements, longer, curveSweepDeg: curveSweepDeg, grid: grid, sigma: sigma)
        var owners = [Int32](repeating: -1, count: elements.count)
        for arc in long {
            for index in arc.range { owners[index] = 0 }
        }
        var taken = owners.map { $0 >= 0 }
        var tested = Tested()
        for run in CurveRuns.chords(elements, owners: owners, minimum: ArcRecovery.firstRun) {
            for found in CurveClassifier.chordRuns(
                elements, range: run.range, sigma: sigma, grid: grid, longer)
            {
                guard let circle = found.circle else {
                    tested.refused.append(found.arc.range)
                    continue
                }
                tested.circles.append(circle)
                for index in circle.arc.range { taken[index] = true }
            }
        }
        let short = ArcRecovery.shortRuns(elements, options, taken: taken, grid: grid)
        return SubpathArcs(
            arcs: (long + short).sorted { $0.range.lowerBound < $1.range.lowerBound },
            tested: tested)
    }
}
