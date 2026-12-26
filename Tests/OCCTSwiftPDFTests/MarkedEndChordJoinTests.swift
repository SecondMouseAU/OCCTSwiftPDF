import Foundation
import Testing

@testable import OCCTSwiftPDF

/// What a join asks of chords its members took in at an end (`RecoveredArc.endChords`): runs
/// built by hand on a circle of 30 grid steps, every step chosen, so that each test has the
/// step ratio and its two limits where it wants them.
@Suite("Joins of arcs with chords taken in at an end")
struct MarkedEndChordJoinTests {
    typealias P = ArcShapes.P

    /// The grid of 600 to the inch, in millimetres on the paper, and a circle of 30 steps.
    static let step = 0.12 * 25.4 / 72
    static let radius = 30 * step
    static let centre = P(100, 80)
    static let options = PDF.ArcFitting()

    /// The step, in degrees, of a chord `steps` grid steps long on the circle.
    static func degrees(ofChord steps: Double) -> Double {
        2 * asin(steps * step / (2 * radius)) * 180 / .pi
    }

    /// `count` steps that average what a chord of 2.5 grid steps subtends, of which one is
    /// `least` degrees and one `most`, in the middle of the others, which are equal.
    static func asked(_ count: Int, least: Double, most: Double) -> [Double] {
        let other = (Double(count) * degrees(ofChord: 2.5) - least - most) / Double(count - 2)
        var steps = [Double](repeating: other, count: count - 2)
        steps.insert(contentsOf: [least, most], at: count / 2 - 1)
        return steps
    }

    /// A run of chords from `start` degrees with `steps` between its vertices, which lie on the
    /// circle exactly, and `marked` as the chords it took in, both counted counterclockwise.
    ///
    /// The run is on the grid as far as its tolerance and its limit go. Drawn `clockwise` it
    /// has the same vertices from the other end, and its marks counted from there.
    static func run(
        from start: Double, steps: [Double], marked: [Int] = [], clockwise: Bool = false
    ) throws -> RecoveredArc {
        var angles = [start]
        for step in steps { angles.append(angles[angles.count - 1] + step) }
        var points = angles.map { ArcShapes.point(centre, radius, $0) }
        if clockwise { points.reverse() }
        let elements: [ArcElement] = (1..<points.count).map { .line(points[$0 - 1], points[$0]) }
        let evaluation = ArcRecovery.evaluate(
            elements, elements.map(\.samples), 0..<elements.count, step, options)
        guard case .feasible(var arc) = evaluation else {
            throw Failure(reason: "the run is not one a circle fits")
        }
        #expect((arc.sweep < 0) == clockwise)
        arc.endChords = marked.map { clockwise ? steps.count - 1 - $0 : $0 }.sorted()
        return arc
    }

    struct Failure: Error {
        var reason: String
    }

    /// The limit on the step ratio of `lines` chords that sweep `sweep` degrees.
    static func limit(lines: Int, sweep: Double) -> Double {
        ArcRecovery.stepRatioLimit(
            grid: step, radius: radius, lines: lines, sweep: sweep * .pi / 180, options)
    }

    static func joins(_ arcs: [RecoveredArc]) -> [ArcJoining.Joined] {
        ArcJoining.join(arcs, keys: arcs.map { _ in "" }, options)
    }

    @Test("a join that all the chords pass is made, though the chords asked alone would not pass")
    func neverFewerJoins() throws {
        // Two runs of 28 chords that average 2.5 grid steps, from 1.5 to 13.65 degrees (a
        // ratio of 9.1), each with a chord of 2.1 steps taken in at its end. The chord is
        // shorter than the average and neither the least nor the most, so leaving it out
        // keeps the ratio and lowers the limit: 9.24 for the 58 and 9.01 for the 56.
        let steps = Self.asked(28, least: 1.5, most: 13.65) + [Self.degrees(ofChord: 2.1)]
        let sweep = steps.reduce(0, +)
        let whole = Self.limit(lines: 58, sweep: 2 * sweep)
        let fewer = Self.limit(lines: 56, sweep: 2 * (sweep - Self.degrees(ofChord: 2.1)))
        #expect(fewer < 9.1 && 9.1 < whole, "\(fewer) \(whole)")
        let first = try Self.run(from: 0, steps: steps, marked: [28])
        let second = try Self.run(from: sweep, steps: steps, marked: [28])
        // What the reader did before it marked a chord: the ratio of all against their limit.
        var unmarked = [first, second]
        for index in unmarked.indices { unmarked[index].endChords = [] }
        #expect(Self.joins(unmarked).count == 1)
        // Marking the chords takes no join away.
        let joined = try #require(Self.joins([first, second]).first)
        #expect(joined.arc.lines == 58 && joined.arc.endChords == [28, 57])
        #expect(abs(joined.arc.stepRatio - 9.1) < 0.01)
    }

