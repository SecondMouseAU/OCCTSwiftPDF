// PageGrid.swift
// OCCTSwiftPDF
//
// The grid a page's pen positions lie on: a driver that lays a drawing out in whole device units
// writes every `m` and `l` operand as a whole number of them (0.24 point at 300 to the inch, 0.12
// at 600, 0.06 at 1200), while the inner control points of its curves keep four decimals and the
// ends of its curves may lie on the half unit. So the grid of one subpath of curves
// (``CoordinateGrid``) shows nothing of it, and it is read from the page.

import Foundation

enum PageGrid {
    /// Coordinates are compared in thousandths of a point.
    private static let unitsPerPoint = 1000.0

    /// The fewest pen positions that show a grid: fewer are as likely round numbers.
    static let minimumPoints = 32

    /// The finest step, in page units, that is a grid: a hundredth of a point.
    ///
    /// That is 7,200 to the inch. A file that keeps three decimals has a step of a
    /// thousandth, which is none.
    static let finestStep = 0.01

    /// The step, in page units, of the grid that the start of every subpath and the end of
    /// every straight segment of the stroked `paths` lie on, or 0 where there is none.
    ///
    /// It is the greatest common divisor of the differences of those coordinates from the
    /// first, in thousandths of a point, so a translation of the page does not matter and a
    /// coordinate is on the grid to within half a thousandth. Every position must lie on the
    /// step, so one stray position makes it finer or leaves none: one that is off by a share
    /// of a step that is no fraction of it leaves a thousandth, which is no grid, and one that
    /// is off by half a step leaves a grid of half the step. Either way fewer circles are
    /// found, never more. The points of curves are
    /// not asked, since a driver that puts its pen on whole units does not put them there. A
    /// path that is only filled is not asked either: the typed read has no entity of it.
    ///
    /// There is no step where the page has fewer than ``minimumPoints`` positions, where the
    /// divisor is under ``finestStep``, or where `scale` times it (the step in millimetres on
    /// the paper) is over ``CoordinateNoise/coarsestGrid``.
    static func step(of paths: [PDF.Path], scale: Double) -> Double {
        var first: (x: Int, y: Int)?
        var divisor = 0
        var count = 0
        for path in paths where path.paint != .fill {
            for subpath in path.subpaths {
                var positions = [subpath.start]
                for case .line(let to) in subpath.segments { positions.append(to) }
                for position in positions {
                    guard let x = units(position.x), let y = units(position.y) else { return 0 }
                    count += 1
                    guard let first else {
                        first = (x, y)
                        continue
                    }
                    divisor = greatestCommonDivisor(divisor, x - first.x)
                    divisor = greatestCommonDivisor(divisor, y - first.y)
                    // A step of a thousandth is none, and no later position makes it larger.
                    if divisor == 1 { return 0 }
                }
            }
        }
        let step = Double(divisor) / unitsPerPoint
        guard count >= minimumPoints, step >= finestStep,
            step * scale <= CoordinateNoise.coarsestGrid
        else { return 0 }
        return step
    }

    /// A coordinate in thousandths of a point, or `nil` for one far outside any page or that
    /// is not a number.
    private static func units(_ value: CGFloat) -> Int? {
        let scaled = (Double(value) * unitsPerPoint).rounded()
        return scaled.isFinite && abs(scaled) < 1e12 ? Int(scaled) : nil
    }

    private static func greatestCommonDivisor(_ a: Int, _ b: Int) -> Int {
        var (a, b) = (abs(a), abs(b))
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }
}
