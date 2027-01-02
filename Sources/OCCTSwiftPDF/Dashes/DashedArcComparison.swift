// DashedArcComparison.swift
// OCCTSwiftPDF
//
// Spike tooling: how the circles and arcs recovered from dashes compare with the circles and arcs
// of a reference drawing of the same sheet, by coordinates.

import Foundation
import SwiftDXF

extension PDF {
    /// Measurement tooling, not part of the reader: matches the circles and arcs of
    /// ``FittedDrawing/dashedArcs`` with those of `reference`, as
    /// ``compareArcs(_:with:placedBy:within:onCircle:)`` matches ``FittedDrawing/fits``.
    ///
    /// Every position in the result (``ArcMatch/fit``, ``ArcComparison/unmatchedFits``,
    /// ``ArcComparison/pointMarkers``, ``ArcComparison/support``) is a position in
    /// ``FittedDrawing/dashedArcs``.
    public static func compareDashedArcs(
        _ fitted: FittedDrawing, with reference: DXF.Drawing, placedBy location: Placement,
        within bound: Double = 0.5, onCircle tolerance: Double = PDF.onCircleTolerance
    ) -> ArcComparison {
        var stand = fitted
        stand.fits = fitted.dashedArcs.map {
            ArcFit(
                entityIndex: $0.entities.lowerBound, shape: $0.shape, input: .lines,
                center: $0.center, radius: $0.radius, startDeg: $0.startDeg, endDeg: $0.endDeg,
                maxResidual: $0.maxResidual, rmsResidual: 0, stepRatio: 1,
                segments: $0.strokes.count, sources: [], lineWidth: $0.lineWidth)
        }
        return compareArcs(
            stand, with: reference, placedBy: location, within: bound, onCircle: tolerance)
    }
}
