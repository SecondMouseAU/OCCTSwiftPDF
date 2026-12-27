// ArcComparison.swift
// OCCTSwiftPDF
//
// Spike tooling: how the circles and arcs recovered from a PDF compare with the circles and arcs
// of a reference drawing of the same sheet (a DXF, or a JWW read as one), by coordinates: the
// reference is placed on the paper by the same similarity `compare` fitted, and each fit is matched
// to one of the reference circles and arcs whose circle its points are on (`ArcOnCircle`) and, for
// an arc, that it lies along as seen from the arc's centre (`ArcAlong`): among the arcs whose
// ends its own ends are at, where there are any, the one
// it lies along for the greatest length, of those as long the one whose circle is nearest its own
// in centre and radius, then the one whose angles are most nearly its own.
// Arcs of the reference laid end to end that a fit covers, as seen from their centres, are one
// arc to it (`ArcChains`). On a sheet a driver laid out in whole device units a whole turn has
// the reference circle the layout gives, of those about one centre (`DeviceLayout`).
// Two fits on one stretch of one reference are parted where another reference is free for one.
// What lets a reader doubt a match is beside it: the fits that still share a stretch of one
// reference (`ArcSharing`) and the reference's lines on a fit from chords (`ReferenceSides`).

import Foundation
import SwiftDXF

extension PDF {
    /// A recovered circle or arc paired with the reference circle or arc it stands for.
    public struct ArcMatch: Sendable {
        /// Position in ``FittedDrawing/fits``.
        public var fit: Int
        /// Position in the reference drawing's `entities`.
        ///
        /// Of several arcs laid end to end (``references``), the one the fit lies along for the
        /// greatest length; the radius and centre errors are against this one.
        public var reference: Int
        /// Positions in the reference drawing's `entities` of every arc the fit is paired with,
        /// in order counterclockwise: ``reference`` alone, or two or more arcs of one circle
        /// laid end to end that the fit covers.
        public var references: [Int]
        /// The fit's radius less the reference's, in millimetres on the paper.
        public var radiusError: Double
        /// The distance between the centres, in millimetres on the paper.
        public var centreError: Double
        /// The reference is a whole circle: a `CIRCLE`, or arcs laid end to end that close.
        public var referenceIsCircle: Bool
        /// For two arcs, the larger distance between their start points and between their end
        /// points, in millimetres on the paper; `nil` when either is a whole circle.
        ///
        /// Against several arcs laid end to end, the start is the start of the first and the
        /// end the end of the last.
        public var endpointError: Double?
        /// The fit's radius over the reference's: 1 for the same radius.
        ///
        /// ``radiusError`` is a length, and 0.02 mm is a fifth of a circle of 0.1 mm: this says
        /// what the on-circle tolerance cannot of a small fit (issue 121).
        public var radiusRatio: Double = 1
        /// The number of other fits matched with the same reference that lie along the same
        /// stretch of it: more than half of the shorter of the two stretches is in both.
        ///
        /// Two fits at one place with one reference between them: a stroke drawn twice, or the
        /// real circle and a polygon round it that was read as a circle (issue 115). Pieces of
        /// one long arc are matched with one reference too, and lie end to end along it: they
        /// share no more than their ends and are not counted. Nor is a fit the reference has a
        /// copy of its circle or arc for, where it draws that twice or more. Two different
        /// fits are counted only where they could not be parted: the reference has no other
        /// circle or arc without a fit that either is as well on, within 0.05 mm (issue
        /// 127). A circle or arc the reference draws twice is one place: a fit on one copy
        /// and a different fit on the other are counted.
        public var sharing: Int = 0
        /// The share of the fit that lies along its reference, from 0 to 1: the angles of the
        /// fit's ends and middle about the reference's centre, against the reference's angles.
        ///
        /// 1 against a whole circle. The pairing asks for half of the shorter of the two, or
        /// all of the fit but the noise of an end, as seen from there
        /// (``lies(_:along:onCircle:)``). Under a half it is a fit that covers half of a
        /// shorter arc, a piece that runs past an end by that noise, or a fit whose
        /// reference is placed off it by more than its radius, which is seen from the placed
        /// centre somewhere else and is along its reference by its own angles (issue 126).
        public var along: Double = 1
        /// The fit's radius less the reference's in device steps of the page, for a fitted
        /// circle on a whole circle of the reference where the page has a device step
        /// (``ArcComparison/deviceStep``); `nil` for any other.
        public var radiusErrorSteps: Double?
        /// The fit is a whole turn of curves drawn as the sheet's layout in device units
        /// draws its reference (``DeviceLayout/follows(drawn:reference:)``).
        ///
        /// Its radius is then the driver's and not an error of the reader, however far under
        /// the reference's it is.
        public var followsLayout = false

        /// How many times the reference's radius a fit's may be, or the reference's the
        /// fit's, before the radius lets a reader doubt the match.
        public static let radiusDoubtBound = 2.0

        /// Whether the radius lets a reader doubt the match: ``radiusRatio`` is over
        /// ``radiusDoubtBound`` or under one over it, and the fit is not a whole turn drawn
        /// as its sheet's layout in device units draws its reference (``followsLayout``).
        ///
        /// A driver's circle of one unit is drawn at half a unit for a reference of 1 to 2
        /// units, which is a quarter to a half of it and the circle the PDF has (issue
        /// 140).
        public var radiusIsDoubtful: Bool {
            let past =
                radiusRatio > Self.radiusDoubtBound || radiusRatio < 1 / Self.radiusDoubtBound
            return past && !followsLayout
        }
    }

