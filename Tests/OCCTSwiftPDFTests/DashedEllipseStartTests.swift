import Foundation
import SwiftDXF
import Testing

@testable import OCCTSwiftPDF

/// Where the run of a dashed ellipse begins when the strokes before it in the file carry on
/// into it: a dashed circle, a dashed line, a stray stroke.
///
/// The search takes a stroke into a run by the gap before it alone, so the dashes of an
/// ellipse join the run of whatever was drawn before it a matching gap away. The ellipse is
/// found by where its dashes come back to: the start of the dash one turn back.
@Suite("Where the run of a dashed ellipse begins")
struct DashedEllipseStartTests {
    typealias P = ArcShapes.P
    typealias Oval = DashedEllipseTests.Oval

    static func unit(_ degrees: Double) -> P {
        P(cos(degrees * .pi / 180), sin(degrees * .pi / 180))
    }

    static func length(_ p: P) -> Double { (p.x * p.x + p.y * p.y).squareRoot() }

    // MARK: After another shape

    @Test(
        "a dashed circle and then a dashed ellipse a gap from its end are a CIRCLE and an ELLIPSE",
        arguments: [200.0, 12, 9, 7, 5])
    func circleThenEllipse(gap: Double) throws {
        // The circle's last dash ends at 350 degrees; the ellipse starts `gap` points out
        // from there. The circle's own gaps are 7 points.
        let end = ArcShapes.point(DashedArcTests.centre, 40, 350)
        var oval = Oval()
        oval.centre = oval.centre + (end + Self.unit(350) * gap - oval.point(0))
        let content =
            DashedArcTests.circle
            + DashedEllipseTests.strokes(Array(repeating: 20, count: 12), gaps: [10], on: oval)
        let (found, drawing) = try DashedEllipseRunTests.ellipses(content)
        #expect(found.count == 1 && found.first?.strokes.count == 12)
        #expect(drawing.counts.ellipse == 1 && drawing.counts.circle == 1)
        #expect(drawing.entities.count == 2)
    }

    /// A dashed line of `count` dashes of 7 points, 7 apart, heading `heading` degrees, and
    /// then ``DashedEllipseTests/ellipse``, whose first dash starts 7 points on from the
    /// line's last.
    static func lineThenEllipse(_ count: Int, heading: Double) -> String {
        let u = unit(heading)
        let origin = Oval().point(0) - u * (Double(count) * 14)
        return DashedLineTests.strokes(
            Array(repeating: 7, count: count), gaps: [7], from: origin, angleDeg: heading)
            + DashedEllipseTests.ellipse
    }

    @Test(
        "dashes of a line and then a dashed ellipse a gap from its end are a LINE and an ELLIPSE",
        arguments: [3, 5, 12], [20.0, 65, 155, 200, 290])
    func lineThenEllipse(count: Int, heading: Double) throws {
        // The ellipse's first dash heads 110 degrees.
        let (found, drawing) = try DashedEllipseRunTests.ellipses(
            Self.lineThenEllipse(count, heading: heading))
        #expect(found.count == 1 && found.first?.strokes.count == 12)
        #expect(drawing.counts.ellipse == 1 && drawing.counts.line == 1)
        #expect(drawing.entities.count == 2)
    }

    @Test(
        "a dashed ellipse between the dashes of two lines, at a corner to the first, is found",
        arguments: [20.0, 170, 200, 290])
    func lineEllipseLine(heading: Double) throws {
        // The ellipse's first dash heads 129 degrees: each line is at a corner of more than
        // `EllipseDashRun.corner` to it.
        // The run goes on into the second line, so its end says nothing of the ellipse, and
        // from the first line's first dash the directions have not turned once round where
        // the first line turns towards the way the ellipse goes: it is the dash after the
        // corner that the ellipse's last dash comes back to.
        let end = Oval().point(350)
        let after = DashedLineTests.strokes(
            Array(repeating: 7, count: 5), gaps: [6], from: end + Self.unit(350) * 6,
            angleDeg: 350)
        let (found, drawing) = try DashedEllipseRunTests.ellipses(
            Self.lineThenEllipse(5, heading: heading) + after)
        #expect(found.count == 1 && found.first?.strokes.count == 12)
        #expect(drawing.counts.ellipse == 1 && drawing.counts.line == 2)
        #expect(drawing.entities.count == 3)
    }

