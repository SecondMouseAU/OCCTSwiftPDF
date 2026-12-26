import CoreGraphics
import Foundation
import Testing

@testable import OCCTSwiftPDF

/// Circles a printer driver drew as chords at its device resolution, so every vertex is rounded to
/// a coarse grid: found from the grid the subpath's own coordinates lie on.
@Suite("Arc recovery on a coordinate grid")
struct ArcGridTests {
    typealias P = ArcShapes.P

    /// A grid of 0.24 point, a 300 dpi driver's, in points and in millimetres on the paper.
    static let stepPoints = 0.24
    static let step = stepPoints * 25.4 / 72
    static let centre = P(100, 80)

    /// Chords about `centre` whose vertices are rounded to multiples of `grid`, each about `chord`
    /// long.
    static func chords(
        centre: P, radius: Double, chord: Double, from start: Double = 0, sweep: Double = 360,
        grid: Double
    ) -> [ArcElement] {
        let count = max(3, Int((radius * abs(sweep) * .pi / 180 / chord).rounded()))
        var points: [P] = []
        for index in 0...count {
            let angle = start + sweep * Double(index) / Double(count)
            let p = ArcShapes.point(centre, radius, angle)
            points.append(P((p.x / grid).rounded() * grid, (p.y / grid).rounded() * grid))
        }
        if abs(sweep) == 360 { points[count] = points[0] }
        var out: [ArcElement] = []
        for index in 0..<count { out.append(.line(points[index], points[index + 1])) }
        return out
    }

    static func subpath(_ points: [(Double, Double)]) -> PDF.Subpath {
        PDF.Subpath(
            start: CGPoint(x: points[0].0, y: points[0].1),
            segments: points.dropFirst().map { .line(to: CGPoint(x: $0.0, y: $0.1)) })
    }

    // MARK: Finding the grid

    @Test("the grid of a subpath is the step its coordinates are whole multiples of")
    func gridStep() {
        var points: [(Double, Double)] = []
        for index in 0..<10 {
            points.append(
                (100.08 + 0.24 * Double(index), 200.16 + 0.24 * Double(index * index % 7)))
        }
        #expect(abs(CoordinateGrid.step(of: Self.subpath(points)) - 0.24) < 1e-9)
        // A translation of the whole path, as `cm` makes, is not a step.
        let moved = points.map { ($0.0 + 0.051, $0.1 + 0.017) }
        #expect(abs(CoordinateGrid.step(of: Self.subpath(moved)) - 0.24) < 1e-9)
        // One point off the grid leaves a thousandth of a point, which is no grid at all.
        var stray = points
        stray[4].0 += 0.001
        #expect(CoordinateGrid.step(of: Self.subpath(stray)) < 0.0015)
        // Fewer than 8 points say nothing.
        #expect(CoordinateGrid.step(of: Self.subpath(Array(points.prefix(7)))) == 0)
    }

    @Test("the control points of a curve count towards the grid")
    func curveGrid() {
        var segments: [PDF.Segment] = []
        for index in 0..<4 {
            let x = 100 + 1.2 * Double(index)
            segments.append(
                .curve(
                    control1: CGPoint(x: x + 0.36, y: 50.4),
                    control2: CGPoint(x: x + 0.72, y: 50.4),
                    to: CGPoint(x: x + 1.2, y: 50.04)))
        }
        let curve = PDF.Subpath(start: CGPoint(x: 100, y: 50.04), segments: segments)
        #expect(abs(CoordinateGrid.step(of: curve) - 0.12) < 1e-9)
    }

    // MARK: What the grid lets through

    @Test("chords rounded to a coarse grid are a circle where the grid is known, and not otherwise")
    func coarseCircle() throws {
        let options = PDF.ArcFitting()
        let elements = Self.chords(
            centre: Self.centre, radius: 3, chord: 2 * Self.step, grid: Self.step)
        let found = ArcRecovery.recover(elements, options, grid: Self.step)
        let arc = try #require(found.first)
        #expect(found.count == 1 && arc.isCircle && abs(arc.circle.radius - 3) < 0.01)
        // The vertices are off the circle by more than a run of chords may be, and by no more than
        // the grid moves them.
        #expect(arc.maxResidual > options.lineTolerance)
        #expect(arc.maxResidual <= options.gridLineTolerance * Self.step)
        #expect(ArcRecovery.recover(elements, options).isEmpty)
        var off = options
        off.gridLineTolerance = 0
        #expect(ArcRecovery.recover(elements, off, grid: Self.step).isEmpty)
    }

