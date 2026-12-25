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
