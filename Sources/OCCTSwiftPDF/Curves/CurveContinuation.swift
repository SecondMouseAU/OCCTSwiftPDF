// CurveContinuation.swift
// OCCTSwiftPDF
//
// Whether a run of Bezier curves that one circle fits is an arc, or only a piece of a longer curve
// that happens to be round where it was cut. A writer draws an ellipse or a spline as several
// Bezier curves, and one of them, a few tens of degrees long, lies within the tolerance of a
// circle as easily as an arc does. What tells the two apart is what happens at its ends: an arc
// ends at a corner, on a line, or on a curve of another curvature (a fillet meets what it joins
// with one tangent and two radii), where a piece of a longer curve is carried on by the next
// piece with the same tangent and the same curvature, off the circle.

import Foundation

enum CurveContinuation {
    /// A Bezier curve where it meets a joint, read in the direction of travel through the joint.
    struct Side: Equatable, Sendable {
        /// The unit tangent, along the travel.
        var tangent: SIMD2<Double>
        /// The curvature at the joint, per millimetre, positive where the travel turns left.
        var curvature: Double
        /// The length of the handle at the joint, in millimetres on the paper.
        var reach: Double
    }

    /// `element` at its start or its end, read going forward along it, or backward where
    /// `forward` is false; `nil` for a straight segment and for a curve whose handle at that end
    /// has no length, as the `v` operator leaves at the start and `y` at the end.
    ///
    /// Such a curve has a tangent there (towards the next control point) and no curvature: with
    /// the first two points one, the curvature a parameter `t` from the end is the cross product
    /// of the two other legs over `12 t` times the cube of the first, which has no limit as `t`
    /// goes to nothing. Nothing with a curvature carries it on, so nothing is read there.
    ///
    /// The curvature of a cubic Bezier curve at its start is two thirds of the cross product of
    /// its first two legs over the cube of the first, and likewise at its end.
    static func side(_ element: ArcElement, atStart: Bool, forward: Bool) -> Side? {
        guard case .curve(let a, let b, let c, let d) = element else { return nil }
        let handle = atStart ? b - a : d - c
        let middle = c - b
        let reach = (handle.x * handle.x + handle.y * handle.y).squareRoot()
        guard reach > 1e-9 else { return nil }
        let cross =
            atStart
            ? handle.x * middle.y - handle.y * middle.x
            : middle.x * handle.y - middle.y * handle.x
        let curvature = (2.0 / 3.0) * cross / (reach * reach * reach)
        let tangent = handle / reach
        return forward
            ? Side(tangent: tangent, curvature: curvature, reach: reach)
            : Side(tangent: -tangent, curvature: -curvature, reach: reach)
    }

    /// How far the curvature read at a joint may be off for coordinates rounded to `grid`, per
    /// millimetre: the third control point's distance from the tangent is off by about two
    /// steps, and the handle's length by one and a half.
    static func curvatureSlack(_ side: Side, grid: Double) -> Double {
        grid * (2 / (side.reach * side.reach) + 3 * abs(side.curvature) / side.reach)
    }

    /// Whether `other` carries `piece` on as one curve where they meet, off `circle`.
    ///
    /// `pieceAtStart` and `otherAtStart` say which end of each is at the joint. The two must meet
    /// with one tangent (within what rounding to `grid` explains, and `options.cornerDeg`) and
    /// one curvature (within ``PDF/ArcFitting/continuationCurvature`` of the larger, and what the
    /// rounding does to it), and `other` must leave the circle by more than `tolerance`. Where
    /// the rounding leaves the curvature unknown to within ``undecided`` of itself, nothing is
    /// said and the answer is no, as it is where the fraction allowed is negative or no number.
    /// The layer, colour and width of the two are not asked: a curve is cut where it turns from
    /// a visible line to a hidden one, and the two strokes differ in just those.
    static func carriesOn(
        piece: ArcElement, pieceAtStart: Bool, other: ArcElement, otherAtStart: Bool,
        circle: Circle, tolerance: Double, grid: Double, _ options: PDF.ArcFitting
    ) -> Bool {
        // The travel goes out of the piece and into the other.
        guard let from = side(piece, atStart: pieceAtStart, forward: !pieceAtStart),
            let onto = side(other, atStart: otherAtStart, forward: otherAtStart)
        else { return false }
        let sine = abs(from.tangent.x * onto.tangent.y - from.tangent.y * onto.tangent.x)
        let cosine = from.tangent.x * onto.tangent.x + from.tangent.y * onto.tangent.y
        let turn = atan2(sine, cosine)
        let explained =
            grid > 0
            ? 1.5 * grid
                * (1 / (from.reach * from.reach) + 1 / (onto.reach * onto.reach)).squareRoot()
            : CurveJoints.exact
        guard turn <= min(explained, options.cornerDeg * .pi / 180) else { return false }
        let larger = max(abs(from.curvature), abs(onto.curvature))
        let slack = curvatureSlack(from, grid: grid) + curvatureSlack(onto, grid: grid)
        guard larger > 0, slack <= undecided * larger, options.continuationCurvature >= 0,
            abs(from.curvature - onto.curvature)
                <= options.continuationCurvature * larger + slack
        else { return false }
        return other.samples.contains { abs(circle.deviation(of: $0)) > tolerance }
    }