    @Test("a line that runs straight into the first dash: the ellipse is found where the run ends")
    func tangentLineThenEllipse() throws {
        // The first dash heads 129 degrees, as the line does: no corner says where the
        // ellipse begins, and its last dash comes back to its first all the same.
        let (found, drawing) = try DashedEllipseRunTests.ellipses(
            Self.lineThenEllipse(5, heading: 129))
        #expect(found.count == 1 && found.first?.strokes.count == 12)
        #expect(drawing.counts.ellipse == 1 && drawing.counts.line == 1)
        // With dashes of another line after its last dash as well, nothing says where it
        // begins before the run has left it, and it is not found: the limit of the search.
        let end = Oval().point(350)
        let after = DashedLineTests.strokes(
            Array(repeating: 7, count: 5), gaps: [6], from: end + Self.unit(350) * 6,
            angleDeg: 350)
        let between = try DashedEllipseRunTests.ellipses(
            Self.lineThenEllipse(5, heading: 129) + after)
        #expect(between.found.isEmpty && between.1.counts.ellipse == 0)
        #expect(between.1.counts.arc == 0 && between.1.counts.circle == 0)
    }

    @Test("a line that leaves along the last dash: the ellipse ends where it had come round")
    func ellipseThenTangentLine() throws {
        // The last dash heads 74 degrees and the first 129. A line at 90 neither turns back
        // nor goes past the first dash's direction, so nothing leads away before the run
        // ends, and the run is asked where it had come round.
        let end = Oval().point(350)
        let line = DashedLineTests.strokes(
            Array(repeating: 7, count: 6), gaps: [6], from: end + Self.unit(90) * 6,
            angleDeg: 90)
        let (found, drawing) = try DashedEllipseRunTests.ellipses(
            DashedEllipseTests.ellipse + line)
        #expect(found.count == 1 && found.first?.strokes.count == 12)
        #expect(drawing.counts.ellipse == 1 && drawing.counts.line == 1)
        #expect(drawing.entities.count == 2)
    }

    @Test("a first dash drawn as two strokes that meet, after a stray stroke, is kept whole")
    func strayBeforeTwoStrokes() throws {
        let start = Oval().point(0)
        let stray = DashedEllipseRunTests.stroke(start + P(30, 0), start + P(20, 0))
        let content =
            stray + DashedEllipseTests.strokes([10], gaps: [0])
            + DashedEllipseTests.strokes([10], gaps: [0], from: 10)
            + DashedEllipseTests.strokes(Array(repeating: 20, count: 11), gaps: [10], from: 30)
        let plain = try FittedDrawingTests.page(content).fittedDrawing().drawing
        #expect(plain.entities.count == 14)
        let (found, drawing) = try DashedEllipseRunTests.ellipses(content)
        #expect(found.count == 1)
        #expect(found.first?.strokes.count == 13 && found.first?.dashes.count == 12)
        #expect(drawing.entities.count == 2 && drawing.counts.ellipse == 1)
    }

    // MARK: Coming round

    /// The length along an ellipse at each step of its parameter, worked out once.
    ///
    /// `Oval.parameter(_:pastDegrees:)` walks the curve for every dash, which over the
    /// ellipses of a sweep is most of a test run's time.
    struct Along {
        static let steps = 4000
        /// The length from parameter 0 to each step, the last the whole way round.
        let lengths: [Double]

        init(major: Double, minor: Double) {
            var lengths = [0.0]
            let step = 2 * Double.pi / Double(Self.steps)
            for index in 0..<Self.steps {
                let t = (Double(index) + 0.5) * step
                let speed =
                    (major * major * sin(t) * sin(t) + minor * minor * cos(t) * cos(t))
                    .squareRoot()
                lengths.append(lengths[index] + speed * step)
            }
            self.lengths = lengths
        }

        var perimeter: Double { lengths[Self.steps] }

