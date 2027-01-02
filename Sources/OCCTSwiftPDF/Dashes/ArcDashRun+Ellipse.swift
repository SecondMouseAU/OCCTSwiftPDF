// ArcDashRun+Ellipse.swift
// OCCTSwiftPDF
//
// Whether a run of dashes that one circle fits within the tolerance is better taken for a piece
// of an ellipse: a short piece of an ellipse lies within the tolerance of a circle, and the
// circle is then the wrong shape.

import Foundation

extension ArcDashRun {
    /// The least an ellipse must improve on the run's circle, as a chi square over the noise
    /// of the page (two degrees of freedom under a circle), for the circle to be refused.
    ///
    /// It is the bound the ellipse test for solid curves has by default
    /// (``PDF/ArcFitting/ellipseImprovement``).
    static let ellipseImprovement = 25.0
    /// The fewest vertices the test reads: an ellipse has five parameters, and what is left
    /// has to say how well it fits.
    static let ellipsePoints = 10

    /// Whether an ellipse fits `vertices`, the distinct vertices of the run, markedly better
    /// than the run's circle does.
    ///
    /// That is where the ellipse leaves no more than the noise does (a chi square within three
    /// standard deviations of its degrees of freedom, read at ``EllipseTest/chordNoiseFactor``
    /// times `sigma` as a run of solid chords is), the circle leaves ``ellipseImprovement``
    /// more, and the ellipse is no rounder than ``EllipseDashRun/ratios`` allow. Where the
    /// page's noise is not known (`sigma` is a floor and the vertices are further off than
    /// that from any ellipse) nothing is said against the circle.
    func isBetterAnEllipse(_ vertices: [SIMD2<Double>], sigma: Double) -> Bool {
        let degrees = vertices.count - 5
        guard vertices.count >= Self.ellipsePoints, sigma > 0,
            let ellipse = Ellipse.fitting(vertices),
            ellipse.ratio <= EllipseDashRun.ratios.upperBound
        else { return false }
        let noise = sigma * EllipseTest.chordNoiseFactor
        var squares = 0.0
        var circleSquares = 0.0
        for point in vertices {
            let d = ellipse.deviation(of: point)
            squares += d * d
            let c = circle.deviation(of: point)
            circleSquares += c * c
        }
        let chi = squares / (noise * noise)
        guard chi <= Double(degrees) + 3 * (2 * Double(degrees)).squareRoot() else {
            return false
        }
        return (circleSquares - squares) / (noise * noise) >= Self.ellipseImprovement
    }
}
