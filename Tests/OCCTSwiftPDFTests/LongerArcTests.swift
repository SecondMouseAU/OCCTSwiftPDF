import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A run of seven chords does not stand where a longer arc over some of its chords is accepted
/// when eight are the least (issue 78): the arcs of eight chords or more are found first, by
/// the tolerances and then by the calibrated test, and a shorter run only in the chords left.
@Suite("Longer arc first")
struct LongerArcTests {
    typealias P = ArcShapes.P

    /// Strokes of the paired sheets, in steps of the 300 dpi grid from their first vertex,
    /// which the driver wrote twice: small arcs and circles some ten steps in radius.
    enum Shape: String, CaseIterable, CustomTestStringConvertible {
        /// Ten chords of 114 degrees: the test takes all ten, and the first seven fit a
        /// circle a fifth larger within the grid's tolerance.
        case ten
        /// Fourteen chords of 189 degrees, of which the fourth to the tenth fit so.
        case fourteen
        /// A circle of thirty chords that is read as three arcs, the first by the test.
        case circle
        /// A circle of twenty-nine, where an arc the tolerances take from the fifteenth
        /// chord on was displaced by one found from the eighth.
        case displaced

        var testDescription: String { rawValue }

        var vertices: [(Int, Int)] {
            switch self {
            case .ten:
                [
                    (0, 0), (0, 0), (0, 2), (0, 4), (-1, 6), (-2, 7), (-3, 9), (-4, 10), (-6, 11),
                    (-8, 11), (-10, 11), (-11, 11),
                ]
            case .fourteen:
                [
                    (0, 0), (0, 0), (0, -2), (1, -4), (2, -6), (4, -7), (5, -8), (7, -8), (9, -8),
                    (11, -8), (13, -7), (15, -6), (16, -4), (16, -2), (17, 0), (16, 1),
                ]
            case .circle:
                [
                    (0, 0), (0, 0), (-1, 2), (-1, 4), (-2, 6), (-4, 7), (-5, 8), (-7, 9), (-9, 10),
                    (-11, 9), (-13, 9), (-15, 8), (-16, 7), (-18, 5), (-19, 4), (-19, 2), (-19, 0),
                    (-19, -2), (-18, -4), (-17, -6), (-16, -7), (-14, -8), (-12, -9), (-10, -9),
                    (-8, -9), (-6, -9), (-5, -8), (-3, -7), (-2, -5), (-1, -3), (-1, -1), (0, 0),
                ]
            case .displaced:
                [
                    (0, 0), (0, 0), (0, 2), (-1, 4), (-2, 6), (-3, 8), (-5, 9), (-7, 9), (-9, 10),
                    (-11, 10), (-13, 9), (-14, 8), (-16, 7), (-17, 5), (-18, 4), (-19, 2),
                    (-19, 0), (-18, -2), (-17, -4), (-16, -6), (-15, -7), (-13, -8), (-11, -9),
                    (-9, -9), (-7, -9), (-5, -8), (-4, -7), (-2, -5), (-1, -4), (0, -2), (0, 0),
                    (0, 0),
                ]
            }
        }
    }

    /// What a fit is, to compare two reads by.
    struct Arc: Equatable, CustomStringConvertible {
        var segments: Int
        var radius: Double
        var sweepDeg: Double

        var description: String {
            String(format: "%d chords, %.4f mm, %.1f degrees", segments, radius, sweepDeg)
        }
    }

    static func arcs(_ page: PDF.Page, least: Int? = nil) -> [Arc] {
        var options = PDF.ArcFitting()
        if let least { options.minimumLineSegments = least }
        return page.fittedDrawing(options).fits.map {
            Arc(segments: $0.segments, radius: $0.radius, sweepDeg: $0.sweepDeg)
        }
    }

    @Test(
        "every arc of the read with eight as the least is an arc by default",
        arguments: Shape.allCases)
    func kept(shape: Shape) throws {
        let page = try FittedDrawingTests.page(LeastChordsTests.path(shape.vertices))
        let atEight = Self.arcs(page, least: 8)
        let byDefault = Self.arcs(page)
        #expect(!atEight.isEmpty)
        for arc in atEight {
            #expect(byDefault.contains(arc), "\(arc) is not among \(byDefault)")
        }
    }