    @Test("an arc of such chords is an arc, from 45 degrees and 8 chords")
    func coarseArc() throws {
        let options = PDF.ArcFitting()
        let arc = try #require(
            ArcRecovery.recover(
                Self.chords(
                    centre: Self.centre, radius: 4, chord: 2 * Self.step, from: 30, sweep: 120,
                    grid: Self.step),
                options, grid: Self.step
            ).first)
        // The grid moves each vertex by up to 0.06 mm, so the radius is known to a few hundredths.
        #expect(!arc.isCircle && abs(arc.circle.radius - 4) < 0.05)
        #expect(abs(arc.sweep * 180 / .pi - 120) < 2)
        let short = Self.chords(
            centre: Self.centre, radius: 4, chord: 2 * Self.step, from: 30, sweep: 30,
            grid: Self.step)
        #expect(ArcRecovery.recover(short, options, grid: Self.step).isEmpty)
    }

    @Test("an exact run of chords is taken whatever the grid, and a rounded one needs the grid")
    func exactChords() {
        let options = PDF.ArcFitting()
        // Chords of 1.2 steps, on the circle itself: no allowance is used, so no minimum chord.
        let exact = ArcShapes.flattened(
            centre: Self.centre, radius: 3, sweep: 360,
            segments: Int((2 * .pi * 3 / (1.2 * Self.step)).rounded()))
        #expect(ArcRecovery.recover(exact, options, grid: Self.step).count == 1)
        #expect(ArcRecovery.recover(exact, options).count == 1)
    }

    // MARK: What it does not let through

    @Test("chords finer than the grid say nothing about a circle")
    func fineChords() {
        let options = PDF.ArcFitting()
        let elements = Self.chords(
            centre: Self.centre, radius: 3, chord: Self.step, grid: Self.step)
        #expect(ArcRecovery.recover(elements, options, grid: Self.step).isEmpty)
    }

    @Test("a circle of fewer than 10 steps in radius is not found by the allowance")
    func smallCircle() {
        let options = PDF.ArcFitting()
        let elements = Self.chords(
            centre: Self.centre, radius: 8 * Self.step, chord: 2 * Self.step, grid: Self.step)
        #expect(ArcRecovery.recover(elements, options, grid: Self.step).isEmpty)
        var close = options
        close.gridMinimumRadius = 5
        #expect(ArcRecovery.recover(elements, close, grid: Self.step).count == 1)
    }

    @Test("a grid finer than 0.04 mm is not allowed for: Distiller's, which keeps arcs as curves")
    func fineGrid() {
        // Distiller's 1/1200 inch.
        let grid = 25.4 / 1200
        let elements = Self.chords(centre: Self.centre, radius: 3, chord: 2 * grid, grid: grid)
        #expect(ArcRecovery.recover(elements, PDF.ArcFitting(), grid: grid).isEmpty)
        var finer = PDF.ArcFitting()
        finer.gridLineMinimumStep = 0.02
        #expect(ArcRecovery.recover(elements, finer, grid: grid).count == 1)
    }

    @Test("a grid of 0.1 point is not allowed for: it has no reference and a thread cuts into arcs")
    func tenthOfAPoint() {
        let grid = 0.1 * 25.4 / 72
        let elements = Self.chords(centre: Self.centre, radius: 1.5, chord: 2 * grid, grid: grid)
        #expect(ArcRecovery.recover(elements, PDF.ArcFitting(), grid: grid).isEmpty)
    }

    @Test("a grid coarser than 0.09 mm is the drawing's own, not a writer's rounding")
    func coarseGrid() {
        let grid = 0.35
        let elements = Self.chords(centre: P(100, 80), radius: 20, chord: 2 * grid, grid: grid)
        #expect(ArcRecovery.recover(elements, PDF.ArcFitting(), grid: grid).isEmpty)
    }

    @Test("chords of more than 3 steps are a CAD's own polyline, not a driver's rounding")
    func longChords() {
        let elements = Self.chords(
            centre: Self.centre, radius: 4, chord: 4 * Self.step, grid: Self.step)
        #expect(ArcRecovery.recover(elements, PDF.ArcFitting(), grid: Self.step).isEmpty)
        var longer = PDF.ArcFitting()
        longer.gridMaximumChord = 5
        #expect(ArcRecovery.recover(elements, longer, grid: Self.step).count == 1)
    }

    @Test("an ellipse is cut into arcs of different radii, never one circle")
    func ellipse() {
        let options = PDF.ArcFitting()
        // A 3 by 1.5 millimetre ellipse, 1.9 steps to a chord, every vertex rounded to the grid.
        // Within one grid step a piece of it is round, as the writer's own rounding is; as a whole
        // it is not.
        var points: [P] = []
        for index in 0...360 {
            let t = Double(index) * .pi / 180
            let p = P(Self.centre.x + 3 * cos(t), Self.centre.y + 1.5 * sin(t))
            let rounded = P(
                (p.x / Self.step).rounded() * Self.step, (p.y / Self.step).rounded() * Self.step)
            if let last = points.last,
                hypot(rounded.x - last.x, rounded.y - last.y) < 1.9 * Self.step
            {
                continue
            }
            points.append(rounded)
        }
        var elements: [ArcElement] = []
        for index in 1..<points.count { elements.append(.line(points[index - 1], points[index])) }
        let found = ArcRecovery.recover(elements, options, grid: Self.step)
        #expect(found.allSatisfy { !$0.isCircle && $0.sweep * 180 / .pi < 180 })
        let radii = found.map(\.circle.radius)
        if let least = radii.min(), let greatest = radii.max() {
            #expect(greatest - least > 1)
        }
    }

    @Test("a polygon of wide sides is not an arc, grid or no grid")
    func polygon() {
        let polygon = Self.chords(
            centre: Self.centre, radius: 4 * Self.step, chord: 2 * Self.step, grid: Self.step)
        #expect(ArcRecovery.recover(polygon, PDF.ArcFitting(), grid: Self.step).isEmpty)
    }

    // MARK: The chord left at the end

    /// Chords at `angles` (degrees) about `centre`, every vertex rounded to `grid`.
    static func chords(through angles: [Double], radius: Double, grid: Double) -> [ArcElement] {
        let points = angles.map { angle -> P in
            let p = ArcShapes.point(centre, radius, angle)
            return P((p.x / grid).rounded() * grid, (p.y / grid).rounded() * grid)
        }
        return (1..<points.count).map { .line(points[$0 - 1], points[$0]) }
    }

    /// 33 chords of 2.8 steps at a radius of 3 mm, from angle 0, and a last one of a tenth of
    /// that, which the writer's rounding leaves as an odd chord.
    static func anglesWithOddEnd() -> [Double] {
        let each = 2.8 * step / 3 * 180 / .pi
        var angles = (0...33).map { each * Double($0) }
        angles.append(angles[33] + each * 0.1)
        return angles
    }

    @Test("a short odd chord at either end of an arc of such chords is a part of the arc")
    func endChord() throws {
        let angles = Self.anglesWithOddEnd()
        var off = PDF.ArcFitting()
        off.gridAbsorbEndChords = false
        // At the end of the run.
        let atEnd = Self.chords(through: angles, radius: 3, grid: Self.step)
        let arc = try #require(ArcRecovery.recover(atEnd, PDF.ArcFitting(), grid: Self.step).first)
        #expect(arc.range == 0..<34)
        // The chord is marked as one the step ratio was not asked of, by its place in the run.
        #expect(arc.endChords == [33])
        let without = try #require(ArcRecovery.recover(atEnd, off, grid: Self.step).first)
        #expect(without.range == 0..<33 && without.endChords.isEmpty)
        // The arc now ends where the polyline does, and its radius is not moved by more than a step.
        #expect(abs(arc.circle.radius - without.circle.radius) <= Self.step)
        // At the start of a run that goes the other way round.
        let atStart = Self.chords(through: angles.reversed(), radius: 3, grid: Self.step)
        let started = try #require(
            ArcRecovery.recover(atStart, PDF.ArcFitting(), grid: Self.step).first)
        #expect(started.range == 0..<34 && started.endChords == [0])
        #expect(ArcRecovery.recover(atStart, off, grid: Self.step).first?.range == 1..<34)
    }

    @Test("an odd chord at each end is taken in, and each is marked by its place in the run")
    func endChordsAtBothEnds() throws {
        // The 33 chords with three tenths of one before them as well as a tenth after. The
        // search takes the one before by itself here, so the run it is given is the 33.
        let angles = Self.anglesWithOddEnd()
        let each = angles[1] - angles[0]
        let both = Self.chords(through: [-each * 0.3] + angles, radius: 3, grid: Self.step)
        #expect(both.count == 35 && !both.contains(where: \.isPoint))
        let options = PDF.ArcFitting()
        let samples = both.map(\.samples)
        guard
            case .feasible(let found) = ArcRecovery.evaluate(
                both, samples, 1..<34, Self.step, options)
        else {
            Issue.record("the 33 chords are not a run a circle fits")
            return
        }
        let arc = try #require(
            ArcRecovery.absorbingEndChords([found], both, samples, options, grid: Self.step)
                .first)
        // The one at the end is taken first, as the 34th step of 34, and is the 35th of 35
        // once the one at the start is in.
        #expect(arc.range == 0..<35 && arc.endChords == [0, 34])
        // A chord another arc took is left where it is.
        var taken = [Bool](repeating: false, count: 35)
        taken[0] = true
        let held = try #require(
            ArcRecovery.absorbingEndChords(
                [found], both, samples, options, grid: Self.step, taken: taken
            ).first)
        #expect(held.range == 1..<35 && held.endChords == [33])
    }

    @Test("an arc held to 0.003 mm, no grid, leaves an odd chord out as it always did")
    func endChordWithoutGrid() throws {
        let exact = ArcShapes.flattened(
            centre: Self.centre, radius: 4, from: 30, sweep: 120, segments: 50)
        let last = exact[exact.count - 1].end
        let angle = 150 * Double.pi / 180 + 0.02
        let extra = ArcElement.line(
            last, P(Self.centre.x + 4 * cos(angle), Self.centre.y + 4 * sin(angle)))
        let arc = try #require(
            ArcRecovery.recover(exact + [extra], PDF.ArcFitting(), grid: 0).first)
        #expect(arc.range == 0..<50)
    }

    // MARK: Joined and on a page

    @Test("two half circles of such chords are joined into one circle")
    func joinedHalves() throws {
        let options = PDF.ArcFitting()
        let upper = Self.chords(
            centre: Self.centre, radius: 3, chord: 2 * Self.step, from: 0, sweep: 180,
            grid: Self.step)
        let lower = Self.chords(
            centre: Self.centre, radius: 3, chord: 2 * Self.step, from: 180, sweep: 180,
            grid: Self.step)
        let arcs =
            ArcRecovery.recover(upper, options, grid: Self.step)
            + ArcRecovery.recover(lower, options, grid: Self.step)
        #expect(arcs.count == 2)
        let joined = try #require(ArcJoining.join(arcs, keys: ["", ""], options).first)
        #expect(joined.arc.isCircle && abs(joined.arc.circle.radius - 3) < 0.01)
        #expect(abs(joined.arc.grid - Self.step) < 1e-12)
    }

    @Test("a circle a driver drew as chords on a 0.24 point grid is a circle on the page")
    func circleOnThePage() throws {
        // Page units: a circle of 12 points about (192, 192), chords of two steps.
        let elements = Self.chords(
            centre: P(192, 192), radius: 12, chord: 2 * Self.stepPoints, grid: Self.stepPoints)
        let page = try FittedDrawingTests.page("0.24 w \(FittedDrawingTests.operators(elements)) S")
        let fitted = page.fittedDrawing()
        let fit = try #require(fitted.fits.first)
        #expect(fitted.fits.count == 1 && fit.shape == .circle && fit.input == .lines)
        #expect(abs(fit.radius - 12 * 25.4 / 72) < 0.01)
        #expect(abs(fit.gridStep - Self.step) < 1e-9)
        #expect(fitted.drawing.counts.circle == 1 && fitted.linesReplaced > 0)
        // With the allowance and the circle test off the chords stay chords.
        var strict = PDF.ArcFitting(chainCircles: false)
        strict.gridLineTolerance = 0
        #expect(page.fittedDrawing(strict).fits.isEmpty)
        // With only the allowance off, the circle test takes them on this coarse grid, and says
        // so.
        var tested = PDF.ArcFitting()
        tested.gridLineTolerance = 0
        let byTest = try #require(page.fittedDrawing(tested).fits.first)
        #expect(byTest.decidedBy == .test && byTest.shape == .circle)
        #expect(fit.decidedBy == .gates)
        // `drawing()` never fits.
        #expect(page.drawing().counts.circle == 0)
    }

    @Test("a circle of two strokes on the grid is one circle, and its fit has the grid")
    func twoStrokes() throws {
        let upper = Self.chords(
            centre: P(192, 192), radius: 12, chord: 2 * Self.stepPoints, from: 0, sweep: 180,
            grid: Self.stepPoints)
        let lower = Self.chords(
            centre: P(192, 192), radius: 12, chord: 2 * Self.stepPoints, from: 180, sweep: 180,
            grid: Self.stepPoints)
        let page = try FittedDrawingTests.page(
            "\(FittedDrawingTests.operators(upper)) S \(FittedDrawingTests.operators(lower)) S")
        let fit = try #require(page.fittedDrawing().fits.first)
        #expect(fit.shape == .circle && fit.sources.count == 2)
        #expect(abs(fit.gridStep - Self.step) < 1e-9)
    }
}