    /// A circle or arc of the reference, placed on the paper.
    public struct ReferenceRound: Sendable {
        /// Position in the reference drawing's `entities`.
        public var index: Int
        public var center: DXF.Point
        public var radius: Double
        /// Counterclockwise from the first to the second, in degrees; `nil` for a whole circle.
        public var spanDeg: [Double]?
    }

    /// Recovered circles and arcs against the reference's.
    public struct ArcComparison: Sendable {
        /// Matched pairs: the centres and the radii agree within the bound asked for, every point
        /// of the fit is within ``onCircleTolerance`` of the reference's circle, and the fit
        /// lies along a reference arc as seen from the arc's centre.
        public var matches: [ArcMatch]
        /// Positions in ``FittedDrawing/fits`` of circles centred on a `POINT` of the reference.
        ///
        /// Jw_cad prints each point as a small circle, so these are circles the PDF has and the
        /// reference holds as points. The centre is within ``onCircle`` of the point, which is
        /// what a reference is placed apart by: the bound is the reach of the search for
        /// circles and is not asked of a point (issue 111).
        public var pointMarkers: [Int]
        /// Positions in ``FittedDrawing/fits`` of fits with no such reference circle or arc.
        ///
        /// A fit the reference does not have, so possibly a circle that was never there.
        public var unmatchedFits: [Int]
        /// Circles and arcs in the reference.
        public var referenceCount: Int
        /// For each fit, in order, the fraction of points along it that lie within 0.1 mm (on the
        /// paper) of any geometry of the reference, whatever its type: near 1 for a circle the
        /// reference draws as a polyline or a spline, near 0 for one it does not have.
        public var support: [Double]
        /// The reference's circles and arcs no fit matched, placed on the paper.
        public var unmatchedReference: [ReferenceRound]
        /// The bound used, in millimetres on the paper: how far the centre and the radius of a
        /// reference circle or arc could be from a fit's for the two to be compared at all.
        public var bound: Double
        /// How far a point of a fit could be from its reference's circle, in millimetres on the
        /// paper.
        ///
        /// One kind of fit may be farther: on a sheet with a ``layout``, a whole turn of
        /// curves on the `CIRCLE` the layout gives for its radius, which is asked
        /// ``DeviceLayout/farthestUnits`` device units where that is more than this.
        public var onCircle: Double = PDF.onCircleTolerance
        /// For each fit, in order, the straight sides the reference has on its circle.
        ///
        /// Asked of a fit that came from chords (``ArcFit/input`` is `lines`), and
        /// ``ReferenceSides/none`` for any other. A fit from chords whose chords the reference
        /// has as `LINE`s is a polygon in the reference, whatever circle it is matched with
        /// (issue 115). Empty in a comparison that was not made by
        /// ``compareArcs(_:with:placedBy:within:onCircle:)``.
        public var sides: [ReferenceSides] = []
        /// The device step of the page that the comparison was given, in millimetres on the
        /// paper; 0 for none.
        public var deviceStep: Double = 0
        /// The layout in whole device units that the sheet's whole turns of curves show, or
        /// `nil` where they show none or no step was given.
        public var layout: DeviceLayout?
        /// For each fit, in order, how many circles and arcs of the reference are within the
        /// reach of the search: the centre within ``bound`` of the fit's and the radius
        /// within ``bound`` of the fit's.
        ///
        /// These are the circles and arcs the fit was measured against at all, whether or
        /// not it is on one. None says that the reference has no circle or arc there for
        /// the fit to be, as placed (issue 149: ``unmatchedClasses(of:on:)``). Empty in a
        /// comparison that was not made by ``compareArcs(_:with:placedBy:within:onCircle:)``.
        public var inReach: [Int] = []
        /// For each fit, in order, how many circles the reference draws as something else
        /// are within the same reach: an `ELLIPSE` whose axes are equal within a thousandth,
        /// and the bulged segments of its polylines.
        ///
        /// No fit is paired with these, and ``inReach`` does not count them; a fit that has
        /// one in reach is not a circle the reference lacks. Empty in a comparison that was
        /// not made by ``compareArcs(_:with:placedBy:within:onCircle:)``.
        public var otherRoundsInReach: [Int] = []
    }