    /// Whether the curvature of `curves` changes along them, as a circle's does not: the
    /// curvatures at the ends of each differ, from the least to the most, by more than
    /// ``changing`` of the most and what rounding to `grid` does to them.
    ///
    /// A curve drawn as an arc has its circle's curvature at both ends, however roughly the
    /// writer placed the circle. Where the rounding leaves a curvature unknown to within
    /// ``undecided`` of itself the answer is no. A point the subpath repeats among the curves
    /// (``ArcElement/isPoint``) is none of them and is passed over.
    static func curvatureChanges(_ curves: ArraySlice<ArcElement>, grid: Double) -> Bool {
        var least = Double.infinity
        var most = 0.0
        var slack = 0.0
        for curve in curves where !curve.isPoint {
            for atStart in [true, false] {
                guard let end = side(curve, atStart: atStart, forward: true) else { return false }
                least = min(least, abs(end.curvature))
                most = max(most, abs(end.curvature))
                slack = max(slack, curvatureSlack(end, grid: grid))
            }
        }
        return most > 0 && slack <= undecided * most && most - least > changing * most + 2 * slack
    }

    /// How far apart the curvatures at the ends of a run's curves are, as a fraction of the
    /// largest, from which the run's curvature is said to change.
    static let changing = 0.15

    /// The most the rounding may leave the curvature at a joint unknown by, as a share of it,
    /// for the joint to be read at all.
    static let undecided = 0.25

    /// Whether the curves `range` of `elements`, which `circle` fits, are a piece of a longer
    /// curve: at either end a curve carries them on (``carriesOn``), the next one of the subpath
    /// or, at the subpath's own end, one of another subpath that ends there (`ends`).
    ///
    /// Under ``PDF/ArcFitting/Continuation/changing`` the run's own curvature must change along
    /// it as well (``curvatureChanges``); under `never` the answer is no. The points the subpath
    /// repeats at an end of the run, in it or next to it, are passed over: the run's end is its
    /// last curve, and what is next to it is the next element that has length.
    static func isPiece(
        _ elements: [ArcElement], range: Range<Int>, circle: Circle, path: Int, subpath: Int,
        ends: SubpathEnds, grid: Double, _ options: PDF.ArcFitting
    ) -> Bool {
        guard !range.isEmpty, options.curveContinuation != .never else { return false }
        // A caller that says the coordinates have no noise still reads a file of six decimals.
        let grid = max(grid, CoordinateNoise.floor * 12.0.squareRoot())
        if options.curveContinuation == .changing,
            !curvatureChanges(elements[range], grid: grid)
        {
            return false
        }
        let tolerance = ArcRecovery.tolerance(curves: 1, radius: circle.radius, options)
        let meeting = min(max(options.tolerance, 2 * grid), SubpathEnds.cell)
        for atStart in [true, false] {
            let step = atStart ? 1 : -1
            var index = atStart ? range.lowerBound : range.upperBound - 1
            while range.contains(index), elements[index].isPoint { index += step }
            guard range.contains(index) else { continue }
            let piece = elements[index]
            var next = atStart ? range.lowerBound - 1 : range.upperBound
            while next >= 0, next < elements.count, elements[next].isPoint { next -= step }
            var others: [(element: ArcElement, atStart: Bool)] = []
            if next >= 0, next < elements.count {
                others = [(elements[next], !atStart)]
            } else {
                others = ends.meeting(
                    atStart ? piece.start : piece.end, within: meeting, path: path,
                    subpath: subpath, atStart: atStart
                ).map { ($0.element, $0.atStart) }
            }
            for other in others
            where carriesOn(
                piece: piece, pieceAtStart: atStart, other: other.element,
                otherAtStart: other.atStart, circle: circle, tolerance: tolerance, grid: grid,
                options)
            {
                return true
            }
        }
        return false
    }
}