        /// The parameter, in degrees, `length` along the curve past `degrees`.
        func parameter(_ length: Double, pastDegrees degrees: Double) -> Double {
            let place = degrees / 360 * Double(Self.steps)
            let turns = (place / Double(Self.steps)).rounded(.down)
            let within = place - turns * Double(Self.steps)
            let low = min(Int(within), Self.steps - 1)
            let here =
                turns * perimeter + lengths[low]
                + (lengths[low + 1] - lengths[low]) * (within - Double(low))
            let target = here + length
            let round = (target / perimeter).rounded(.down)
            let rest = target - round * perimeter
            var first = 0
            var last = Self.steps
            while last - first > 1 {
                let middle = (first + last) / 2
                if lengths[middle] <= rest { first = middle } else { last = middle }
            }
            let part = (rest - lengths[first]) / (lengths[first + 1] - lengths[first])
            return (round * Double(Self.steps) + Double(first) + part) * 360
                / Double(Self.steps)
        }
    }

    /// The strokes of `count` dashes round an ellipse of semi-axes `major` and `minor`.
    ///
    /// Each dash is `fill` of its share of the round, from `phase` degrees of the parameter:
    /// even in the parameter, or with `along` even along the curve. With `tail`, six dashes
    /// of a line follow, leading away from the ellipse a gap past its last dash, each the
    /// gap and 0.2 long.
    static func round(
        major: Double, minor: Double, count: Int, fill: Double, phase: Double,
        along: Along? = nil, tail: Bool
    ) -> [ArcDashStroke?] {
        let oval = Oval(major: major, minor: minor, turn: 0, centre: P(0, 0))
        var entities: [DXF.Entity] = []
        func add(_ points: [P]) {
            entities.append(
                .polyline(
                    vertices: points.map { DXF.PolyVertex(DXF.Point($0.x, $0.y)) },
                    closed: false, layer: "0", color: 7))
        }
        let share = (along?.perimeter ?? 360) / Double(count)
        var at = phase
        var gap = 0.0
        var end = oval.point(phase)
        for _ in 0..<count {
            let to = along?.parameter(share * fill, pastDegrees: at) ?? at + share * fill
            add((0...4).map { oval.point(at + (to - at) * Double($0) / 4) })
            let next =
                along?.parameter(share * (1 - fill), pastDegrees: to)
                ?? to + share * (1 - fill)
            end = oval.point(to)
            gap = Self.length(oval.point(next) - end)
            at = next
        }
        if tail {
            // Out from the centre through the end of the last dash, each dash long enough
            // to end out of reach of where the ellipse began.
            let out = end * (1 / Self.length(end))
            let dash = gap + 0.2
            for index in 0..<6 {
                let from = end + out * (gap + (gap + dash) * Double(index))
                add([from, from + out * dash])
            }
        }
        return entities.indices.map { ArcDashStroke(entities[$0], index: $0, width: 0.1) }
    }

    // One case at a time, and a part of the ellipses the rule was measured on (the
    // experiment page has the whole sweep): the cases together would hold every thread of the
    // test pool for some seconds each, and Dispatch's global queue shares those threads (the
    // font service tests put blocks on it, which start only when the pool lets go).
    @Test(
        "an ellipse is not ended half way round, however flat, small or coarsely dashed",
        .serialized, arguments: [20.0, 1], [false, true])
    func notEndedHalfWay(major: Double, byLength: Bool) {
        Self.sweep(major: major, byLength: byLength, least: 6)
    }

    @Test(
        "nor where the caller asks for four dashes, and half way round is within a gap",
        .serialized, arguments: [20.0, 1], [false, true])
    func notEndedHalfWayOfFour(major: Double, byLength: Bool) {
        Self.sweep(major: major, byLength: byLength, least: 4)
    }

