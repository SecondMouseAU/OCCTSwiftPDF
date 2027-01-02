// ArcFitting+Traced.swift
// OCCTSwiftPDF
//
// The options for a drawing traced from a picture: a scan made into lines and curves by a tracer.
// Its coordinates are off by about a pixel, some fifty times what a CAD writer's rounding leaves,
// and the default tolerances, set for that rounding, find nothing in it or only its wobble.

import Foundation

extension PDF.ArcFitting {
    /// The options for a page traced from a picture whose pixels are `pixel` millimetres on the
    /// paper.
    ///
    /// A point may lie a pixel off its circle, an arc must have a radius of five pixels and bow
    /// three and a half from its chord, and the limits that tell a flattened circle by its equal
    /// chords are lifted: a tracer cuts a curve where it likes. Ellipses are not looked for,
    /// which was not measured on traced input. See the README's "Traced drawings" for what this
    /// recovers and what it can not.
    ///
    /// The rules that read how a CAD writer or a printer driver rounds and cuts a circle are
    /// off, since a tracer does neither:
    ///
    /// - ``gridMaximumChord`` is `.infinity`, so a whole turn of long chords on a coarse grid is
    ///   not read as a polygon. A tracer that writes whole pixels at 300 or 600 to the inch
    ///   puts its points on such a grid, and with the default 3 its circles were lost.
    /// - ``closedCurveCircles``, ``gridGapCircles`` and ``bridgedCircles`` are off. None of the
    ///   three changed a fit on the traced input that was tried.
    ///
    /// ``chainCircles`` stays on: turning it off changed nothing on the traced input that was
    /// tried. ``dashedLines`` is off, as by default, and was not tried on it.
    ///
    /// A regular polygon of six sides or more, a hex head among them, can be read as the circle
    /// through its corners, since the middle of a chord is not counted in a run of chords and a
    /// chord may span 60 degrees. With corners rounded as a PDF rounds them, a hexagon may come
    /// back as a circle, a part arc or lines.
    ///
    /// - Parameter pixel: The size of a pixel of the picture, in millimetres on the paper; a
    ///   value that is not above 0 gives the default options.
    /// - Returns: The options, which a caller may then change.
    public static func traced(pixel: Double) -> PDF.ArcFitting {
        guard pixel.isFinite, pixel > 0 else { return PDF.ArcFitting() }
        var options = PDF.ArcFitting(
            tolerance: pixel, relativeTolerance: 0, lineTolerance: pixel,
            minimumSweepDeg: 15, minimumCurveSweepDeg: 15, maximumLineStepDeg: 60,
            minimumLineSegments: 3, maximumStepRatio: .infinity,
            minimumRadius: 5 * pixel, gridLineTolerance: 0, gridMaximumChord: .infinity,
            coordinateNoise: pixel / 12.0.squareRoot(), closedCurveCircles: false,
            ellipses: false, gridGapCircles: false, minimumSagitta: 3.5 * pixel)
        options.bridgedCircles = false
        return options
    }
}