    /// Match the circles and arcs of `fitted` (from a page of the PDF) with those of `reference`,
    /// which `location` (``Comparison/placement`` from `compare(_:with:)` on the same two drawings)
    /// placed on the paper.
    ///
    /// A fit may match a reference circle or arc whose centre and radius are within `bound`
    /// millimetres on the paper of its own, whose circle every point of the fit is within
    /// `tolerance` of (``farthest(of:fromCircleAt:radius:)``) and, where the reference is an
    /// arc, that the fit lies along. That is asked from the arc's centre, which is exact where
    /// a short fit's own centre is loose, and not by the fit's own angles, which can meet
    /// those of an arc the fit lies past the end of and miss those of the arc it is on (issue
    /// 126): half of the shorter of the two is in both, or no more than the noise of an end
    /// of the fit is outside the arc and no farther than that from it, or the fit is within
    /// `tolerance` of the arc along its circle
    /// and has half of the shorter by its own angles, which is the arc itself with the
    /// reference placed off by more than the fit's radius. A fitted circle is asked the
    /// first two of an arc and not the third, having every angle about its own centre.
    /// `tolerance` is ``onCircleTolerance`` unless given: a caller
    /// whose reference is placed worse than the sheets that figure was measured on widens it.
    /// Of those, which may be on several circles, the choice is first among the arcs whose
    /// two ends the fit's two ends are at, each within ``endNoise``, where there is one or
    /// more: such an arc is the fit's own as far as ends can say, and a short fit's own
    /// angles and centre, which the rest of the order goes by, say less (issue 122). Ends
    /// that near do not show it of a fit or an arc little longer than the noise, so such an
    /// arc must also be on the circle the fit's points are nearest, within
    /// ``ownCircleTolerance`` of the least any candidate is off, and have more than half of
    /// itself under the fit and more than half of the fit within it as seen from its
    /// centre. A whole circle of the reference is not among them, nor an `ARC` of a whole
    /// turn, whose two ends are one point, and a fitted circle has no ends to
    /// ask. Where no arc is so, the choice is among all. Among those, the fit is paired
    /// with the one it lies
    /// along for the greatest length, measured on the fit; of those within
    /// ``sharedLengthTolerance`` of the greatest, with one of the circle nearest its own in
    /// centre and radius; of the arcs of that circle, with the one whose angles correspond
    /// best to its own (the angles in both over the angles in either); and of those that
    /// correspond alike, with the first in the file. So the nearest circle decides where two
    /// circles have as much of the fit, as for a fitted circle on two circles about one
    /// centre, and not where its arc is somewhere else by more than that figure of the fit's
    /// length (issue 110). The figure is a length and no share of the fit: of a fit no longer
    /// than it every reference it touches has as much, and the nearest circle decides whatever
    /// the angles, as it did before (``sharedLengthTolerance`` has why). A reference `ARC`
    /// whose two angles are equal is a whole turn.
    ///
    /// `bound` is the reach of the search and no measure of a match. A fit no wider than
    /// `tolerance` is within it of every circle through any of its points, and a fit up to
    /// twice as wide of every circle through its middle, so the reach is most of what says
    /// which circle such a fit may have, and a wider one gives it circles of several times its
    /// radius (issue 121): `okf/experiments/option-1-spike.md`, "The reach of the search", has
    /// what 1, 2 and 5 mm let in. A fitted circle with no reference circle or arc is on a reference
    /// `POINT` where its centre is within `tolerance` of the point, whatever the reach.
    ///
    /// A reference may draw as two or more arcs laid end to end what the PDF draws as one. Arcs
    /// of one circle that meet end to end (``endJoinTolerance``) and that the fit covers, lying
    /// along more than half of each as seen from that arc's centre (issue 134: by its own
    /// angles a fit with a loose centre covers an arc it is beside, and a fitted circle
    /// every arc), are paired with as one arc: ``ArcMatch/references`` holds
    /// them all, the end error is measured from the start of the first and the end of the last,
    /// and each of them has a fit. Where they close a circle the reference is a whole circle.
    /// An arc the fit does not cover is on its own, as an arc that meets no other is.
    ///
    /// Each fit has one reference; the matching is not one to one the other way: a reference
    /// arc that two fits lie on is matched by both, and each one's end error is measured against
    /// the whole reference arc. Two fits that lie along the same stretch of one reference
    /// (``ArcMatch/sharing``) are parted where the reference has another place for one of
    /// them (issue 127): a circle or arc the fit could have been paired with that no fit
    /// has, on it or on a copy of it where the reference draws it twice. A fit may be given
    /// it where its end error there, or where it has none on one of the two how far it is
    /// off the circle, is no more than 0.05 mm worse. Of all the fits of the sheet that may
    /// be given a place, the one that gets least worse is given its place first, of two
    /// alike the one with the smaller end error on its new place (issue 122), and of two
    /// alike in that the one whose centre, radius and angles come first as numbers, so the order
    /// of the fits says nothing; a fit whose partner has moved, or whose place has been
    /// given, stays. No fit loses its reference by this and a fit moves once. Fits that
    /// are one stroke drawn twice are not parted from one another: they move together, to
    /// a place each may have, or stay. A reference that a moved fit leaves has the other
    /// fit; where the moved fit had two arcs laid end to end and the other fit only one of
    /// them, the second arc is left without a fit, is among
    /// ``ArcComparison/unmatchedReference``, and is given to no other fit by this step.
    ///
    /// Being matched says that a fit is on the circle of its reference and little more of a
    /// small fit or of one from chords, so a match carries what lets a reader doubt it (issues
    /// 115 and 121): ``ArcMatch/radiusRatio``, ``ArcMatch/sharing`` (two fits still on one
    /// stretch of one reference after the parting), ``ArcMatch/along`` (how much of the fit
    /// is within the reference's angles from the reference's centre) and
    /// ``ArcComparison/sides`` (the reference's `LINE`s on a fit from chords: a polygon
    /// there).
    ///
    /// Every fit is tried against every reference circle and arc, so the cost is the product
    /// of their numbers: this is spike tooling, not for a sheet of tens of thousands. To that
    /// ``ArcMatch/sharing`` adds the pairs of fits whose stretches of one reference meet (fits
    /// laid end to end cost a neighbour or two each, and strokes drawn over one another the
    /// square of their number; they are found twice, before the fits are parted and after),
    /// and ``ArcComparison/sides`` the reference's lines in the box of each fit from chords.
    public static func compareArcs(
        _ fitted: FittedDrawing, with reference: DXF.Drawing, placedBy location: Placement,
        within bound: Double = 0.5, onCircle tolerance: Double = PDF.onCircleTolerance
    ) -> ArcComparison {
        compareArcs(
            fitted, with: reference, placedBy: location, within: bound, onCircle: tolerance,
            deviceStep: 0)
    }

