import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A circle a driver drew as two strokes of chords, each a half, at its device resolution: the
/// halves are joined though each took in an end chord the step ratio was not asked of (issue 88).
@Suite("Half circles of chords joined across strokes")
struct HalfCircleJoinTests {
    typealias P = ArcShapes.P

    /// The grid of 600 to the inch, in points and in millimetres on the paper.
    static let stepPoints = 0.12
    static let step = stepPoints * 25.4 / 72

    /// The vertices of the first stroke of `mn60-1.pdf` `p1:op12677`, in steps of the grid from
    /// the circle's centre: 29 chords over 182.8 degrees at 22.6 steps, from the right round
    /// the top to the left, starting and ending 1.5 steps under the centre.
    static let upper: [(Double, Double)] = [
        (22.5, -1.5), (22.5, 3.5), (21.5, 4.5), (21.5, 6.5), (20.5, 7.5), (20.5, 9.5),
        (18.5, 11.5), (18.5, 12.5), (13.5, 17.5), (12.5, 17.5), (10.5, 19.5), (8.5, 19.5),
        (7.5, 20.5), (5.5, 20.5), (4.5, 21.5), (-4.5, 21.5), (-5.5, 20.5), (-7.5, 20.5),
        (-8.5, 19.5), (-10.5, 19.5), (-12.5, 17.5), (-13.5, 17.5), (-18.5, 12.5), (-18.5, 11.5),
        (-20.5, 9.5), (-20.5, 7.5), (-21.5, 6.5), (-21.5, 4.5), (-22.5, 3.5), (-22.5, -1.5),
    ]

    /// The second stroke, `p1:op12708`: 29 chords over 177.7 degrees, from the left round the
    /// bottom to the right, which is the first turned about the centre but for its end chords.
    static let lower: [(Double, Double)] =
        [(-22.5, -1.5)] + upper.dropFirst().dropLast().map { (-$0.0, -$0.1 - 2) } + [(22.5, -1.5)]

    /// The centre the strokes are drawn about, in page units: a whole number of steps.
    static let centre = P(1600 * stepPoints, 1400 * stepPoints)

    /// `vertices` as chords, in page units where `unit` is the step in points and in
    /// millimetres where it is the step in millimetres.
    static func chords(_ vertices: [(Double, Double)], unit: Double, about centre: P = P(0, 0))
        -> [ArcElement]
    {
        let points = vertices.map { P(centre.x + $0.0 * unit, centre.y + $0.1 * unit) }
        return (1..<points.count).map { .line(points[$0 - 1], points[$0]) }
    }

    /// The arcs of the two strokes, in millimetres on the paper.
    static func halves(_ options: PDF.ArcFitting = PDF.ArcFitting()) -> [RecoveredArc] {
        [upper, lower].flatMap {
            ArcRecovery.recover(chords($0, unit: step), options, grid: step)
        }
    }

    @Test("each half is found a chord short for its step ratio, and takes the chord in")
    func eachHalf() throws {
        // This is how the halves were read before the join was changed too, but for the marks:
        // it holds the fixture to the cause of the issue (a half that stands over the limit of
        // its 29 chords), which the tests of the join below rest on, and fails if the search
        // or the taking in of an end chord comes to read these strokes another way.
        var plain = PDF.ArcFitting()
        plain.gridAbsorbEndChords = false
        let short = Self.halves(plain)
        #expect(short.map(\.range) == [0..<28, 0..<28])
        let halves = Self.halves()
        #expect(halves.map(\.range) == [0..<29, 0..<29])
        #expect(halves.map(\.endChords) == [[28], [28]])
        for (half, found) in zip(halves, short) {
            // The steps run from 2.1 to 22.7 degrees, as a driver's runs of pixels do.
            #expect(abs(half.stepRatio - 10.92) < 0.01)
            // The limit falls as the chords grow, and the end chord is a long one: the 28 are
            // under theirs and the 29 are over.
            let limit = ArcRecovery.stepRatioLimit(
                grid: Self.step, radius: half.circle.radius, lines: half.lines,
                sweep: half.sweep, PDF.ArcFitting())
            let before = ArcRecovery.stepRatioLimit(
                grid: Self.step, radius: found.circle.radius, lines: found.lines,
                sweep: found.sweep, PDF.ArcFitting())
            #expect(found.stepRatio <= before && half.stepRatio > limit)
        }
    }

