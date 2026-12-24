import Foundation
import Testing

@testable import OCCTSwiftPDF

/// A run of Bezier curves that one circle fits is an arc only where no curve carries it on.
///
/// A writer draws an ellipse or a spline as several Bezier curves, and a short one of them lies
/// within the tolerance of a circle. It is a piece of the longer curve where the next curve, in
/// its subpath or in another that ends where it does, has the same tangent and the same
/// curvature there and leaves the circle, and (under `changing`) its own curvature changes along
/// it. An arc that meets a line, a corner or an arc of another radius is still an arc. The rule
/// is off by default.
@Suite("A curve that carries an arc on")
struct CurveContinuationTests {
    typealias P = ArcShapes.P

    static let centre = P(300, 300)

    /// A curve of the ellipse of semi-axes 25 and 20 points, 40 degrees of its parameter from
    /// 30: alone, one circle fits it within the tolerance and it is taken for an arc, though its
    /// curvature falls by a third along it.
    static let piece = JointPrecisionTests.ellipticalArc(
        centre: centre, a: 25, b: 20, from: 30, sweep: 40, curves: 1)

    /// The curve of the same ellipse that carries it on, 30 degrees more: the two together
    /// sweep 70 degrees, under what an elliptical arc needs.
    static let next = JointPrecisionTests.ellipticalArc(
        centre: centre, a: 25, b: 20, from: 70, sweep: 30, curves: 1)

    /// A flatter piece of a larger ellipse (semi-axes 100 and 80 points, 40 degrees from 60),
    /// whose curvature changes by 12 per cent along it, and the curve that carries it on.
    static let even = JointPrecisionTests.ellipticalArc(
        centre: centre, a: 100, b: 80, from: 60, sweep: 40, curves: 1)
    static let evenNext = JointPrecisionTests.ellipticalArc(
        centre: centre, a: 100, b: 80, from: 100, sweep: 30, curves: 1)

    static let alone = PDF.ArcFitting()
    static let changing = PDF.ArcFitting(curveContinuation: .changing)
    static let always = PDF.ArcFitting(curveContinuation: .always)

    /// `elements` drawn the other way; anything but a curve in them is an issue.
    static func backward(_ elements: [ArcElement]) -> [ArcElement] {
        elements.reversed().map {
            guard case .curve(let a, let b, let c, let d) = $0 else {
                Issue.record("a curve was expected")
                return $0
            }
            return .curve(d, c, b, a)
        }
    }

    /// The curve that leaves the circle of `radius` about ``centre`` where its angle is 0, going
    /// counterclockwise, with the circle's tangent and curvature there: a piece of an ellipse
    /// whose curvature at that vertex is the circle's.
    static func leaving(radius: Double) -> [ArcElement] {
        let a = radius * radius / (radius * 1.6)
        return JointPrecisionTests.ellipticalArc(
            centre: P(centre.x + radius - a, centre.y), a: a, b: radius / 1.6.squareRoot(),
            from: 0, sweep: 40, curves: 1)
    }

    /// A page that strokes each of `subpaths` on its own.
    static func fitted(
        strokes subpaths: [[ArcElement]], _ options: PDF.ArcFitting = PDF.ArcFitting()
    ) throws -> PDF.FittedDrawing {
        let content = subpaths.map { FittedDrawingTests.operators($0) + " S" }
            .joined(separator: "\n")
        return try FittedDrawingTests.page(content).fittedDrawing(options)
    }

    // MARK: The curvature at a joint