    /// Match the circles and arcs of `fitted` with those of `reference` as
    /// ``compareArcs(_:with:placedBy:within:onCircle:)`` does, on a page whose device step is
    /// `deviceStep` millimetres on the paper (``Page/deviceStep``; 0 for none).
    ///
    /// With a step, a fitted circle matched with a whole circle of the reference has its
    /// radius error in steps as well (``ArcMatch/radiusErrorSteps``), and the sheet's whole
    /// turns of curves are asked whether they show a layout in whole device units
    /// (``DeviceLayout``, ``ArcComparison/layout``): a driver that draws each circle at a
    /// whole number of units less a half, up to a unit and a half inside the reference's
    /// (issue 140). On such a sheet a whole turn may be nearer the next reference circle in
    /// than its own, so of the reference's whole circles about one centre, within
    /// `tolerance`, those the layout does not give for the turn's radius are left out where
    /// it gives exactly one, but never one of the turn's own radius within
    /// ``DeviceLayout/onHalf`` of a unit, which is an accurately drawn circle's; and a match
    /// says whether the turn is drawn as the layout draws its reference
    /// (``ArcMatch/followsLayout``), which is then no error of the reader's.
    ///
    /// A step changes which reference a fit has, and whether it has one, in two ways and
    /// only for whole turns of curves on a sheet that shows a layout. The leaving out above
    /// can give a turn another of the circles about its centre. And a turn is also on the
    /// `CIRCLE` the layout gives for its radius where its centre is no farther from the
    /// circle's, and its radius no farther from the circle's, than
    /// ``DeviceLayout/farthestUnits`` units together (and no more than `bound`), which
    /// matters where that is more than `tolerance`: with the default tolerance, on a grid
    /// coarser than 0.08 mm (issue 151; on the paired sheets eleven turns gain a reference
    /// by it and two change theirs). On a sheet that shows no layout, and for every fit
    /// that is not a whole turn of curves, the pairing is the one made with no step.
    public static func compareArcs(
        _ fitted: FittedDrawing, with reference: DXF.Drawing, placedBy location: Placement,
        within bound: Double, onCircle tolerance: Double, deviceStep: Double
    ) -> ArcComparison {
        let placement = Similarity(
            scale: location.scale, rotation: location.rotationDeg * .pi / 180,
            tx: location.translationX, ty: location.translationY)
        struct Round {
            /// Position in `rounds`.
            var position: Int
            var index: Int
            var centre: DXF.Point2
            var radius: Double
            /// Counterclockwise from `start` to `end`, in degrees; `nil` for a whole circle.
            var span: (start: Double, end: Double)?
        }
        var rounds: [Round] = []
        var points: [DXF.Point2] = []
        for (index, entity) in reference.entities.enumerated() {
            switch entity {
            case .point(let p, _, _):
                points.append(placement.apply(DXF.Point2(p.x, p.y)))
            case .circle(let c, let r, _, _):
                rounds.append(
                    Round(
                        position: rounds.count, index: index,
                        centre: placement.apply(DXF.Point2(c.x, c.y)),
                        radius: r * placement.scale, span: nil))
            case .arc(let c, let r, let a, let b, _, _):
                let turn = placement.rotation * 180 / .pi
                rounds.append(
                    Round(
                        position: rounds.count, index: index,
                        centre: placement.apply(DXF.Point2(c.x, c.y)),
                        radius: r * placement.scale,
                        span: (Page.normalised(a + turn), Page.normalised(b + turn))))
            default: break
            }
        }
        // The reference's arcs that lie end to end on one circle: `chained[i]` is where the
        // round at `i` is in `chains`, and `links[j]` the round of the arc at `j` there.
        var chained: [Int?] = []
        var links: [Round] = []
        for round in rounds {
            chained.append(round.span == nil ? nil : links.count)
            if round.span != nil { links.append(round) }
        }
        let chains = ArcChains(
            links.map { round in
                let span = round.span.map { ArcSpan(from: $0.start, to: $0.end) } ?? .whole
                return ArcChains.Arc(centre: round.centre, radius: round.radius, span: span)
            })

        func endPoint(_ centre: DXF.Point2, _ radius: Double, _ deg: Double) -> DXF.Point2 {
            let angle: Double = deg * Double.pi / 180
            let x: Double = centre.x + radius * cos(angle)
            let y: Double = centre.y + radius * sin(angle)
            return DXF.Point2(x, y)
        }
        func endPoint(of fit: ArcFit, _ deg: Double) -> DXF.Point2 {
            let point = fit.point(atDeg: deg)
            return DXF.Point2(point.x, point.y)
        }

        // Points every 0.1 mm along each fit, against all of the reference's geometry.
        let index = SegmentIndex(segments(reference, transform: placement), cell: 1)
        let support: [Double] = fitted.fits.map {
            Self.support(
                centre: DXF.Point2($0.center.x, $0.center.y), radius: $0.radius,
                startDeg: $0.startDeg, sweepDeg: $0.sweepDeg, in: index)
        }

        /// For two arcs, the larger distance between their starts and between their ends.
        func endError(_ fit: ArcFit, _ round: Round) -> Double? {
            guard fit.shape == .arc, let span = round.span else { return nil }
            let fitStart = endPoint(of: fit, fit.startDeg)
            let fitEnd = endPoint(of: fit, fit.endDeg)
            let refStart = endPoint(round.centre, round.radius, span.start)
            let refEnd = endPoint(round.centre, round.radius, span.end)
            return max(fitStart.distance(to: refStart), fitEnd.distance(to: refEnd))
        }
        /// For an arc against reference arcs laid end to end, the larger distance between its
        /// start and the start of the first and between its end and the end of the last.
        func endError(_ fit: ArcFit, _ run: ArcChains.Run) -> Double? {
            guard fit.shape == .arc, !run.closed, let first = run.arcs.first,
                let last = run.arcs.last
            else { return nil }
            let fitStart = endPoint(of: fit, fit.startDeg)
            let fitEnd = endPoint(of: fit, fit.endDeg)
            let refStart = chains.arcs[first].point(after: 0)
            let refEnd = chains.arcs[last].point(after: chains.arcs[last].span.sweep)
            return max(fitStart.distance(to: refStart), fitEnd.distance(to: refEnd))
        }
        /// The angles a fit covers.
        func angles(of fit: ArcFit) -> ArcSpan {
            fit.shape == .arc ? ArcSpan(from: fit.startDeg, to: fit.endDeg) : .whole
        }
        /// The length of the fit that lies along a reference of the angles `span`, in
        /// millimetres on the paper, and how well their angles correspond, from 0 to 1.
        ///
        /// The length is measured on the fit's own circle, so that it says the same of two
        /// references of different radii.
        func common(_ fit: ArcFit, _ span: ArcSpan) -> (length: Double, angles: Double) {
            let fitSpan = angles(of: fit)
            let length: Double = fitSpan.shared(with: span) * Double.pi / 180 * fit.radius
            return (length, fitSpan.correspondence(with: span))
        }
        /// How far the circle of `round` is from the fit's: the distance between the centres
        /// and the difference of the radii together.
        func apart(_ fit: ArcFit, _ round: Round) -> Double {
            DXF.Point2(fit.center.x, fit.center.y).distance(to: round.centre)
                + abs(fit.radius - round.radius)
        }
        /// What a fit may be paired with: a circle or an arc of the reference, or two or more
        /// of its arcs laid end to end that the fit covers.
        struct Option {
            /// The circle or arc, or of several arcs the one the fit lies along for the
            /// greatest length.
            var round: Round
            /// The arcs laid end to end, where there are two or more.
            var run: ArcChains.Run?
            var common: (length: Double, angles: Double)
            /// How far its circle is from the fit's in centre and radius together.
            var apart: Double
            /// The farthest any point of the fit is from its circle.
            var off: Double
            /// Where it is among the options of its fit.
            var number: Int = 0
            /// The end error of the fit on it, where both are arcs.
            var ends: Double?
            /// A whole circle: a `CIRCLE`, or arcs laid end to end that close.
            var isWhole: Bool { round.span == nil || run?.closed == true }
        }
        /// The end error of a fit on an option: against its arcs laid end to end, or its arc.
        func endError(_ fit: ArcFit, _ option: Option) -> Double? {
            if let run = option.run { return endError(fit, run) }
            return endError(fit, option.round)
        }
        /// The options among `group`, circles and arcs in the order of the file: each is one
        /// alone, but arcs laid end to end that the fit covers are one together.
        func options(_ fit: ArcFit, among group: [Round], off: [Double]) -> [Option] {
            let fitSpan = angles(of: fit)
            // The runs of each chain met, asked once, and for each arc of the chain the run
            // it is in; a run is offered where its first arc in the file is met.
            var runs: [Int: (list: [ArcChains.Run], at: [Int?], offered: Set<Int>)] = [:]
            var found: [Option] = []
            func alone(_ round: Round, _ off: Double) -> Option {
                let span = round.span.map { ArcSpan(from: $0.start, to: $0.end) } ?? .whole
                return Option(
                    round: round, run: nil, common: common(fit, span), apart: apart(fit, round),
                    off: off)
            }
            for (round, off) in zip(group, off) {
                guard let arc = chained[round.position], let chain = chains.chainOf[arc] else {
                    found.append(alone(round, off))
                    continue
                }
                if runs[chain] == nil {
                    // Seen from the centre of each arc, which the arcs of one circle have in
                    // common to the last digit or nearly: one walk of the fit for each centre.
                    var from: (centre: DXF.Point2, span: ArcSpan)?
                    let list = chains.runs(of: chain) { member in
                        let centre = chains.arcs[member].centre
                        if let from, from.centre.x == centre.x, from.centre.y == centre.y {
                            return from.span
                        }
                        let span = ArcStretch.span(of: fit, about: centre)
                        from = (centre, span)
                        return span
                    }
                    var at: [Int?] = Array(repeating: nil, count: chains.chains[chain].arcs.count)
                    for (number, run) in list.enumerated() {
                        for member in run.arcs { at[chains.placeOf[member]] = number }
                    }
                    runs[chain] = (list, at, [])
                }
                guard let number = runs[chain]?.at[chains.placeOf[arc]],
                    let run = runs[chain]?.list[number]
                else {
                    found.append(alone(round, off))
                    continue
                }
                guard runs[chain]?.offered.insert(number).inserted == true else { continue }
                // Of the arcs of the run, the one the fit lies along for the greatest length,
                // and of those as long the first in the file.
                var most = arc
                var length: Double = -1
                for member in run.arcs {
                    let shared = fitSpan.shared(with: chains.arcs[member].span)
                    if shared > length || (shared == length && member < most) {
                        length = shared
                        most = member
                    }
                }
                found.append(
                    Option(
                        round: links[most], run: run, common: common(fit, run.span),
                        apart: apart(fit, links[most]), off: off))
            }
            for number in found.indices { found[number].ends = endError(fit, found[number]) }
            return found
        }

        /// Whether `option` is the fit's own arc as far as its ends and its points can say.
        ///
        /// Three things are asked. Its two ends are within ``endNoise`` of the fit's two
        /// ends. No other option's circle has the fit's points nearer by more than
        /// ``ownCircleTolerance``, `nearest` being the least any option is off: the points
        /// of a short fit say which circle it is on where its centre does not, and a tiny
        /// arc of another circle beside a piece of a long arc has ends as near. And more
        /// than half of the arc is under the fit and more than half of the fit within the
        /// arc, as seen from the arc's centre: an arc much shorter or much longer than a fit
        /// of the length of the noise has ends as near too. An `ARC` of a whole turn is not
        /// asked: its two ends are one point.
        func isOwn(_ option: Option, of fit: ArcFit, nearest: Double) -> Bool {
            guard let ends = option.ends, ends <= Self.endNoise,
                option.off <= nearest + Self.ownCircleTolerance
            else { return false }
            let drawn =
                option.run?.span
                ?? option.round.span.map { ArcSpan(from: $0.start, to: $0.end) } ?? .whole
            guard drawn.sweep < 360 else { return false }
            let seen = ArcStretch.span(of: fit, about: option.round.centre)
            let both: Double = seen.shared(with: drawn)
            return both > drawn.sweep / 2 && both > seen.sweep / 2
        }

        // How many times the reference has each circle and arc.
        let copies = Self.copyGroups(
            of: rounds.map { round in
                (round.centre, round.radius, round.span.map { ArcSpan(from: $0.start, to: $0.end) })
            })
        /// A fit that has a reference: where it is in the fits, what it may have, and which
        /// of those it has.
        struct Pick {
            var position: Int
            var found: [Option]
            var chosen: Int
        }
        var picks: [Pick] = []
        var unmatched: [Int] = []
        var markers: [Int] = []
        // What each fit may be paired with, before any is chosen.
        var offered: [[Option]] = []
        // How many circles and arcs of the reference each fit was measured against.
        var inReach: [Int] = []
        /// Whether the layout in device units is asked of `fit`: a whole turn of curves. A
        /// circle from chords is not drawn in the driver's box.
        func isTurn(_ fit: ArcFit) -> Bool { fit.shape == .circle && fit.input == .curves }
        /// The circles and arcs of the reference that `fit` may be paired with, in the
        /// order of the file, how far it is off the circle of each, and how many are
        /// within the reach of the search.
        ///
        /// With a layout, a whole turn of curves may also be on a `CIRCLE` that the layout
        /// gives for its radius, where the distance between the two centres and the
        /// difference of the two radii come to no more than
        /// ``DeviceLayout/farthestUnits`` units together, and no more than `bound`
        /// (issue 151).
        func reachable(
            _ fit: ArcFit, layout: DeviceLayout?
        ) -> (rounds: [Round], offs: [Double], reached: Int) {
            let centre = DXF.Point2(fit.center.x, fit.center.y)
            var candidates: [Round] = []
            var offs: [Double] = []
            var reached = 0
            let wide: Double = layout.map { min(DeviceLayout.farthestUnits * $0.step, bound) } ?? 0
            for round in rounds {
                let centreError = centre.distance(to: round.centre)
                let radiusError = abs(fit.radius - round.radius)
                guard centreError <= bound, radiusError <= bound else { continue }
                reached += 1
                // The fit's own points say whether it is on this circle: a short arc fixes its
                // centre and radius only loosely, and a neighbour of a long one can be as near
                // as the bound asks in both.
                let off = Self.farthest(of: fit, fromCircleAt: round.centre, radius: round.radius)
                if off > tolerance {
                    // A driver's turn is drawn up to a unit and a half inside its circle
                    // and in a box of whole units, so it is asked in units of its own.
                    // The centre and the radius are asked, and not the farthest point: a
                    // small ring wholly outside a circle has every point near it.
                    guard let layout, centreError + radiusError <= wide, round.span == nil,
                        layout.follows(drawn: fit.radius, reference: round.radius)
                    else { continue }
                }
                // And where on the circle it is, for an arc of the reference, is asked from
                // that arc's centre and not by the fit's own angles, for the same reason.
                if let span = round.span,
                    !Self.lies(
                        fit, alongArcAbout: round.centre, radius: round.radius,
                        ArcSpan(from: span.start, to: span.end), within: tolerance)
                {
                    continue
                }
                candidates.append(round)
                offs.append(off)
            }
            return (candidates, offs, reached)
        }
        let others = ReferenceRoundEntity.all(of: reference, placedBy: placement)
        var otherRoundsInReach: [Int] = []
        for fit in fitted.fits {
            let found = reachable(fit, layout: nil)
            offered.append(options(fit, among: found.rounds, off: found.offs))
            inReach.append(found.reached)
            let centre = DXF.Point2(fit.center.x, fit.center.y)
            otherRoundsInReach.append(
                others.filter {
                    centre.distance(to: $0.centre) <= bound
                        && abs(fit.radius - $0.radius) <= bound
                }.count)
        }
        // The layout that the sheet's whole turns of curves show, if any.
        let layout = DeviceLayout.shown(
            step: deviceStep,
            turns: zip(fitted.fits, offered).filter { isTurn($0.0) }.map { fit, found in
                (fit.radius, found.filter(\.isWhole).map(\.round.radius))
            })
        // Where the layout's own measure of a turn is wider than the tolerance, the turns
        // are asked again with it. The layout is the one the tolerance showed.
        if let layout, min(DeviceLayout.farthestUnits * layout.step, bound) > tolerance {
            for (position, fit) in fitted.fits.enumerated() where isTurn(fit) {
                let found = reachable(fit, layout: layout)
                offered[position] = options(fit, among: found.rounds, off: found.offs)
            }
        }
        for (position, fit) in fitted.fits.enumerated() {
            let centre = DXF.Point2(fit.center.x, fit.center.y)
            // The fit may be on several circles of the reference within the noise, and each
            // may hold several arcs, in the order of the file here.
            var found = offered[position]
            // On a sheet laid out in device units a whole turn is drawn inside its own
            // circle, and may be nearer the next one in: of the reference's whole circles
            // about one centre, those the layout does not give are no option beside one it
            // gives (``DeviceLayout``).
            // That is done only where the layout says which: one circle about the centre
            // follows it, and the one left out neither follows it nor has the turn's own
            // radius, as an accurately drawn circle's reference has.
            if let layout, isTurn(fit) {
                let given = found.filter {
                    $0.isWhole && layout.follows(drawn: fit.radius, reference: $0.round.radius)
                }
                let accurate: Double = DeviceLayout.onHalf * layout.step
                found.removeAll { option in
                    guard option.isWhole,
                        !layout.follows(drawn: fit.radius, reference: option.round.radius),
                        abs(option.round.radius - fit.radius) > accurate
                    else { return false }
                    let about = given.filter {
                        $0.round.centre.distance(to: option.round.centre) <= tolerance
                    }
                    return about.count == 1
                }
            }
            for number in found.indices { found[number].number = number }
            // An arc of the reference whose two ends the fit's two ends are within the noise
            // of an end of is the fit's own as far as ends can say, and the choice is among
            // such arcs where there is one: a short fit's own angles and its centre say less
            // (issue 122). Ends that near say little of a fit or an arc not much longer than
            // the noise, so the arc is also asked what the fit's points say (`isOwn`).
            let nearest: Double = found.map(\.off).min() ?? 0
            let own = found.filter { isOwn($0, of: fit, nearest: nearest) }
            let pool = own.isEmpty ? found : own
            // Among those the fit stands for the one
            // it lies along for the greatest length, whichever circle that is on: the nearest
            // circle may have its arc somewhere else. Of those as long, give or take the noise
            // of an end (which is every one, for a fit shorter than that noise), it stands for
            // one of the circle nearest its own in centre and radius;
            // of the arcs of that circle, for the one whose angles are most nearly its own; and
            // of those that correspond alike, for the first in the file. Arcs laid end to end
            // that the fit covers count as one arc, since the reference may draw in pieces what
            // the PDF draws whole.
            let longest = pool.map(\.common.length).max() ?? 0
            let along = pool.filter { $0.common.length >= longest - Self.sharedLengthTolerance }
            guard let nearest = along.min(by: { $0.apart < $1.apart }) else {
                if fit.shape == .circle,
                    points.contains(where: { $0.distance(to: centre) <= tolerance })
                {
                    markers.append(position)
                } else {
                    unmatched.append(position)
                }
                continue
            }
            let group = along.filter {
                $0.round.centre.distance(to: nearest.round.centre) <= Self.sameCircleTolerance
                    && abs($0.round.radius - nearest.round.radius) <= Self.sameCircleTolerance
            }
            let closest = group.map(\.common.angles).max() ?? 0
            let best = group.first { $0.common.angles >= closest - 1e-12 } ?? nearest
            picks.append(Pick(position: position, found: found, chosen: best.number))
        }
        /// The positions in the reference drawing's `entities` of what `option` is.
        func references(of option: Option) -> [Int] {
            option.run.map { $0.arcs.map { links[$0].index } } ?? [option.round.index]
        }
        /// The group of copies of each circle or arc that `option` is, in ascending order.
        func groups(of option: Option) -> [Int] {
            let positions = option.run.map { $0.arcs.map { links[$0].position } }
            return Set((positions ?? [option.round.position]).map { copies.group[$0] }).sorted()
        }
        /// The stretch of its reference the fit of `pick` lies along.
        func stretch(of pick: Pick) -> ArcStretch {
            let option = pick.found[pick.chosen]
            return ArcStretch(
                of: fitted.fits[pick.position], references: references(of: option),
                places: groups(of: option), about: option.round.centre,
                copies: copies.count[option.round.position])
        }
        var stretches: [ArcStretch] = picks.map { stretch(of: $0) }
        // Two fits on one stretch of one reference, where one of them may have a reference
        // that no fit has: that one is given it (``ArcParting`` has which, and when).
        let moves = ArcParting.moves(
            stretches, taken: Set(stretches.flatMap(\.places))
        ) { place in
            let pick = picks[place]
            let has = pick.found[pick.chosen]
            return pick.found.filter { $0.number != pick.chosen }.map { option in
                let worse: Double
                if let before = has.ends, let after = option.ends {
                    worse = after - before
                } else {
                    worse = option.off - has.off
                }
                let span =
                    option.run?.span
                    ?? option.round.span.map { ArcSpan(from: $0.start, to: $0.end) } ?? .whole
                return ArcParting.Place(
                    number: option.number, groups: groups(of: option), worse: worse,
                    ends: option.ends ?? Double.infinity,
                    key: [
                        option.round.centre.x, option.round.centre.y, option.round.radius,
                        span.start, span.sweep,
                    ])
            }
        }
        for move in moves {
            picks[move.fit].chosen = move.number
            stretches[move.fit] = stretch(of: picks[move.fit])
        }
        // What has a fit, once the fits are parted: a fit that moved off two arcs laid end
        // to end leaves the one no other fit has without any.
        var matchedReference = Set<Int>()
        for pick in picks { matchedReference.formUnion(references(of: pick.found[pick.chosen])) }
        var matches: [ArcMatch] = []
        var matchedCentre: [Int: DXF.Point2] = [:]
        for (place, pick) in picks.enumerated() {
            let position = pick.position
            let fit = fitted.fits[position]
            let centre = DXF.Point2(fit.center.x, fit.center.y)
            let chosen = pick.found[pick.chosen]
            let round = chosen.round
            matches.append(
                ArcMatch(
                    fit: position, reference: round.index, references: references(of: chosen),
                    radiusError: fit.radius - round.radius,
                    centreError: centre.distance(to: round.centre),
                    referenceIsCircle: round.span == nil || chosen.run?.closed == true,
                    endpointError: chosen.ends,
                    radiusRatio: round.radius > 0 ? fit.radius / round.radius : .infinity))
            if deviceStep > 0, fit.shape == .circle, chosen.isWhole {
                matches[matches.count - 1].radiusErrorSteps =
                    (fit.radius - round.radius) / deviceStep
            }
            if let layout, isTurn(fit), chosen.isWhole {
                matches[matches.count - 1].followsLayout = layout.follows(
                    drawn: fit.radius, reference: round.radius)
            }
            // The reference's angles: those of the arcs laid end to end, or its own.
            let drawn =
                chosen.run?.span ?? round.span.map { ArcSpan(from: $0.start, to: $0.end) } ?? .whole
            let seen = stretches[place].span
            if seen.sweep > 0 {
                matches[matches.count - 1].along = seen.shared(with: drawn) / seen.sweep
            }
            matchedCentre[position] = round.centre
        }
        for (place, count) in Self.sharing(stretches).enumerated() {
            matches[place].sharing = count
        }
        // The reference's lines at each fit from chords, about the fit's own centre and about
        // that of its reference, which does not have the placement in it: the more of the two.
        let lines = ReferenceLines(reference, placedBy: placement)
        let sides: [ReferenceSides] = fitted.fits.enumerated().map { position, fit in
            guard fit.input == .lines else { return .none }
            let own = lines.sides(
                of: fit, about: DXF.Point2(fit.center.x, fit.center.y), within: tolerance)
            guard let centre = matchedCentre[position] else { return own }
            let placed = lines.sides(of: fit, about: centre, within: tolerance)
            return placed.share > own.share ? placed : own
        }
        return ArcComparison(
            matches: matches, pointMarkers: markers, unmatchedFits: unmatched,
            referenceCount: rounds.count,
            support: support,
            unmatchedReference: rounds.filter { !matchedReference.contains($0.index) }.map {
                ReferenceRound(
                    index: $0.index, center: DXF.Point($0.centre.x, $0.centre.y), radius: $0.radius,
                    spanDeg: $0.span.map { [$0.start, $0.end] })
            },
            bound: bound, onCircle: tolerance, sides: sides, deviceStep: deviceStep,
            layout: layout, inReach: inReach, otherRoundsInReach: otherRoundsInReach)
    }