    @Test("ten chords the test takes are not cut to the seven the grid's tolerance lets through")
    func tenChords() throws {
        let page = try FittedDrawingTests.page(LeastChordsTests.path(Shape.ten.vertices))
        let fitted = page.fittedDrawing()
        #expect(fitted.fits.count == 1)
        let fit = try #require(fitted.fits.first)
        #expect(fit.segments == 10)
        #expect(abs(fit.sweepDeg - 114) < 1)
        // Its first seven chords alone are an arc, of another radius: what stood before.
        let seven = try FittedDrawingTests.page(
            LeastChordsTests.path(Array(Shape.ten.vertices.prefix(9)))
        ).fittedDrawing()
        let short = try #require(seven.fits.first)
        #expect(short.segments == 7)
        #expect(short.radius > fit.radius * 1.15)
    }

    @Test("a run of seven chords is still an arc in the chords the longer arcs left")
    func sevenBeside() throws {
        // The ten chords, a long line away from them, and the quarter circle of seven chords
        // a driver cuts, in one stroke.
        var vertices = Shape.ten.vertices
        vertices.append((-200, 11))
        vertices += LeastChordsTests.cut.map { ($0.0 - 200, $0.1 + 11) }.dropFirst()
        let page = try FittedDrawingTests.page(LeastChordsTests.path(vertices))
        let atEight = Self.arcs(page, least: 8)
        let byDefault = Self.arcs(page)
        #expect(atEight.map(\.segments) == [10])
        #expect(byDefault.map(\.segments) == [10, 7])
        #expect(byDefault.first == atEight.first)
    }

    /// A fit and an ellipse as sentences, to compare two reads by.
    static func found(_ page: PDF.Page, least: Int? = nil) -> [String] {
        var options = PDF.ArcFitting()
        if let least { options.minimumLineSegments = least }
        let fitted = page.fittedDrawing(options)
        return fitted.fits.map {
            String(
                format: "%@ of %d, %.4f mm, %.2f to %.2f by %@", $0.shape.rawValue, $0.segments,
                $0.radius, $0.startDeg, $0.endDeg, "\($0.decidedBy)")
        }
            + fitted.ellipses.map {
                String(format: "ellipse %.3f by %.3f mm", $0.semiMajor, $0.semiMinor)
            }
    }

    @Test("an arc the test takes beside an ellipse of chords is whole, as with eight")
    func besideEllipse() throws {
        // Half an ellipse of 48 chords, a corner, and an arc of ten chords eight steps in
        // radius, in one stroke. The ellipse is found after the arcs: asked before it, the
        // test was given the ellipse's chords too, started a run in them, and was left nine
        // of the ten.
        var vertices: [(Int, Int)] = (0...48).map {
            let t = Double($0) * .pi / 48
            return (Int((120 * cos(t)).rounded()) + 120, Int((60 * sin(t)).rounded()))
        }
        vertices += [
            (-2, 0), (-3, 0), (-5, 0), (-6, 1), (-8, 2), (-9, 3), (-10, 5), (-10, 6), (-10, 8),
            (-10, 10),
        ]
        let page = try FittedDrawingTests.page(LeastChordsTests.path(vertices))
        let atEight = Self.found(page, least: 8)
        #expect(atEight.count == 2)
        #expect(atEight.contains { $0.hasPrefix("arc of 10") && $0.hasSuffix("test") })
        #expect(atEight.contains { $0.hasPrefix("ellipse") })
        #expect(Self.found(page) == atEight)
    }

    @Test("an arc the test takes of chords a run with a curve gave up is whole, as with eight")
    func chordsGivenUp() throws {
        // A curve of some forty degrees and the ten chords, in one stroke. The tolerances
        // take the curve with the first chords as one run, which sweeps too little and gives
        // its chords up; the test is asked after that, of all ten. Asked before, it had the
        // chords the run left, and took nine.
        let step = LeastChordsTests.step
        func point(_ x: Int, _ y: Int) -> String {
            String(format: "%.2f %.2f", 300 + Double(x) * step, 300 + Double(y) * step)
        }
        var content = "\(point(-1, -4)) m \(point(0, -3)) \(point(0, -1)) \(point(0, 0)) c "
        for vertex in Shape.ten.vertices.dropFirst(2) {
            content += "\(point(vertex.0, vertex.1)) l "
        }
        let page = try FittedDrawingTests.page(content + "S")
        let atEight = Self.found(page, least: 8)
        #expect(atEight.contains { $0.hasPrefix("arc of 10") && $0.hasSuffix("test") })
        #expect(Self.found(page) == atEight)
    }