    static func sweep(major: Double, byLength: Bool, least: Int) {
        // Every ellipse the search finds when it asks only where the strokes stop carrying
        // a run on, it finds when it also ends a run that has come round; and it finds it
        // with the dashes of a line after it, which only that rule can.
        var whole = 0
        for ratio in [0.25, 0.3, 0.4, 0.6, 0.9] {
            let along = byLength ? Along(major: major, minor: major * ratio) : nil
            for count in [6, 7, 10, 16, 25] where least == 6 || count <= 12 {
                for fill in [0.3, 0.8] {
                    for phase in [0.0, 17, 45] {
                        func strokes(tail: Bool) -> [ArcDashStroke?] {
                            Self.round(
                                major: major, minor: major * ratio, count: count, fill: fill,
                                phase: phase, along: along, tail: tail)
                        }
                        func runs(
                            _ strokes: [ArcDashStroke?], roundEnds: Bool
                        ) -> [EllipseDashRun] {
                            EllipseDashRun.search(
                                strokes, tolerance: 0.0466, options: .merged, least: least,
                                roundEnds: roundEnds
                            ).found
                        }
                        let bare = strokes(tail: false)
                        let plain = runs(bare, roundEnds: false)
                        guard plain.count == 1, plain[0].count == count else { continue }
                        whole += 1
                        let alone = runs(bare, roundEnds: true)
                        let followed = runs(strokes(tail: true), roundEnds: true)
                        let same = alone.count == 1 && alone[0].count == count
                        let kept = followed.contains { $0.first == 0 && $0.count == count }
                        if !same || !kept {
                            Issue.record(
                                "ratio \(ratio) count \(count) fill \(fill) phase \(phase): alone \(alone.map(\.count)) followed \(followed.map(\.count))"
                            )
                        }
                    }
                }
            }
        }
        // The dashes of the others are too few chords for their length, or too small.
        #expect(whole >= (least < 6 ? 10 : 50))
    }

    // MARK: Linear

    /// Circles of twelve dashes drawn one after the other through one point, to the left
    /// and to the right of it in turn; with `stray`, after one stroke at a corner to the
    /// first.
    static func eights(_ loops: Int, stray: Bool) -> [ArcDashStroke?] {
        var entities: [DXF.Entity] = []
        if stray {
            entities.append(
                .line(a: DXF.Point(-3, 8), b: DXF.Point(-1, 3), layer: "0", color: 7))
        }
        let each = 2 * Double.pi / 12
        for loop in 0..<loops {
            let side = loop % 2 == 0 ? 1.0 : -1.0
            for dash in 0..<12 {
                func point(_ angle: Double) -> DXF.Point {
                    DXF.Point(10 * sin(angle), side * 10 * (1 - cos(angle)))
                }
                let from = Double(dash) * each
                entities.append(
                    .line(a: point(from), b: point(from + each * 2 / 3), layer: "0", color: 7))
            }
        }
        return entities.indices.map { ArcDashStroke(entities[$0], index: $0, width: 0.1) }
    }

    @Test(
        "dashes that come back to one place time after time are fitted a fixed number of times",
        arguments: [false, true])
    func comingRoundIsLinear(stray: Bool) {
        // Each circle comes round and is no ellipse's. Asked each time about every dash
        // since the first, or since the corner after the stray stroke, twice the circles
        // would be four times the dashes fitted. The fits are counted, not timed: a search
        // that is not linear fails here and does not hang.
        let few = EllipseDashRun.search(
            Self.eights(40, stray: stray), tolerance: 0.02, options: .merged, least: 6)
        let many = EllipseDashRun.search(
            Self.eights(80, stray: stray), tolerance: 0.02, options: .merged, least: 6)
        #expect(few.found.isEmpty && many.found.isEmpty)
        #expect(few.fitted >= 40 * 12)
        #expect(many.fitted <= few.fitted * 5 / 2)
        #expect(many.fitted <= 12 * 80 * 12)
    }

    @Test("one ellipse of any number of dashes is fitted a fixed number of times")
    func oneRunIsLinear() {
        for count in [600, 6000] {
            let strokes = Self.round(
                major: 500, minor: 250, count: count, fill: 0.5, phase: 0, tail: true)
            let search = EllipseDashRun.search(
                strokes, tolerance: 0.02, options: .merged, least: 6)
            #expect(search.found.count == 1 && search.found.first?.count == count)
            #expect(search.fitted <= 4 * (count + 6))
        }
    }
}
