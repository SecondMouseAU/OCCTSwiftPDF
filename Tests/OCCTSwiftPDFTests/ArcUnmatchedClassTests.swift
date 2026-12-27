import Foundation
import Testing

@testable import OCCTSwiftPDF

/// What a fit with no reference is: a whole circle the file strokes as one subpath of curves
/// where the reference has no circle or arc within reach, or anything else (issue 149).
@Suite("Unmatched fits by class")
struct ArcUnmatchedClassTests {
    typealias P = ArcShapes.P
    static let placement = ArcComparisonTests.placement

    /// A reference circle about the centre of `fit`, its radius `offset` millimetres more.
    static func circle(by fit: PDF.ArcFit, offset: Double = 0) -> DXF.Entity {
        ArcOnCircleTests.circle(by: fit, offset: offset)
    }

    /// The page of the tests, stroke by stroke, and what each stroke is.
    ///
    /// 0: a whole circle as one subpath of four curves. 1: the same somewhere else. 2: a
    /// circle of chords. 3: an arc of curves. 4: a whole circle as two subpaths of one path.
    static func page() throws -> PDF.Page {
        var content = ""
        content += stroke(ArcShapes.bezierArc(centre: P(100, 100), radius: 20))
        content += stroke(ArcShapes.bezierArc(centre: P(300, 100), radius: 20))
        content += stroke(ArcShapes.flattened(centre: P(100, 300), radius: 20, segments: 48))
        content += stroke(
            ArcShapes.bezierArc(centre: P(300, 300), radius: 20, from: 10, sweep: 120, curves: 2))
        let upper = ArcShapes.bezierArc(centre: P(100, 500), radius: 20, sweep: 180, curves: 2)
        let lower = ArcShapes.bezierArc(
            centre: P(100, 500), radius: 20, from: 180, sweep: 180, curves: 2)
        content +=
            FittedDrawingTests.operators(upper) + " " + FittedDrawingTests.operators(lower) + " S "
        return try FittedDrawingTests.page(content)
    }

    static func stroke(_ elements: [ArcElement]) -> String {
        FittedDrawingTests.operators(elements) + " S "
    }

    /// The fit about the point `centre` of the page, in points.
    static func fit(at centre: P, in fitted: PDF.FittedDrawing) throws -> (Int, PDF.ArcFit) {
        let x: Double = centre.x * 25.4 / 72
        let y: Double = centre.y * 25.4 / 72
        let found = fitted.fits.enumerated().filter {
            abs($0.element.center.x - x) < 0.5 && abs($0.element.center.y - y) < 0.5
        }
        try #require(found.count == 1, "\(found.count) fits about \(centre)")
        return (found[0].offset, found[0].element)
    }

    @Test("the file strokes a circle as one subpath of curves, and nothing else so")
    func oneSubpath() throws {
        let page = try Self.page()
        let fitted = page.fittedDrawing()
        let whole = try Self.fit(at: P(100, 100), in: fitted).1
        #expect(whole.shape == .circle && page.strokesAsOneSubpath(whole))
        let chords = try Self.fit(at: P(100, 300), in: fitted).1
        #expect(chords.shape == .circle && chords.input == .lines)
        #expect(!page.strokesAsOneSubpath(chords))
        let arc = try Self.fit(at: P(300, 300), in: fitted).1
        #expect(arc.shape == .arc && !page.strokesAsOneSubpath(arc))
        let halves = try Self.fit(at: P(100, 500), in: fitted).1
        #expect(halves.shape == .circle && halves.input == .curves)
        #expect(!page.strokesAsOneSubpath(halves))
    }

    @Test("a subpath that goes on past the circle is not the circle alone")
    func notTheWholeSubpath() throws {
        // Four curves round a circle and a fifth that leaves it, in one subpath.
        var tailed = ArcShapes.bezierArc(centre: P(100, 100), radius: 20)
        tailed.append(.curve(P(120, 100), P(140, 100), P(160, 120), P(180, 160)))
        let page = try FittedDrawingTests.page(FittedDrawingTests.operators(tailed) + " S ")
        let fitted = page.fittedDrawing()
        // The reader makes a circle of the four, and it is not the whole of its subpath.
        let tailedFit = try Self.fit(at: P(100, 100), in: fitted).1
        #expect(tailedFit.shape == .circle && tailedFit.input == .curves)
        #expect(tailedFit.segments == 4 && page.paths.first?.subpaths.first?.segments.count == 5)
        #expect(!page.strokesAsOneSubpath(tailedFit))
        #expect(!page.strokesAsOneClosedSubpath(tailedFit))
        // The same four curves alone, stroked, are.
        let alone = try FittedDrawingTests.page(
            Self.stroke(ArcShapes.bezierArc(centre: P(100, 100), radius: 20)))
        let one = try #require(alone.fittedDrawing().fits.first)
        #expect(alone.strokesAsOneSubpath(one) && alone.strokesAsOneClosedSubpath(one))
    }