    @Test("a short run that carries a longer arc on in another stroke is joined to it")
    func joinedToLonger() throws {
        // Ten chords of 100 degrees, and seven of 70 that carry the circle on, as two
        // strokes: the one way an arc of the read with eight is another arc by default, and
        // then a longer one on its circle.
        let centre = FittedDrawingTests.centre
        let ten = ArcShapes.flattened(centre: centre, radius: 30, from: 0, sweep: 100, segments: 10)
        let seven = ArcShapes.flattened(
            centre: centre, radius: 30, from: 100, sweep: 70, segments: 7)
        let page = try FittedDrawingTests.page(
            FittedDrawingTests.operators(ten) + " S " + FittedDrawingTests.operators(seven) + " S")
        var eight = PDF.ArcFitting()
        eight.minimumLineSegments = 8
        let atEight = page.fittedDrawing(eight).fits
        let byDefault = page.fittedDrawing().fits
        #expect(atEight.count == 1 && byDefault.count == 1)
        if let long = atEight.first, let whole = byDefault.first {
            #expect(long.segments == 10 && abs(long.sweepDeg - 100) < 0.01)
            #expect(whole.segments == 17 && abs(whole.sweepDeg - 170) < 0.01)
            #expect(whole.sources.count == 2)
            #expect(abs(whole.radius - long.radius) < 1e-6)
            #expect(abs(whole.startDeg - long.startDeg) < 0.01)
            #expect(hypot(whole.center.x - long.center.x, whole.center.y - long.center.y) < 1e-6)
        }
    }

    @Test("short runs that meet on one circle are joined with one another")
    func shortRunsJoined() throws {
        // A circle as four strokes of seven chords each.
        let centre = FittedDrawingTests.centre
        let content = (0..<4).map {
            FittedDrawingTests.operators(
                ArcShapes.flattened(
                    centre: centre, radius: 30, from: Double($0) * 90, sweep: 90, segments: 7))
                + " S"
        }.joined(separator: " ")
        let page = try FittedDrawingTests.page(content)
        #expect(Self.found(page, least: 8).isEmpty)
        let fits = page.fittedDrawing().fits
        #expect(fits.count == 1)
        #expect(fits.first?.shape == .circle && fits.first?.segments == 28)
    }

    @Test("two short runs are joined though the arc before them cannot be joined with both")
    func shortRunsJoinedFirst() throws {
        // Three strokes on one circle: ten chords of 10 degrees each, then seven of 16 and
        // seven more of 16. No arc is all three, whose chords are too unlike, so with the ten
        // in one join neither short run was joined to anything. They are joined with one
        // another first, and are one arc beside the ten.
        let centre = FittedDrawingTests.centre
        func stroke(from start: Double, step: Double, chords: Int) -> String {
            FittedDrawingTests.operators(
                ArcShapes.flattened(
                    centre: centre, radius: 30, from: start, sweep: step * Double(chords),
                    segments: chords)) + " S"
        }
        let ten = stroke(from: 0, step: 10, chords: 10)
        let first = stroke(from: 100, step: 16, chords: 7)
        let second = stroke(from: 212, step: 16, chords: 7)
        let page = try FittedDrawingTests.page([ten, first, second].joined(separator: " "))
        var eight = PDF.ArcFitting()
        eight.minimumLineSegments = 8
        #expect(page.fittedDrawing(eight).fits.map(\.segments) == [10])
        #expect(page.fittedDrawing().fits.map(\.segments).sorted() == [10, 14])
    }

    @Test("with five as the least, a run of five gives way to one of seven from its second chord")
    func shorterGivesWay() {
        // Chords of one circle in steps of 7, 10, 10, 10, 13.5, 19, 19 and 19 degrees, where
        // a chord may be twice another. The seven and the six from the first are too
        // unevenly cut, the five from it are an arc that the eighth chord does not carry
        // on, and the seven from the second chord are an arc too: the longer one stands.
        var options = PDF.ArcFitting()
        options.minimumLineSegments = 5
        options.maximumStepRatio = 2
        var degrees = [0.0]
        for step in [7, 10, 10, 10, 13.5, 19, 19, 19] {
            degrees.append(degrees[degrees.count - 1] + step)
        }
        let chords = zip(degrees, degrees.dropFirst()).map {
            ArcElement.line(
                ArcShapes.point(P(200, 200), 30, $0), ArcShapes.point(P(200, 200), 30, $1))
        }
        let free = [Bool](repeating: false, count: chords.count)
        #expect(ArcRecovery.shortRuns(chords, options, taken: free).map(\.range) == [1..<8])
        #expect(ArcRecovery.recover(chords, options).map(\.range) == [1..<8])
        // Alone, the first five are the arc.
        let five = Array(chords.prefix(5))
        #expect(ArcRecovery.recover(five, options).map(\.range) == [0..<5])
    }

