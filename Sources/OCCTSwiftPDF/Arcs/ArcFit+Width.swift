// ArcFit+Width.swift
// OCCTSwiftPDF
//
// How wide a recovered circle or arc is: what a reader of a match needs beside it (issue 121).

import Foundation

extension PDF.ArcFit {
    /// The greatest distance between two points of the fit, in millimetres on the paper.
    ///
    /// The diameter for a circle and for an arc of a half turn or more, and the chord for a
    /// shorter arc.
    public var width: Double {
        let sweep = sweepDeg
        guard shape == .arc, sweep < 180 else { return 2 * radius }
        return 2 * radius * sin(sweep / 2 * Double.pi / 180)
    }
}
