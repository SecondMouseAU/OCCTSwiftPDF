// ArcUnmatchedClass.swift
// OCCTSwiftPDF
//
// Spike tooling: what an unmatched fit is, as far as the file and the reference can say. "No
// reference circle or arc" counts a circle the reference does not draw with a circle the reader
// made of something else (issue 149). One kind can be told apart by the file alone: a whole
// circle the file strokes as one closed subpath of curves is a closed round stroke of the PDF
// whatever the reader does, and where the reference has no circle within the reach of the search
// it is the reference, as placed, that has none there. A driver's circle whose stroke starts
// half a unit from where it ends is not closed in the file: the reader closed it, so it is a
// class of its own. `okf/experiments/option-1-spike.md`, "Sheets whose reference has less than
// the PDF", has the counts.

import Foundation
import SwiftDXF

extension PDF {
    /// What a fit with no reference circle or arc is, as far as the file and the reference say.
    public enum UnmatchedFitClass: String, Sendable {
        /// A whole circle the file strokes as one closed subpath of curves
        /// (``Page/strokesAsOneClosedSubpath(_:)``), with no circle of the reference within
        /// the reach of the search: ``ArcComparison/inReach`` and
        /// ``ArcComparison/otherRoundsInReach`` are both 0.
        ///
        /// The PDF has the closed stroke and the reference, as it is placed, has no
        /// `CIRCLE`, `ARC`, `ELLIPSE` of equal axes or bulged polyline segment there. That
        /// is no fault of the reader; a reference placed off by more than the reach reads
        /// the same, so the placement is to be checked first (issue 142).
        case referenceLacks
        /// The same of a stroke that does not close in the file: one subpath of curves
        /// whose last point is not its first and that has no `h`
        /// (``Page/strokesAsOneSubpath(_:)`` without the closing).
        ///
        /// The reader made the circle of it by a rule of its own (a driver's turn that
        /// starts half a device unit along is one, closed by the grid of the page), so the
        /// circle is the reader's reading and not the file's alone. It is kept apart from
        /// ``referenceLacks`` for that, and from ``undecided`` because the stroke is still
        /// one subpath of curves and nothing else with nothing of the reference in reach.
        case referenceLacksUnclosed
        /// Any other unmatched fit: an arc, a circle from chords or from several strokes,
        /// or a circle with something round of the reference within reach that it is not
        /// on.
        ///
        /// The reader may have got it wrong, or the reference differs there or is placed
        /// off; the comparison does not say which.
        case undecided
    }
}

extension PDF.Page {
    /// Whether the file strokes `fit` as one subpath of curves, closed or not.
    ///
    /// Four things are asked, none of them a distance. The fit is a circle from curves alone.
    /// One operator drew it. The path that operator painted is stroked and is one subpath.
    /// And that subpath is curves alone, as many as the fit replaced (a curve with no
    /// length is not counted on either side), so the fit is the whole subpath and not a
    /// part of it. Whether the subpath closes is not asked: a stroke whose end is not its
    /// start passes, and the circle is then one the reader closed
    /// (``strokesAsOneClosedSubpath(_:)`` asks it).
    public func strokesAsOneSubpath(_ fit: PDF.ArcFit) -> Bool {
        stroke(of: fit) != nil
    }

    /// Whether the file strokes `fit` as one subpath of curves that closes in the file: a
    /// whole circle that no tolerance of the reader made.
    ///
    /// What ``strokesAsOneSubpath(_:)`` asks, and that the subpath ends with `h` or at the
    /// very point it starts at.
    public func strokesAsOneClosedSubpath(_ fit: PDF.ArcFit) -> Bool {
        stroke(of: fit).map(Self.closes) ?? false
    }

    /// The path that is `fit` as one stroked subpath of curves, or `nil` where none is.
    func stroke(of fit: PDF.ArcFit) -> PDF.Path? {
        guard fit.shape == .circle, fit.input == .curves, fit.sources.count == 1 else {
            return nil
        }
        let painted = paths.filter { $0.source == fit.sources[0] }
        guard painted.count == 1, Self.isOneSubpathOfCurves(painted[0], curves: fit.segments)
        else { return nil }
        return painted[0]
    }

    /// Whether `path` is stroked and is one subpath of `curves` curves that have length and
    /// nothing else.
    static func isOneSubpathOfCurves(_ path: PDF.Path, curves: Int) -> Bool {
        guard path.paint != .fill, path.subpaths.count == 1 else { return false }
        let subpath = path.subpaths[0]
        var from = subpath.start
        var count = 0
        for segment in subpath.segments {
            guard case .curve(let first, let second, let to) = segment else { return false }
            if first != from || second != from || to != from { count += 1 }
            from = to
        }
        return count == curves
    }

    /// Whether the one subpath of `path` closes in the file: with `h`, or by ending at the
    /// point it starts at, to the last digit.
    static func closes(_ path: PDF.Path) -> Bool {
        guard let subpath = path.subpaths.first else { return false }
        if subpath.isClosed { return true }
        guard let last = subpath.segments.last else { return false }
        return last.end == subpath.start
    }
}

extension PDF.ArcComparison {
    /// The class of each unmatched fit, in the order of ``unmatchedFits``.
    ///
    /// `fitted` and `page` are the drawing the comparison was made of and the page it was
    /// read from. Where the file strokes a fit as one subpath of curves and nothing round of
    /// the reference is within the reach of the search (``inReach`` and
    /// ``otherRoundsInReach``), the fit is ``PDF/UnmatchedFitClass/referenceLacks`` if the
    /// subpath closes in the file and ``PDF/UnmatchedFitClass/referenceLacksUnclosed`` if it
    /// does not. In a comparison that has no ``inReach``, every fit is
    /// ``PDF/UnmatchedFitClass/undecided``.
    public func unmatchedClasses(
        of fitted: PDF.FittedDrawing, on page: PDF.Page
    ) -> [PDF.UnmatchedFitClass] {
        // The paths by the operator that painted them: a page has tens of thousands.
        var painted: [PDF.Source: [Int]] = [:]
        for (index, path) in page.paths.enumerated() {
            painted[path.source, default: []].append(index)
        }
        return unmatchedFits.map { position in
            guard inReach.indices.contains(position), inReach[position] == 0,
                !otherRoundsInReach.indices.contains(position)
                    || otherRoundsInReach[position] == 0,
                fitted.fits.indices.contains(position)
            else { return .undecided }
            let fit = fitted.fits[position]
            guard fit.shape == .circle, fit.input == .curves, fit.sources.count == 1,
                let found = painted[fit.sources[0]], found.count == 1,
                PDF.Page.isOneSubpathOfCurves(page.paths[found[0]], curves: fit.segments)
            else { return .undecided }
            return PDF.Page.closes(page.paths[found[0]]) ? .referenceLacks : .referenceLacksUnclosed
        }
    }
}
