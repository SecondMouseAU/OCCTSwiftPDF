// ArcUnmatchedClass.swift
// OCCTSwiftPDF
//
// Spike tooling: what an unmatched fit is, as far as the file and the reference can say. "No
// reference circle or arc" counts a circle the reference does not draw with a circle the reader
// made of something else (issue 149). One kind can be told apart by the file alone: a whole
// circle the file strokes as one subpath of curves is a circle of the PDF whatever the reader
// does, and where the reference has no circle or arc within the reach of the search it is the
// reference, as placed, that has none there. `okf/experiments/option-1-spike.md`, "Sheets whose
// reference has less than the PDF", has the counts.

import Foundation
import SwiftDXF

extension PDF {
    /// What a fit with no reference circle or arc is, as far as the file and the reference say.
    public enum UnmatchedFitClass: String, Sendable {
        /// A whole circle the file strokes as one subpath of curves
        /// (``Page/strokesAsOneSubpath(_:)``), with no circle or arc of the reference within
        /// the reach of the search (``ArcComparison/inReach`` is 0).
        ///
        /// The PDF has the circle and the reference, as it is placed, has none there. That
        /// is no fault of the reader; a reference placed off by more than the reach reads
        /// the same, so the placement is to be checked first (issue 142).
        case referenceLacks
        /// Any other unmatched fit: an arc, a circle from chords or from several strokes,
        /// or a circle with a reference circle or arc within reach that it is not on.
        ///
        /// The reader may have got it wrong, or the reference differs there or is placed
        /// off; the comparison does not say which.
        case undecided
    }
}

extension PDF.Page {
    /// Whether the file strokes `fit` as one subpath of curves: a whole circle that no
    /// tolerance of the reader made.
    ///
    /// Four things are asked, none of them a distance. The fit is a circle from curves alone.
    /// One operator drew it. The path that operator painted is stroked and is one subpath.
    /// And that subpath is curves alone, as many as the fit replaced (a curve with no
    /// length is not counted on either side), so the fit is the whole subpath and not a
    /// part of it.
    public func strokesAsOneSubpath(_ fit: PDF.ArcFit) -> Bool {
        guard fit.shape == .circle, fit.input == .curves, fit.sources.count == 1 else {
            return false
        }
        let painted = paths.filter { $0.source == fit.sources[0] }
        guard painted.count == 1 else { return false }
        return Self.isOneSubpathOfCurves(painted[0], curves: fit.segments)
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
}

extension PDF.ArcComparison {
    /// The class of each unmatched fit, in the order of ``unmatchedFits``.
    ///
    /// `fitted` and `page` are the drawing the comparison was made of and the page it was
    /// read from. A fit is ``PDF/UnmatchedFitClass/referenceLacks`` where the file strokes
    /// it as one subpath of curves and no circle or arc of the reference is within the
    /// reach of the search; in a comparison that has no ``inReach``, every fit is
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
                fitted.fits.indices.contains(position)
            else { return .undecided }
            let fit = fitted.fits[position]
            guard fit.shape == .circle, fit.input == .curves, fit.sources.count == 1,
                let found = painted[fit.sources[0]], found.count == 1,
                PDF.Page.isOneSubpathOfCurves(page.paths[found[0]], curves: fit.segments)
            else { return .undecided }
            return .referenceLacks
        }
    }
}
