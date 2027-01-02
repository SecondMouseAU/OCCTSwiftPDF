import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// The fewest chords an arc of chords has (issue 65): seven by default, which is what a driver
/// at 300 to the inch cuts a quarter circle of seven of its steps into, and the arcs of eight
/// chords or more are found first, as they were when eight was the least.
@Suite("Least chords")
struct LeastChordsTests {
    typealias P = ArcShapes.P

    /// The grid a 300 dpi driver rounds to, in page units.
    static let step = 0.24

    /// The vertices of a quarter circle seven grid steps in radius as the driver cuts it, in
    /// steps from its first: seven chords, as the paired sheets have them.
    static let cut: [(Int, Int)] = [
        (0, 0), (-2, 0), (-3, -1), (-4, -1), (-6, -3), (-6, -4), (-7, -5), (-7, -7),
    ]

    /// The path of `vertices`, in grid steps, turned by `quarters` right angles: a stroke of
    /// its own.
    static func path(_ vertices: [(Int, Int)], quarters: Int = 0) -> String {
        var content = ""
        for (index, vertex) in vertices.enumerated() {
            var (x, y) = vertex
            for _ in 0..<quarters { (x, y) = (-y, x) }
            content += String(
                format: "%.2f %.2f %@ ", 300 + Double(x) * step, 300 + Double(y) * step,
                index == 0 ? "m" : "l")
        }
        return content + "S"
    }

    @Test("the default is seven chords")
    func leastByDefault() {
        #expect(PDF.ArcFitting().minimumLineSegments == 7)
    }

    @Test(
        "a quarter circle a driver cut into seven chords is an arc, in each quadrant",
        arguments: [0, 1, 2, 3])
    func sevenChords(quarters: Int) throws {
        let page = try FittedDrawingTests.page(Self.path(Self.cut, quarters: quarters))
        let fitted = page.fittedDrawing()
        #expect(RepeatedPointTests.kinds(fitted.drawing) == ["ARC"])
        let fit = try #require(fitted.fits.first)
        #expect(fit.segments == 7 && fit.input == .lines)
        #expect(abs(fit.sweepDeg - 90) < 1)
        // Seven steps of 0.24 units, in millimetres, as near as the grid leaves it.
        let radius = 7 * Self.step * 25.4 / 72
        #expect(abs(fit.radius - radius) < 0.03)
        // Where eight are asked for it is the polyline it was.
        var options = PDF.ArcFitting()
        options.minimumLineSegments = 8
        let before = page.fittedDrawing(options)
        #expect(RepeatedPointTests.kinds(before.drawing) == ["POLYLINE"])
        #expect(before.fits.isEmpty)
    }

    @Test("six chords are no arc")
    func sixChords() throws {
        // The same cut without its last chord.
        let page = try FittedDrawingTests.page(Self.path(Array(Self.cut.dropLast())))
        #expect(RepeatedPointTests.kinds(page.fittedDrawing().drawing) == ["POLYLINE"])
        let exact = ArcShapes.flattened(centre: P(200, 200), radius: 20, sweep: 90, segments: 6)
        #expect(ArcRecovery.recover(exact, PDF.ArcFitting()).isEmpty)
    }

    @Test("seven exact chords of a quarter circle are an arc, alone and before a straight run")
    func exactChords() {
        let chords = ArcShapes.flattened(centre: P(200, 200), radius: 20, sweep: 90, segments: 7)
        let alone = ArcRecovery.recover(chords, PDF.ArcFitting())
        #expect(alone.count == 1 && alone.first?.lines == 7)
        // The eighth segment is no chord of it: the first run of eight does not fit, and the
        // seven before it do.
        let end = chords[6].end
        let tail: [ArcElement] = [
            .line(end, P(end.x - 30, end.y)), .line(P(end.x - 30, end.y), P(end.x - 60, end.y)),
        ]
        let found = ArcRecovery.recover(chords + tail, PDF.ArcFitting())
        #expect(found.count == 1 && found.first?.range == 0..<7)
    }

    @Test(
        "a flattened circle of forty chords is found whatever the least is: the first search is of eight",
        arguments: [8, 7, 6, 5])
    func firstRun(least: Int) throws {
        // Ten grid steps in radius: its first seven chords fit a circle under ten steps, which
        // the grid's tolerance does not reach, and a run that does not fit is taken not to fit
        // at any greater length. So the first run tried is of eight, as before.
        var options = PDF.ArcFitting()
        options.minimumLineSegments = least
        for doubled in [false, true] {
            let page = try FittedDrawingTests.page(RepeatedPointTests.gridCircle(doubled: doubled))
            let fitted = page.fittedDrawing(options)
            #expect(RepeatedPointTests.kinds(fitted.drawing) == ["CIRCLE"])
            #expect(fitted.fits.first?.segments == 40)
        }
        #expect(ArcRecovery.firstRun == 8)
    }

    /// The vertices of a half circle ten grid steps in radius as the driver cuts it, in steps
    /// from its first: thirteen chords, as the paired sheets have them.
    static let half: [(Int, Int)] = [
        (0, 0), (0, 2), (-1, 3), (-1, 4), (-5, 8), (-6, 8), (-7, 9), (-13, 9), (-14, 8), (-15, 8),
        (-19, 4), (-19, 3), (-20, 2), (-20, -2),
    ]

    @Test("seven chords that fit do not stand where a longer arc starts on one of them")
    func longerArc() throws {
        // The first eight chords do not fit one circle and the first seven do, as a circle of
        // another radius. From the next chords on the whole half circle is found, as it was
        // when eight was the least: that is the arc, since the arcs of eight chords or more
        // are found before a run of seven is looked for (`LongerArcTests`).
        let page = try FittedDrawingTests.page(Self.path(Self.half))
        let fitted = page.fittedDrawing()
        #expect(fitted.fits.count == 1)
        let fit = try #require(fitted.fits.first)
        var options = PDF.ArcFitting()
        options.minimumLineSegments = 8
        let before = try #require(page.fittedDrawing(options).fits.first)
        #expect(fit.segments == before.segments && fit.radius == before.radius)
        #expect(fit.segments >= 12)
        #expect(abs(fit.radius - 10 * Self.step * 25.4 / 72) < 0.03)
    }
}