    @Test("no piece of a run the test refused is put to it again as a short run")
    func refusedRun() throws {
        // The oval of 73 chords of `2120.pdf` `p1:op35567`: two arcs along its sides, and
        // at its end a run of chords one circle fits that the test does not take. Seven of
        // those chords are an arc for the test, a quarter the radius of the sides.
        let vertices: [(Int, Int)] = [
            (0, 0), (0, 0), (0, 1), (0, 2), (-1, 2), (-1, 3), (-2, 4), (-3, 5), (-4, 6), (-5, 7),
            (-7, 8), (-8, 8), (-10, 9), (-12, 9), (-13, 10), (-15, 10), (-17, 11), (-19, 11),
            (-21, 11), (-23, 11), (-25, 11), (-27, 11), (-29, 10), (-31, 10), (-33, 10), (-35, 9),
            (-36, 9), (-38, 8), (-39, 7), (-41, 7), (-42, 6), (-43, 5), (-44, 4), (-44, 3),
            (-45, 2), (-45, 1), (-45, 0), (-46, -1), (-45, -2), (-45, -3), (-45, -4), (-44, -5),
            (-43, -6), (-42, -6), (-41, -7), (-40, -8), (-38, -9), (-37, -9), (-35, -10),
            (-33, -11), (-32, -11), (-30, -11), (-28, -12), (-26, -12), (-24, -12), (-22, -12),
            (-20, -12), (-18, -12), (-16, -11), (-14, -11), (-12, -11), (-11, -10), (-9, -9),
            (-7, -9), (-6, -8), (-5, -7), (-4, -7), (-3, -6), (-2, -5), (-1, -4), (-1, -3),
            (0, -2), (0, -1), (0, 0),
        ]
        let page = try FittedDrawingTests.page(LeastChordsTests.path(vertices))
        let atEight = Self.found(page, least: 8)
        #expect(atEight.count == 2)
        #expect(Self.found(page) == atEight)
    }

    @Test("a short run takes no chord that is marked as another arc's")
    func marked() {
        let chords = ArcShapes.flattened(centre: P(200, 200), radius: 20, sweep: 90, segments: 7)
        let options = PDF.ArcFitting()
        var taken = [Bool](repeating: false, count: 7)
        #expect(ArcRecovery.shortRuns(chords, options, taken: taken).map(\.range) == [0..<7])
        // With its last chord another arc's, six are left, which are no arc.
        taken[6] = true
        #expect(ArcRecovery.shortRuns(chords, options, taken: taken).isEmpty)
        // Where eight are the least there is no short run to look for.
        var eight = options
        eight.minimumLineSegments = 8
        taken[6] = false
        #expect(ArcRecovery.shortRuns(chords, eight, taken: taken).isEmpty)
    }

    @Test("where eight chords fit evenly, no seven of them are a short run")
    func evenEight() {
        // A quarter circle of eight equal chords is the first search's: the second does not
        // take its first seven.
        let chords = ArcShapes.flattened(centre: P(200, 200), radius: 20, sweep: 90, segments: 8)
        let free = [Bool](repeating: false, count: 8)
        #expect(ArcRecovery.shortRuns(chords, PDF.ArcFitting(), taken: free).isEmpty)
        let found = ArcRecovery.recover(chords, PDF.ArcFitting())
        #expect(found.map(\.range) == [0..<8])
    }

    @Test("the short runs cost one fit a chord on a long smooth polyline")
    func cost() {
        // An ellipse of 800 chords is round over some 45 of them from any start, so the eight
        // from each fit evenly and nothing shorter is tried.
        let chords = ArcShapes.ellipse(centre: P(200, 200), a: 150, b: 147, segments: 800)
        let count = SearchCount()
        let free = [Bool](repeating: false, count: chords.count)
        #expect(ArcRecovery.shortRuns(chords, PDF.ArcFitting(), taken: free, count: count).isEmpty)
        #expect(count.fits <= 800, "\(count.fits) fits")
    }
}