    @Test("the two halves are joined into one circle")
    func joined() throws {
        let options = PDF.ArcFitting()
        let halves = Self.halves()
        #expect(halves.count == 2)
        let joined = try #require(ArcJoining.join(halves, keys: ["", ""], options).first)
        #expect(joined.arc.isCircle && joined.arc.lines == 58)
        #expect(abs(joined.arc.circle.radius - 22.6 * Self.step) < 0.5 * Self.step)
        // The chords the halves took in are inside the circle now, and still marked.
        #expect(joined.arc.endChords == [28, 57])
        // The step ratio is over the limit of all 58 chords, which is what refused the join.
        let whole = ArcRecovery.stepRatioLimit(
            grid: Self.step, radius: joined.arc.circle.radius, lines: 58,
            sweep: joined.arc.sweep, options)
        #expect(joined.arc.stepRatio > whole)
    }

    @Test("the chords the ratio was asked of in the halves are still held to it in the join")
    func ratioStillAsked() {
        let options = PDF.ArcFitting()
        // Both of these were refused before the change as well. They guard against a join
        // that stops asking the step ratio, or asks it of fewer chords than those the members
        // did not take in at an end: either would let these two through.
        // Halves that say they took no chord in are held to the limit of all their chords.
        var unmarked = Self.halves()
        #expect(unmarked.count == 2)
        for index in unmarked.indices { unmarked[index].endChords = [] }
        #expect(ArcJoining.join(unmarked, keys: ["", ""], options).isEmpty)
        // Marked at the other end of each, a chord of 3 degrees where the one taken in has
        // 10 or 12.6: the chords left to ask are fewer and longer, and are over their limit.
        var wrong = Self.halves()
        for index in wrong.indices { wrong[index].endChords = [1] }
        #expect(ArcJoining.join(wrong, keys: ["", ""], options).isEmpty)
    }

    @Test("a half drawn the other way round is joined as well")
    func drawnClockwise() throws {
        let options = PDF.ArcFitting()
        let lower = ArcRecovery.recover(
            Self.chords(Self.lower.reversed(), unit: Self.step), options, grid: Self.step)
        let upper = ArcRecovery.recover(
            Self.chords(Self.upper, unit: Self.step), options, grid: Self.step)
        let clockwise = try #require(lower.first)
        #expect(clockwise.sweep < 0 && clockwise.endChords == [28])
        let joined = try #require(ArcJoining.join(upper + lower, keys: ["", ""], options).first)
        #expect(joined.arc.isCircle)
        // The chord taken in at the end of the clockwise stroke is the first of it going
        // counterclockwise.
        #expect(joined.arc.endChords == [28, 29])
    }

    @Test("two strokes of a page that each draw half a circle are one circle")
    func onThePage() throws {
        let strokes = [Self.upper, Self.lower].map {
            FittedDrawingTests.operators(
                Self.chords($0, unit: Self.stepPoints, about: Self.centre))
        }
        let page = try FittedDrawingTests.page("0.24 w \(strokes[0]) S \(strokes[1]) S")
        let fitted = page.fittedDrawing()
        let fit = try #require(fitted.fits.first)
        #expect(fitted.fits.count == 1 && fit.shape == .circle && fit.input == .lines)
        #expect(fit.sources.count == 2 && fit.decidedBy == .gates)
        #expect(abs(fit.radius - 22.6 * Self.step) < 0.5 * Self.step)
        #expect(abs(fit.gridStep - Self.step) < 1e-9)
        #expect(fitted.drawing.counts.circle == 1 && fitted.drawing.counts.arc == 0)
        #expect(fitted.linesReplaced == 58)
        // With the end chords left out of the halves, the halves do not meet and stay arcs.
        var plain = PDF.ArcFitting()
        plain.gridAbsorbEndChords = false
        let apart = page.fittedDrawing(plain)
        #expect(apart.drawing.counts.circle == 0 && apart.drawing.counts.arc == 2)
        #expect(apart.fits.map(\.shape) == [.arc, .arc] && apart.linesReplaced == 56)
    }
}