    @Test("a chord taken in that is the least or the most of the steps is left out of the ratio")
    func markedExtreme() throws {
        // 28 chords from 2 to 16 degrees, a ratio of 8 under their limit of 9.0, and a chord
        // taken in at the end that is the least step of the run (1 degree, a ratio of 16)
        // or the most (22 degrees, a ratio of 11). All the chords are over their limit either
        // way, so the join is made only if the chord is left out of the least and the most.
        for (odd, ratio) in [(1.0, 16.0), (22.0, 11.0)] {
            let steps = Self.asked(28, least: 2, most: 16) + [odd]
            let sweep = steps.reduce(0, +)
            #expect(ratio > Self.limit(lines: 58, sweep: 2 * sweep), "\(odd)")
            #expect(8 < Self.limit(lines: 56, sweep: 2 * (sweep - odd)), "\(odd)")
            let first = try Self.run(from: 0, steps: steps, marked: [28])
            let second = try Self.run(from: sweep, steps: steps, marked: [28])
            let joined = try #require(Self.joins([first, second]).first, "\(odd)")
            #expect(joined.arc.endChords == [28, 57])
            // The ratio the arc carries is that of all its chords.
            #expect(abs(joined.arc.stepRatio - ratio) < 0.01, "\(odd)")
            // Unmarked, the same chords are too unlike.
            var unmarked = [first, second]
            for index in unmarked.indices { unmarked[index].endChords = [] }
            #expect(Self.joins(unmarked).isEmpty, "\(odd)")
            // Marked in the first run alone, the other odd chord is still asked.
            #expect(Self.joins([first, unmarked[1]]).isEmpty, "\(odd)")
        }
    }

    /// Three runs that meet end to start, of 14 chords from 2 to 16 degrees and odd chords of
    /// 1 degree: the first has one at its end, the second, drawn clockwise, one at the end
    /// that comes first going counterclockwise, and the third one at each end.
    static func three() throws -> [RecoveredArc] {
        let asked = Self.asked(14, least: 2, most: 16)
        let lengths = [asked + [1], [1] + asked, [1] + asked + [1]]
        let marks = [[14], [0], [0, 15]]
        var start = 0.0
        var runs: [RecoveredArc] = []
        for (index, steps) in lengths.enumerated() {
            runs.append(
                try run(from: start, steps: steps, marked: marks[index], clockwise: index == 1))
            start += steps.reduce(0, +)
        }
        return runs
    }

    @Test("three runs are joined, each mark at its place among the steps of the whole")
    func threeMembers() throws {
        let runs = try Self.three()
        // The clockwise run has its mark at the far end of its own steps.
        #expect(runs.map(\.endChords) == [[14], [14], [0, 15]])
        let joined = try #require(Self.joins(runs).first)
        #expect(joined.members == [0, 1, 2] && joined.arc.lines == 46)
        // 15 steps, then 15, then 16: the marks are steps 14, 15 + 0, 30 + 0 and 30 + 15.
        #expect(joined.arc.endChords == [14, 15, 30, 45])
        #expect(abs(joined.arc.stepRatio - 16) < 0.01)
        // The marks are what lets it through, and one mark at the wrong place refuses it.
        var unmarked = runs
        for index in unmarked.indices { unmarked[index].endChords = [] }
        #expect(Self.joins(unmarked).isEmpty)
        var wrong = runs
        wrong[1].endChords = [0]
        #expect(Self.joins(wrong).isEmpty)
    }

    @Test("a join of two runs is joined to a third, and keeps the marks of all three")
    func joinOfJoins() throws {
        let runs = try Self.three()
        let pair = try #require(Self.joins(Array(runs.prefix(2))).first)
        #expect(pair.arc.endChords == [14, 15] && pair.arc.lines == 30)
        let whole = try #require(Self.joins([pair.arc, runs[2]]).first)
        #expect(whole.arc.endChords == [14, 15, 30, 45] && whole.arc.lines == 46)
        // The same arc as the three joined at once.
        let atOnce = try #require(Self.joins(runs).first)
        #expect(abs(whole.arc.sweep - atOnce.arc.sweep) < 1e-9)
        #expect(abs(whole.arc.circle.radius - atOnce.arc.circle.radius) < 1e-9)
        // A pair that lost its marks is not joined to the third: its odd chords are asked.
        var bare = pair.arc
        bare.endChords = []
        #expect(Self.joins([bare, runs[2]]).isEmpty)
    }
}