    /// How far apart, in millimetres on the paper, the centres and the radii of two reference
    /// circles or arcs may be for ``compareArcs(_:with:placedBy:within:onCircle:)`` to take them
    /// as arcs of one circle.
    ///
    /// What single precision leaves of one circle written twice: some references hold their
    /// numbers to seven digits, so two arcs of one circle differ by a part in a few million of
    /// coordinates in the thousands, which a scale of 1:20 to 1:100 brings to this on the paper.
    static let sameCircleTolerance = 1e-4

    /// How much farther, in millimetres on the paper, the points of a fit may be from the
    /// circle of a reference arc than from the nearest circle it may have, for that arc to
    /// be the fit's own by its ends (issue 122).
    ///
    /// Of the 13,802 fits of the 326 pairs that have a choice and an arc with both ends
    /// within ``endNoise`` of their own, 13,754 are nearest that arc's circle, 39 are within
    /// this of the nearest and 9 are farther; every fit the ends gave another arc is nearest
    /// it. A fifth of the end noise.
    static let ownCircleTolerance = 0.01

    /// How much worse, in millimetres on the paper, a fit may be on another reference for
    /// ``compareArcs(_:with:placedBy:within:onCircle:)`` to give it that one where it shares
    /// its own with another fit and no fit has the other.
    ///
    /// Worse by the end error where the fit has one on both, and else by how far the fit is
    /// off the circle of each. The end error of nine in ten arcs that are paired with their
    /// own reference arc (``endNoise``): a difference under it between two references does
    /// not say which is the fit's, and that another fit is on the first does.
    static let partingTolerance = 0.05