    @Test("the curvature of a curve drawn as an arc is its circle's, at both ends")
    func curvatureOfAnArc() throws {
        let arc = ArcShapes.bezierArc(
            centre: Self.centre, radius: 40, from: 20, sweep: 60, curves: 1)
        let start = try #require(CurveContinuation.side(arc[0], atStart: true, forward: true))
        let end = try #require(CurveContinuation.side(arc[0], atStart: false, forward: true))
        // Counterclockwise is a turn to the left.
        #expect(abs(start.curvature - 1.0 / 40) < 0.01 / 40)
        #expect(abs(end.curvature - 1.0 / 40) < 0.01 / 40)
        // Read the other way the same curve turns right, and its tangent is reversed.
        let back = try #require(CurveContinuation.side(arc[0], atStart: false, forward: false))
        #expect(back.curvature == -end.curvature)
        #expect(back.tangent == -end.tangent)
        #expect(
            CurveContinuation.side(.line(P(0, 0), P(1, 0)), atStart: true, forward: true) == nil)
    }

    @Test("a curve with no handle at an end has no curvature there")
    func noHandle() {
        let curve = ArcElement.curve(P(0, 0), P(0, 0), P(5, 5), P(10, 0))
        #expect(CurveContinuation.side(curve, atStart: true, forward: true) == nil)
        #expect(CurveContinuation.side(curve, atStart: false, forward: true) != nil)
    }

    // MARK: In one subpath

    @Test("two curves of one ellipse are one spline, where one of them was an arc")
    func chainIsOneSpline() throws {
        let chain = Self.piece + Self.next
        let fitted = try SplineChainTests.fitted(chain, Self.changing)
        #expect(fitted.fits.isEmpty)
        #expect(fitted.chains.count == 1)
        #expect(fitted.chains.first?.curves == 2)
        #expect(fitted.drawing.counts.spline == 1)
        // Without the rule the chain is in pieces, with an arc among them.
        let before = try SplineChainTests.fitted(chain, Self.alone)
        #expect(before.fits.count >= 1)
        #expect(before.chains.isEmpty)
    }

    @Test("it is one spline whichever way the chain is drawn, and on rounded coordinates")
    func reversedAndRounded() throws {
        let chain = Self.piece + Self.next
        let back = try SplineChainTests.fitted(Self.backward(chain), Self.changing)
        #expect(back.fits.isEmpty && back.chains.count == 1)
        let rounded = try SplineChainTests.fitted(
            JointPrecisionTests.rounded(chain, to: 0.001), Self.changing)
        #expect(rounded.fits.isEmpty && rounded.chains.count == 1)
    }

    @Test(
        "the curvature of an arc does not change along it, and that of a piece of an ellipse does")
    func curvatureChanges() {
        let arc = ArcShapes.bezierArc(
            centre: Self.centre, radius: 40, from: 20, sweep: 120, curves: 2)
        #expect(!CurveContinuation.curvatureChanges(arc[...], grid: 0.0017))
        #expect(CurveContinuation.curvatureChanges(Self.piece[...], grid: 0.0017))
        #expect(!CurveContinuation.curvatureChanges(Self.even[...], grid: 0.0017))
        // On a grid that leaves the curvature unknown, nothing is said.
        #expect(!CurveContinuation.curvatureChanges(Self.piece[...], grid: 0.5))
    }

    @Test("a piece too even to show a change is an arc still, and is given back only when asked")
    func evenPiece() throws {
        let chain = Self.even + Self.evenNext
        let alone = try SplineChainTests.fitted(chain, Self.alone)
        let changing = try SplineChainTests.fitted(chain, Self.changing)
        // The piece is an arc as it was; the curve that carries it on, whose own curvature
        // changes by more, is given back to it.
        #expect(alone.fits.count == 2)
        #expect(changing.fits.count == 1)
        #expect(changing.fits.first?.sources == alone.fits.first?.sources)
        #expect(changing.fits.first?.radius == alone.fits.first?.radius)
        let asked = try SplineChainTests.fitted(chain, Self.always)
        #expect(asked.fits.isEmpty)
        #expect(asked.chains.count == 1)
    }

    @Test("a wave of curves is one spline with no arc in it")
    func waveIsOneSpline() throws {
        let wave = ArcShapes.waveCurves(
            origin: P(100, 300), wavelength: 240, amplitude: 60, count: 8, wavesPerCurve: 0.125)
        let fitted = try SplineChainTests.fitted(wave, Self.changing)
        #expect(fitted.fits.isEmpty)
        #expect(fitted.chains.count == 1)
        #expect(fitted.chains.first?.curves == 8)
    }

    // MARK: Across subpaths

    @Test("a curve another stroke carries on is no arc, and each stays the curve it is")
    func acrossStrokes() throws {
        let fitted = try Self.fitted(strokes: [Self.piece, Self.next], Self.changing)
        #expect(fitted.fits.isEmpty)
        #expect(fitted.drawing.counts.spline == 2)
        let before = try Self.fitted(strokes: [Self.piece, Self.next], Self.alone)
        #expect(before.fits.count >= 1)
    }

    @Test("the stroke that carries it on may be drawn towards it")
    func acrossStrokesMeetingEndToEnd() throws {
        let fitted = try Self.fitted(
            strokes: [Self.piece, Self.backward(Self.next)], Self.changing)
        #expect(fitted.fits.isEmpty)
        #expect(fitted.drawing.counts.spline == 2)
    }

    @Test("a stroke that ends somewhere else changes nothing")
    func apartStaysAnArc() throws {
        let by = P(0.5, 0)
        let moved = Self.backward(Self.backward(Self.next)).map { element -> ArcElement in
            guard case .curve(let a, let b, let c, let d) = element else { return element }
            return .curve(a + by, b + by, c + by, d + by)
        }
        let alone = try Self.fitted(strokes: [Self.piece, moved], Self.alone)
        for options in [Self.changing, Self.always] {
            let fitted = try Self.fitted(strokes: [Self.piece, moved], options)
            #expect(fitted.fits.count == 1)
            #expect(
                FittedDrawingTests.described(fitted.drawing)
                    == FittedDrawingTests.described(alone.drawing))
        }
    }

    // MARK: What stays an arc

    @Test("an arc alone, and an arc between lines, are arcs")
    func arcBetweenLines() throws {
        let arc = ArcShapes.bezierArc(
            centre: Self.centre, radius: 50, from: 0, sweep: 90, curves: 1)
        let fillet: [ArcElement] =
            [.line(P(350, 200), P(350, 300))] + arc + [.line(P(300, 350), P(200, 350))]
        for options in [Self.changing, Self.always] {
            let fitted = try SplineChainTests.fitted(fillet, options)
            #expect(fitted.fits.count == 1)
            #expect(fitted.fits.first?.shape == .arc)
        }
    }

    @Test("two arcs of different radii that meet with one tangent are two arcs")
    func compoundCurve() throws {
        // The second arc's centre is on the first's radius through the joint, so they share
        // the tangent there and not the curvature.
        let first = ArcShapes.bezierArc(
            centre: Self.centre, radius: 100, from: 0, sweep: 60, curves: 1)
        let joint = ArcShapes.point(Self.centre, 100, 60)
        let inner = ArcShapes.point(Self.centre, 60, 60)
        let second = ArcShapes.bezierArc(centre: inner, radius: 40, from: 60, sweep: 60, curves: 1)
        #expect(hypot(second[0].start.x - joint.x, second[0].start.y - joint.y) < 1e-9)
        for options in [Self.changing, Self.always] {
            let fitted = try SplineChainTests.fitted(first + second, options)
            #expect(fitted.fits.count == 2)
            #expect(fitted.chains.isEmpty)
            let apart = try Self.fitted(strokes: [first, second], options)
            #expect(apart.fits.count == 2)
        }
    }

    @Test("an arc drawn in two strokes is still one arc")
    func arcInTwoStrokes() throws {
        let whole = ArcShapes.bezierArc(
            centre: Self.centre, radius: 80, from: 10, sweep: 120, curves: 2)
        for options in [Self.changing, Self.always] {
            let fitted = try Self.fitted(strokes: [[whole[0]], [whole[1]]], options)
            #expect(fitted.fits.count == 1)
            if let fit = fitted.fits.first { #expect(abs(fit.sweepDeg - 120) < 0.01) }
        }
    }

    @Test("a circle is a circle whatever leaves it")
    func circleStays() throws {
        let circle = ArcShapes.bezierArc(centre: Self.centre, radius: 50, curves: 4)
        // A curve that leaves the circle at its start with the circle's tangent and curvature.
        let fitted = try Self.fitted(strokes: [circle, Self.leaving(radius: 50)], Self.always)
        #expect(fitted.fits.contains { $0.shape == .circle })
    }

    @Test("two arcs whose radii are nearly one are told apart by the curvature allowed")
    func nearlyOneRadius() throws {
        // Radii 3 per cent apart are within the 5 per cent allowed, and 8 per cent apart are not.
        func compound(_ second: Double) -> [ArcElement] {
            let inner = ArcShapes.point(Self.centre, 100 - second, 60)
            return ArcShapes.bezierArc(
                centre: Self.centre, radius: 100, from: 0, sweep: 60, curves: 1)
                + ArcShapes.bezierArc(centre: inner, radius: second, from: 60, sweep: 60, curves: 1)
        }
        func arcs(_ second: Double, _ allowed: Double) throws -> Int {
            try SplineChainTests.fitted(
                compound(second),
                PDF.ArcFitting(curveContinuation: .always, continuationCurvature: allowed)
            ).fits.count
        }
        #expect(try arcs(97, 0.05) == 0)
        #expect(try arcs(97, 0.01) == 2)
        #expect(try arcs(92, 0.05) == 2)
        #expect(try arcs(92, 0.12) == 0)
        // Each has one curvature from end to end, so `changing` keeps both whatever is allowed.
        let changing = try SplineChainTests.fitted(
            compound(97), PDF.ArcFitting(curveContinuation: .changing, continuationCurvature: 0.5))
        #expect(changing.fits.count == 2)
    }

    @Test("a curve that bends the other way carries nothing on")
    func oppositeBend() throws {
        // Two arcs of one radius on either side of their common tangent: an S.
        let first = ArcShapes.bezierArc(
            centre: Self.centre, radius: 50, from: 0, sweep: 60, curves: 1)
        let other = ArcShapes.point(Self.centre, 100, 60)
        let second = Self.backward(
            ArcShapes.bezierArc(centre: other, radius: 50, from: 180, sweep: 60, curves: 1))
        #expect(
            hypot(second[0].start.x - first[0].end.x, second[0].start.y - first[0].end.y) < 1e-9)
        for options in [Self.changing, Self.always] {
            #expect(try SplineChainTests.fitted(first + second, options).fits.count == 2)
            #expect(try Self.fitted(strokes: [first, second], options).fits.count == 2)
        }
    }

    @Test("of an arc drawn in three strokes only the one carried on is given back")
    func joinedRun() throws {
        let arc = ArcShapes.bezierArc(
            centre: Self.centre, radius: 50, from: -120, sweep: 120, curves: 3)
        let strokes = arc.map { [$0] } + [Self.leaving(radius: 50)]
        // Its curvature does not change, so `changing` keeps the whole arc.
        let changing = try Self.fitted(strokes: strokes, Self.changing)
        #expect(changing.fits.count == 1)
        if let fit = changing.fits.first { #expect(abs(fit.sweepDeg - 120) < 0.01) }
        // `always` gives the last stroke back, and the other two are still one arc.
        let always = try Self.fitted(strokes: strokes, Self.always)
        #expect(always.fits.count == 1)
        if let fit = always.fits.first { #expect(abs(fit.sweepDeg - 80) < 0.01) }
    }

    // MARK: Ends of a subpath

    @Test("a closed subpath's last curve carries its first on, through the closing point")
    func closedSubpath() throws {
        // The subpath starts with the piece and ends, where it began, with the curve of the same
        // ellipse that comes before it.
        let before = JointPrecisionTests.ellipticalArc(
            centre: Self.centre, a: 25, b: 20, from: 0, sweep: 30, curves: 1)
        let elements: [ArcElement] =
            Self.piece + [.line(Self.piece[0].end, before[0].start)] + before
        let alone = try SplineChainTests.fitted(elements, Self.alone, close: true)
        #expect(alone.fits.count == 2)
        // Under `changing` the piece goes and the flatter curve before it is an arc still.
        let changing = try SplineChainTests.fitted(elements, Self.changing, close: true)
        #expect(changing.fits.count == 1)
        #expect(changing.fits.first?.radius == alone.fits.last?.radius)
        let always = try SplineChainTests.fitted(elements, Self.always, close: true)
        #expect(always.fits.isEmpty)
    }

    @Test("a curve drawn with v or y has no handle at one end, and nothing is read there")
    func noHandleOperators() throws {
        // The curvature of such a curve has no limit at that end, so the arc beside it is an arc.
        let arc = ArcShapes.bezierArc(
            centre: Self.centre, radius: 50, from: 0, sweep: 60, curves: 1)
        let (start, end) = (arc[0].start, arc[0].end)
        func n(_ p: P) -> String {
            "\(FittedDrawingTests.number(p.x)) \(FittedDrawingTests.number(p.y))"
        }
        let after = "\(n(P(end.x - 30, end.y + 30))) \(n(P(end.x - 60, end.y + 10))) v"
        let ahead = "\(n(P(start.x + 20, start.y - 60))) m \(n(start)) \(n(start)) y"
        let tail = FittedDrawingTests.operators(arc).split(separator: "m", maxSplits: 1)[1]
        for options in [Self.alone, Self.changing, Self.always] {
            let withV = try FittedDrawingTests.page(
                FittedDrawingTests.operators(arc) + " " + after + " S"
            ).fittedDrawing(options)
            #expect(withV.fits.count == 1)
            let withY = try FittedDrawingTests.page(ahead + String(tail) + " S")
                .fittedDrawing(options)
            #expect(withY.fits.count == 1)
        }
    }

    @Test("a coordinate too large for the index of ends meets nothing, and nothing traps")
    func hugeCoordinate() throws {
        var ends = SubpathEnds()
        for point in [P(.nan, 0), P(.infinity, 0), P(1e30, -1e30)] {
            ends.add(
                SubpathEnds.End(
                    path: 0, subpath: 0, atStart: true,
                    element: .curve(point, point, point + P(1, 1), point + P(2, 0))))
            #expect(ends.meeting(point, within: 0.01, path: 1, subpath: 0, atStart: true).isEmpty)
        }
        // On a page: a curve scaled out of any sheet, beside a piece that is carried on.
        let scale = "1000000000000000000000 0 0 1000000000000000000000 0 0 cm"
        let far = "q \(scale) \(scale) \(FittedDrawingTests.operators(Self.piece)) S Q"
        let near = [Self.piece, Self.next].map { FittedDrawingTests.operators($0) + " S" }
            .joined(separator: "\n")
        for options in [Self.changing, Self.always] {
            let fitted = try FittedDrawingTests.page(near + "\n" + far).fittedDrawing(options)
            #expect(fitted.fits.isEmpty)
        }
    }

    // MARK: The option

    @Test("a noise of nothing, said by the caller, is read as the least noise a file has")
    func noNoise() throws {
        // A file keeps six decimals at best, so a joint is never exact to the last bit.
        let chain = Self.piece + Self.next
        let exact = PDF.ArcFitting(coordinateNoise: 0, curveContinuation: .changing)
        #expect(try SplineChainTests.fitted(chain, exact).fits.isEmpty)
        let rounded = try SplineChainTests.fitted(
            JointPrecisionTests.rounded(chain, to: 0.001), exact)
        #expect(rounded.fits.isEmpty)
    }

    @Test("the option is off by default")
    func option() {
        #expect(PDF.ArcFitting().curveContinuation == .never)
        #expect(PDF.ArcFitting().continuationCurvature == 0.05)
    }
}
