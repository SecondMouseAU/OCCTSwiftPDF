// EllipseReport.swift
// OCCTSwiftPDF
//
// What `fittedDrawing(_:)` reports for an ellipse or elliptical arc it recovered.

import Foundation
import SwiftDXF

extension PDF {
    /// An ellipse or elliptical arc recovered from a stretch of curves or of short lines, with how
    /// well it fits.
    ///
    /// It is a DXF `ELLIPSE` in the drawing, in the terms that entity has: the centre, the major
    /// axis as a vector from it, the ratio of the minor to the major, and the parameter (an angle
    /// of the circle the ellipse is a stretched copy of, counterclockwise from the major axis) the
    /// arc starts and ends at, in radians. A stretch is taken only where the ellipse leaves
    /// nothing the file's noise does not, the best circle leaves a great deal more, and the arc
    /// sweeps enough of the ellipse to fix its shape.
    public struct EllipseFit: Sendable, Equatable {
        /// A whole ellipse, or an arc of one.
        public enum Shape: String, Sendable {
            case ellipse, arc
        }

        /// The index of the ellipse in the drawing's `entities`.
        public var entityIndex: Int
        public var shape: Shape
        /// What the stretch was made of.
        public var input: ArcFit.Input
        /// The centre, in millimetres on the paper.
        public var center: DXF.Point
        /// The major axis from the centre, in millimetres on the paper.
        public var majorAxis: DXF.Point
        /// The semi-major axis, in millimetres on the paper.
        public var semiMajor: Double
        /// The semi-minor axis, in millimetres on the paper.
        public var semiMinor: Double
        /// The parameter the arc starts at, in radians from 0 up to two pi; 0 for a whole ellipse.
        ///
        /// The arc sweeps counterclockwise from here to ``endParameter``, as a DXF `ELLIPSE` does,
        /// whichever way it was drawn.
        public var startParameter: Double
        /// The parameter the arc ends at, in radians; two pi for a whole ellipse.
        public var endParameter: Double
        /// The largest distance of the stretch's points from the ellipse, in millimetres on the
        /// paper.
        ///
        /// For a run of chords the points are the vertices, and the ellipse stands off each chord
        /// between them by about its sagitta, which this does not count.
        public var maxResidual: Double
        /// The root mean square of the same.
        public var rmsResidual: Double
        /// How much better the ellipse fits than the best circle, as a chi square over the file's
        /// noise (two degrees of freedom under a circle: 9.21 is the 1 per cent point).
        public var improvement: Double
        /// The chi square of what the ellipse leaves over the noise squared, and the degrees of
        /// freedom it should have about; `nil` for a stretch of curves, whose sampled points are
        /// not independent measurements.
        public var chiSquare: Double?
        /// The number of segments (lines and curves) the stretch replaced: those that have
        /// length, so a point a subpath repeats among them is none.
        public var segments: Int
        /// The operators that drew them, in order, each once.
        public var sources: [Source]
        /// The width the path was stroked with, in millimetres on the paper.
        public var lineWidth: Double
        /// The dash pattern the stretch was stroked with, in millimetres on the paper, as the
        /// lengths of one period, drawn then skipped; empty for a solid line.
        ///
        /// A stretch lies in one subpath, so it has one pattern, read as ``ArcFit/dash`` is. The
        /// entity's line type in the drawing is ``PDF/lineTypeName(ofDash:)`` of it.
        public var dash: [Double] = []

        /// The minor axis over the major, from 0 to 1.
        public var ratio: Double { semiMinor / semiMajor }

        /// The parameter swept, in radians: two pi for a whole ellipse.
        public var sweep: Double {
            shape == .ellipse
                ? 2 * Double.pi
                : (endParameter - startParameter + 4 * Double.pi)
                    .truncatingRemainder(dividingBy: 2 * Double.pi)
        }

        /// The point of the ellipse at parameter `t`, in millimetres on the paper.
        public func point(atParameter t: Double) -> DXF.Point {
            let axis = majorAxis
            let a = semiMajor
            let u = cos(t)
            let v = semiMinor / a * sin(t)
            // The minor axis is the major turned a quarter counterclockwise.
            return DXF.Point(
                center.x + axis.x * u - axis.y * v, center.y + axis.y * u + axis.x * v)
        }
    }
}

extension PDF.Page {
    /// The report of an ellipse a page's plan placed.
    static func ellipseFit(of placed: EllipsePlaced, entityIndex: Int) -> PDF.EllipseFit {
        let found = placed.found
        let e = found.ellipse
        let axis = e.majorAxis
        return PDF.EllipseFit(
            entityIndex: entityIndex, shape: found.isFull ? .ellipse : .arc, input: placed.input,
            center: DXF.Point(e.centre.x, e.centre.y), majorAxis: DXF.Point(axis.x, axis.y),
            semiMajor: e.major, semiMinor: e.minor, startParameter: found.startParameter,
            endParameter: found.endParameter, maxResidual: found.maxResidual,
            rmsResidual: found.rmsResidual, improvement: found.improvement,
            chiSquare: found.chiSquare, segments: placed.segments, sources: [placed.source],
            lineWidth: placed.lineWidth)
    }
}