    /// How much less of a fit's length, in millimetres on the paper, may lie along one reference
    /// circle or arc than along another for the two to count as having as much of it.
    ///
    /// Two ends, each by about the end error of nine in ten arcs that are paired with their own
    /// reference arc (0.05 mm), so ends that run a little past their arc do not give the fit to
    /// a circle or a longer arc under it, of its own circle or of a neighbour.
    ///
    /// It is a length whatever the fit's, so a fit shorter than it is given to the nearest
    /// circle it is on whatever the angles, and two references whose lengths differ by less
    /// are told apart by the circle alone. The smaller of it and a share of the fit's length
    /// was measured and not taken: a small fit's radius is often half its reference's or less,
    /// its angles are then two or three times the reference's, and a share gives more such
    /// fits to a longer arc of a neighbour than it takes off one
    /// (`okf/experiments/option-1-spike.md`, "A fit shorter than the 0.1 mm").
    static let sharedLengthTolerance = 0.1

    /// The fraction of points every 0.1 mm along the arc from `startDeg` for `sweepDeg` that lie
    /// within 0.1 mm of the geometry in `index`.
    static func support(
        centre: DXF.Point2, radius: Double, startDeg: Double, sweepDeg: Double,
        in index: SegmentIndex
    ) -> Double {
        let length: Double = sweepDeg * Double.pi / 180 * radius
        guard length.isFinite else { return 0 }
        // The count is capped as a number before it is an Int: a reference's radius is not capped.
        let count = Int(max(8, min(2_000, (length / 0.1).rounded(.up))))
        var near = 0
        for step in 0..<count {
            let along: Double = (Double(step) + 0.5) / Double(count)
            let angle: Double = (startDeg + sweepDeg * along) * Double.pi / 180
            let point = DXF.Point2(centre.x + radius * cos(angle), centre.y + radius * sin(angle))
            if index.distance(from: point, within: 0.5) <= 0.1 { near += 1 }
        }
        return Double(near) / Double(count)
    }
}
