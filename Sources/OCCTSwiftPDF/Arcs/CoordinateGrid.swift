// CoordinateGrid.swift
// OCCTSwiftPDF
//
// The grid a writer rounded a subpath's coordinates to: Acrobat PDFWriter writes multiples of 0.12
// point (600 dpi) or 0.24 (300 dpi, Jw_cad's PDFs), Distiller 0.06, SOLIDWORKS and macOS 0.1.
// Rounding moves a vertex off the circle it was drawn on by up to 0.71 of a step, which is more
// than a circle fit may allow where the steps are coarse, and it is the same for every point of
// the subpath.

import Foundation

enum CoordinateGrid {
    /// Coordinates are compared in thousandths of a point.
    private static let unitsPerPoint = 1000.0

    /// The step, in page units, of the grid the coordinates of `subpath` lie on, or `0` where
    /// there is none to find.
    ///
    /// The differences of the subpath's coordinates from its first point (control points
    /// included) are whole multiples of the step: it is their greatest common divisor, in
    /// thousandths of a point, so a translation of the whole path (`cm`) does not matter, and one
    /// point off the grid leaves a step of a thousandth, which has no effect. Fewer than 8 points
    /// say nothing, so they give `0`. A point the subpath repeats (a `lineto` to where the pen
    /// is) is a vertex written twice and counts once: it says nothing the vertex did not.
    static func step(of subpath: PDF.Subpath) -> Double {
        var xs: [Int] = [units(subpath.start.x)]
        var ys: [Int] = [units(subpath.start.y)]
        var pen = subpath.start
        for segment in subpath.segments {
            defer { pen = segment.end }
            switch segment {
            case .line(let to):
                if to == pen { continue }
                xs.append(units(to.x))
                ys.append(units(to.y))
            case .curve(let c1, let c2, let to):
                for point in [c1, c2, to] {
                    xs.append(units(point.x))
                    ys.append(units(point.y))
                }
            }
        }
        guard xs.count >= 8 else { return 0 }
        var divisor = 0
        for value in xs.dropFirst() { divisor = greatestCommonDivisor(divisor, value - xs[0]) }
        for value in ys.dropFirst() { divisor = greatestCommonDivisor(divisor, value - ys[0]) }
        return Double(divisor) / unitsPerPoint
    }

    private static func units(_ value: CGFloat) -> Int {
        let scaled = (Double(value) * unitsPerPoint).rounded()
        // A coordinate far outside any page, or not a number, has no grid.
        return scaled.isFinite && abs(scaled) < 1e12 ? Int(scaled) : 0
    }

    private static func greatestCommonDivisor(_ a: Int, _ b: Int) -> Int {
        var (a, b) = (abs(a), abs(b))
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }
}
