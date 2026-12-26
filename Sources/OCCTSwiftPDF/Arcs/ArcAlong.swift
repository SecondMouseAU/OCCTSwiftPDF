// ArcAlong.swift
// OCCTSwiftPDF
//
// Spike tooling: whether a fit lies along a reference arc. `compareArcs` asked it by each arc's
// own angles about its own centre, and a short fit's centre is loose: its own angles can meet
// those of an arc it lies past the end of, and miss those of the arc it is on (issue 126). The
// question is asked from the reference's centre, which is the trusted one, and of the fit's own
// angles only for a fit near enough the arc to be the arc itself with the reference placed off.

import Foundation
import SwiftDXF

extension PDF {
    /// Whether `fit` lies along the reference arc of the angles `span` and the radius `radius`
    /// about `centre`, which a fit must to be paired with it.
    ///
    /// The fit is looked at from the arc's centre (``ArcStretch/span(of:about:)``), which is
    /// exact where the fit's own centre is loose: the angles its points are at from there say
    /// where on the arc's circle it is. It lies along the arc in any of three cases.
    ///
    /// - ``leastAlong`` of the shorter of the two is in both: half of the fit is inside the
    ///   arc's angles, or the fit covers half of the arc.
    /// - No more than ``endNoise`` of the fit's length is outside the arc's angles, and the
    ///   fit is no more than ``endNoise`` from the arc along its circle: a piece that runs
    ///   past an end by the noise of an end, however short it is itself, or a piece no longer
    ///   than that noise which lies past the end by no more than it.
    /// - The fit is the arc with the reference placed off it. A reference is on the paper only
    ///   as well as its sheet was placed, and a fit whose radius is less than that error is
    ///   seen from the placed centre somewhere else on the circle, or across it. So where the
    ///   fit as seen from the arc's centre is no more than `tolerance` millimetres from the
    ///   arc along its circle, the first question is asked of the fit's own angles about its
    ///   own centre, which do not have the placement in them. A fitted circle is not asked
    ///   this: it has every angle about its own centre, so the answer would be yes for any
    ///   circle within `tolerance` of the end of any arc, and where the circle is on the
    ///   arc's circle is seen from the arc's centre alone.
    ///
    /// The cost is a walk of the fit, a point for each ``ArcStretch/step`` degrees of it.
    static func lies(
        _ fit: ArcFit, alongArcAbout centre: DXF.Point2, radius: Double, _ span: ArcSpan,
        within tolerance: Double
    ) -> Bool {
        /// Whether ``leastAlong`` of the shorter of `angles` and the arc is in both.
        func shares(_ angles: ArcSpan) -> Bool {
            let shorter = min(angles.sweep, span.sweep)
            return shorter > 0 && angles.shared(with: span) >= shorter * leastAlong
        }
        let seen = ArcStretch.span(of: fit, about: centre)
        if shares(seen) { return true }
        let inside = seen.shared(with: span)
        let sweep: Double = fit.shape == .arc ? fit.sweepDeg : 360
        let length: Double = sweep * Double.pi / 180 * fit.radius
        // How far the fit is from the arc along the arc's circle: nothing where they meet.
        let gap: Double = seen.gap(to: span) * Double.pi / 180 * radius
        if seen.sweep > 0, (1 - inside / seen.sweep) * length <= endNoise, gap <= endNoise {
            return true
        }
        // A fitted circle has every angle about its own centre, which says nothing of where
        // on the arc's circle it is: it is asked from the arc's centre alone.
        guard fit.shape == .arc else { return false }
        return shares(ArcSpan(from: fit.startDeg, to: fit.endDeg)) && gap <= tolerance
    }

    /// How much of a fit's length, in millimetres on the paper, may be past an end of a
    /// reference arc for the fit to lie along the arc whatever share of it that is, and how
    /// far past that end a fit no longer than this may lie.
    ///
    /// The end error of nine in ten arcs that are paired with their own reference arc (0.05
    /// mm), which ``sharedLengthTolerance`` has twice, for two ends: a piece runs past one.
    /// A writer draws a small half circle as three curves that span more than the half, the
    /// reader fits the last alone, 0.048 mm long, and it lies over the end of the reference
    /// arc or up to 0.03 mm past it.
    static let endNoise = 0.05

    /// How much of the shorter of a fit and a reference arc, in angle, must be in both for the
    /// fit to lie along the arc.
    ///
    /// Half: half of the fit is inside the arc, or the fit covers half of the arc, as
    /// ``ArcChains/covers(_:_:)`` and ``sharedStretch`` have it. Under that an end of the one
    /// is nearer the far end of the other than the near one.
    static let leastAlong = 0.5

    /// Whether `fit` may be paired with `round`: every point of it is within `tolerance` of the
    /// circle of `round`, and where `round` is an arc the fit lies along it.
    ///
    /// What ``compareArcs(_:with:placedBy:within:onCircle:)`` asks of a fit and a reference
    /// beside the reach of its search, for a caller that asks it of one reference: the
    /// `shadowed` column of `pdfprobe arc-misses`. A fit lies along an arc as that function's
    /// own description has it.
    public static func lies(
        _ fit: ArcFit, along round: ReferenceRound,
        onCircle tolerance: Double = PDF.onCircleTolerance
    ) -> Bool {
        let centre = DXF.Point2(round.center.x, round.center.y)
        guard farthest(of: fit, fromCircleAt: centre, radius: round.radius) <= tolerance else {
            return false
        }
        guard let ends = round.spanDeg, ends.count == 2 else { return true }
        return lies(
            fit, alongArcAbout: centre, radius: round.radius, ArcSpan(from: ends[0], to: ends[1]),
            within: tolerance)
    }
}