    @Test("a driver's stroke that does not close is a class of its own, not the file's circle")
    func unclosedStroke() throws {
        // The stroke of four curves that starts half a unit above where it ends: the
        // reader makes one CIRCLE of it by the grid of the page.
        let page = try GridGapCircleTests.page(GridStartCircleTests.coarse, unit: 0.24)
        let fitted = page.fittedDrawing()
        let circles = fitted.fits.enumerated().filter { $0.element.shape == .circle }
        try #require(circles.count == 1)
        let (position, fit) = (circles[0].offset, circles[0].element)
        #expect(fit.input == .curves && fit.segments == 4 && fit.sources.count == 1)
        let path = try #require(page.stroke(of: fit))
        let subpath = try #require(path.subpaths.first)
        #expect(!subpath.isClosed && subpath.segments.last?.end != subpath.start)
        #expect(page.strokesAsOneSubpath(fit))
        #expect(!page.strokesAsOneClosedSubpath(fit))
        let result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: []), placedBy: Self.placement)
        let place = try #require(result.unmatchedFits.firstIndex(of: position))
        #expect(result.unmatchedClasses(of: fitted, on: page)[place] == .referenceLacksUnclosed)
        // The same four curves ended with `h`, or drawn back to their start, close.
        var closed = Self.path(of: subpath)
        closed.subpaths[0].isClosed = true
        #expect(PDF.Page.closes(closed))
        var ended = Self.path(of: subpath)
        ended.subpaths[0].segments.append(.line(to: subpath.start))
        #expect(PDF.Page.closes(ended) && !PDF.Page.closes(Self.path(of: subpath)))
    }

    /// A stroked path of `subpath` alone.
    static func path(of subpath: PDF.Subpath) -> PDF.Path {
        PDF.Path(
            subpaths: [subpath], paint: .stroke, evenOdd: false, lineWidth: 1, dash: [],
            strokeColour: .black, fillColour: .black, layer: nil,
            source: PDF.Source(page: 1, operatorIndex: 0))
    }

    @Test("a circle the reference draws as an ELLIPSE or in a polyline is not one it lacks")
    func otherRounds() throws {
        let page = try Self.page()
        let fitted = page.fittedDrawing()
        let whole = try Self.fit(at: P(100, 100), in: fitted)
        // In the reference's own coordinates: the placement is a hundredth, turned a quarter.
        let scale = Self.placement.scale
        let centre = ArcComparisonTests.reference(of: whole.1.center)
        let radius = (whole.1.radius + 0.4) / scale
        func at(_ dx: Double) -> DXF.Point {
            ArcComparisonTests.reference(
                of: DXF.Point(whole.1.center.x + dx * scale, whole.1.center.y))
        }
        func found(_ entity: DXF.Entity) throws -> (PDF.UnmatchedFitClass, Int, Int) {
            let result = PDF.compareArcs(
                fitted, with: DXF.Drawing(entities: [entity]), placedBy: Self.placement)
            let place = try #require(result.unmatchedFits.firstIndex(of: whole.0))
            return (
                result.unmatchedClasses(of: fitted, on: page)[place], result.inReach[whole.0],
                result.otherRoundsInReach[whole.0]
            )
        }
        func ellipse(ratio: Double) -> DXF.Entity {
            .ellipse(
                center: centre, majorAxis: DXF.Point(radius, 0), ratio: ratio, startParam: 0,
                endParam: 2 * Double.pi, layer: "0", color: 7)
        }
        // An ELLIPSE of equal axes 0.4 mm larger is a circle within reach, of another kind.
        #expect(try found(ellipse(ratio: 1)) == (.undecided, 0, 1))
        #expect(try found(ellipse(ratio: 0.9995)) == (.undecided, 0, 1))
        // One half as high is no circle.
        #expect(try found(ellipse(ratio: 0.5)) == (.referenceLacks, 0, 0))
        // A closed polyline of two half circles about the same centre: two bulged segments.
        let halves = DXF.Entity.polyline(
            vertices: [
                DXF.PolyVertex(at(radius), bulge: 1),
                DXF.PolyVertex(at(-radius), bulge: 1),
            ], closed: true, layer: "0", color: 7)
        #expect(try found(halves) == (.undecided, 0, 2))
        // The same corners joined by straight segments are no circle.
        let flat = DXF.Entity.polyline(
            vertices: [
                DXF.PolyVertex(at(radius), bulge: 0),
                DXF.PolyVertex(at(-radius), bulge: 0),
            ], closed: true, layer: "0", color: 7)
        #expect(try found(flat) == (.referenceLacks, 0, 0))
    }

    @Test("the circle of a bulged segment: a half turn, and a quarter on either side")
    func bulge() throws {
        typealias Round = PDF.ReferenceRoundEntity
        let half = try #require(
            Round.bulged(from: DXF.Point2(0, 0), to: DXF.Point2(2, 0), bulge: 1))
        #expect(abs(half.centre.x - 1) < 1e-12 && abs(half.centre.y) < 1e-12)
        #expect(abs(half.radius - 1) < 1e-12)
        // A quarter from (1, 0) to (0, 1) to the left is about the origin, and to the
        // right about (1, 1).
        let quarter = tan(Double.pi / 8)
        let left = try #require(
            Round.bulged(from: DXF.Point2(1, 0), to: DXF.Point2(0, 1), bulge: quarter))
        #expect(abs(left.centre.x) < 1e-12 && abs(left.centre.y) < 1e-12)
        #expect(abs(left.radius - 1) < 1e-12)
        let right = try #require(
            Round.bulged(from: DXF.Point2(1, 0), to: DXF.Point2(0, 1), bulge: -quarter))
        #expect(abs(right.centre.x - 1) < 1e-12 && abs(right.centre.y - 1) < 1e-12)
        #expect(Round.bulged(from: DXF.Point2(1, 0), to: DXF.Point2(0, 1), bulge: 0) == nil)
        #expect(Round.bulged(from: DXF.Point2(1, 0), to: DXF.Point2(1, 0), bulge: 1) == nil)
    }

    @Test("one stroked subpath of curves is told by the path alone: its paint and its pieces")
    func pathAlone() {
        func path(_ subpaths: [PDF.Subpath], _ paint: PDF.Paint = .stroke) -> PDF.Path {
            PDF.Path(
                subpaths: subpaths, paint: paint, evenOdd: false, lineWidth: 1, dash: [],
                strokeColour: .black, fillColour: .black, layer: nil,
                source: PDF.Source(page: 1, operatorIndex: 0))
        }
        func subpath(_ elements: [ArcElement]) -> PDF.Subpath {
            var out = PDF.Subpath(start: CGPoint(x: elements[0].start.x, y: elements[0].start.y))
            for element in elements {
                switch element {
                case .line(_, let b):
                    out.segments.append(.line(to: CGPoint(x: b.x, y: b.y)))
                case .curve(_, let c1, let c2, let d):
                    out.segments.append(
                        .curve(
                            control1: CGPoint(x: c1.x, y: c1.y),
                            control2: CGPoint(x: c2.x, y: c2.y), to: CGPoint(x: d.x, y: d.y)))
                }
            }
            return out
        }
        let circle = ArcShapes.bezierArc(centre: P(100, 100), radius: 20)
        let whole = subpath(circle)
        #expect(PDF.Page.isOneSubpathOfCurves(path([whole]), curves: 4))
        #expect(PDF.Page.isOneSubpathOfCurves(path([whole], .fillAndStroke), curves: 4))
        // Filled and not stroked, two subpaths, or a fit of fewer curves than the subpath.
        #expect(!PDF.Page.isOneSubpathOfCurves(path([whole], .fill), curves: 4))
        #expect(!PDF.Page.isOneSubpathOfCurves(path([whole, whole]), curves: 4))
        #expect(!PDF.Page.isOneSubpathOfCurves(path([whole]), curves: 3))
        // A straight piece among the curves.
        var closedByLine = whole
        closedByLine.segments.append(.line(to: whole.start))
        #expect(!PDF.Page.isOneSubpathOfCurves(path([closedByLine]), curves: 4))
        // A curve with no length is none, as it is none among the segments of a fit.
        var repeated = whole
        repeated.segments.append(
            .curve(control1: whole.start, control2: whole.start, to: whole.start))
        #expect(PDF.Page.isOneSubpathOfCurves(path([repeated]), curves: 4))
    }

    @Test("the reference lacks a whole stroked circle it has no circle or arc within reach of")
    func classes() throws {
        let page = try Self.page()
        let fitted = page.fittedDrawing()
        let lacked = try Self.fit(at: P(100, 100), in: fitted)
        let near = try Self.fit(at: P(300, 100), in: fitted)
        let chords = try Self.fit(at: P(100, 300), in: fitted)
        let arc = try Self.fit(at: P(300, 300), in: fitted)
        let halves = try Self.fit(at: P(100, 500), in: fitted)
        // The reference has a circle 0.4 mm larger about the second circle: within the reach
        // of 0.5 mm and off its circle by more than 0.2 mm. It has nothing at the others.
        let entities: [DXF.Entity] = [
            Self.circle(by: near.1, offset: 0.4),
            .circle(center: DXF.Point(9_000, 9_000), radius: 300, layer: "0", color: 7),
        ]
        for reversed in [false, true] {
            let reference = DXF.Drawing(entities: reversed ? entities.reversed() : entities)
            let result = PDF.compareArcs(fitted, with: reference, placedBy: Self.placement)
            #expect(result.matches.isEmpty)
            #expect(
                Set(result.unmatchedFits) == [lacked.0, near.0, chords.0, arc.0, halves.0])
            #expect(result.inReach.count == fitted.fits.count)
            #expect(result.inReach[near.0] == 1 && result.inReach[lacked.0] == 0)
            let classes = result.unmatchedClasses(of: fitted, on: page)
            try #require(classes.count == result.unmatchedFits.count)
            var found: [Int: PDF.UnmatchedFitClass] = [:]
            for (position, value) in zip(result.unmatchedFits, classes) { found[position] = value }
            #expect(found[lacked.0] == .referenceLacks)
            // A circle within reach that the fit is not on: the comparison does not decide.
            #expect(found[near.0] == .undecided)
            // Nothing of the reference is near these three, and none is one stroked subpath
            // of curves that is a whole circle.
            #expect(found[chords.0] == .undecided)
            #expect(found[arc.0] == .undecided)
            #expect(found[halves.0] == .undecided)
        }
    }

    @Test("the reach is the bound of the comparison: a circle just inside it is within reach")
    func reach() throws {
        let page = try Self.page()
        let fitted = page.fittedDrawing()
        let whole = try Self.fit(at: P(100, 100), in: fitted)
        func found(offset: Double, bound: Double) -> PDF.UnmatchedFitClass? {
            let reference = DXF.Drawing(entities: [Self.circle(by: whole.1, offset: offset)])
            let result = PDF.compareArcs(
                fitted, with: reference, placedBy: Self.placement, within: bound)
            let classes = result.unmatchedClasses(of: fitted, on: page)
            guard let place = result.unmatchedFits.firstIndex(of: whole.0) else { return nil }
            return classes[place]
        }
        // 0.45 mm larger: within the reach of 0.5 mm, past the 0.2 mm on the circle.
        #expect(found(offset: 0.45, bound: 0.5) == .undecided)
        // 0.55 mm larger: past the reach, so the reference has no circle there to compare.
        #expect(found(offset: 0.55, bound: 0.5) == .referenceLacks)
        // The same circle with a reach of 1 mm is within it again.
        #expect(found(offset: 0.55, bound: 1) == .undecided)
        // On the circle, the fit is matched and has no class.
        #expect(found(offset: 0.05, bound: 0.5) == nil)
    }

    @Test("a comparison with no count of what is within reach decides nothing")
    func noReach() throws {
        let page = try Self.page()
        let fitted = page.fittedDrawing()
        var result = PDF.compareArcs(
            fitted, with: DXF.Drawing(entities: []), placedBy: Self.placement)
        try #require(result.unmatchedFits.count == fitted.fits.count && !fitted.fits.isEmpty)
        #expect(result.unmatchedClasses(of: fitted, on: page).contains(.referenceLacks))
        result.inReach = []
        #expect(
            result.unmatchedClasses(of: fitted, on: page)
                == Array(repeating: .undecided, count: fitted.fits.count))
    }
}
