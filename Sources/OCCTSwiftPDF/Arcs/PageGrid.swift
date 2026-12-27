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
    /// One case is not a stray position (issue 147). A grid that sits half a thousandth of a
    /// point off along one axis is written, by a file that keeps three decimals, with two
    /// remainders one thousandth apart (185.211 and 184.970 on a step of 0.06), and the
    /// divisor of the two axes together is then a thousandth. So where that divisor shows no
    /// grid, the step is the divisor of one axis alone where every coordinate along the other
    /// is one of two remainders of that step that are a thousandth apart
    /// (``isRounded(_:step:)``). Both axes split so, or a third remainder, is no grid.
    ///
    /// There is no step where the page has fewer than ``minimumPoints`` positions, where the
    /// divisor is under ``finestStep``, or where `scale` times it (the step in millimetres on
    /// the paper) is over ``CoordinateNoise/coarsestGrid``.
    static func step(of paths: [PDF.Path], scale: Double) -> Double {
        var first: (x: Int, y: Int)?
        // The divisor of the differences along each axis, in thousandths.
        var along = (x: 0, y: 0)
        var count = 0
        let whole = each(of: paths) { x, y in
            count += 1
            guard let first else {
                first = (x, y)
                return true
            }
            along.x = greatestCommonDivisor(along.x, x - first.x)
            along.y = greatestCommonDivisor(along.y, y - first.y)
            // A step of a thousandth along both is none, and no later position makes it larger.
            return along.x != 1 || along.y != 1
        }
        guard whole, count >= minimumPoints else { return 0 }
        func isGrid(_ divisor: Int) -> Bool {
            let step = Double(divisor) / unitsPerPoint
            return step >= finestStep && step * scale <= CoordinateNoise.coarsestGrid
        }
        let both = greatestCommonDivisor(along.x, along.y)
        if isGrid(both) { return Double(both) / unitsPerPoint }
        // The grid of one axis, where the other is on it to the rounding of an offset of half
        // a thousandth.
        if isGrid(along.x), isRounded(paths, step: along.x, axis: \.y) {
            return Double(along.x) / unitsPerPoint
        }
        if isGrid(along.y), isRounded(paths, step: along.y, axis: \.x) {
            return Double(along.y) / unitsPerPoint
        }
        return 0
    }

    /// Whether every pen position of `paths` has, along `axis`, one of two remainders of
    /// `step` (in thousandths of a point) that are one thousandth apart.
    ///
    /// That is what three decimals leave of a grid whose offset falls on half a thousandth:
    /// each coordinate is rounded up or down. One remainder is a grid without the rounding,
    /// which the divisor finds; three, or two further apart, are positions off the step.
    private static func isRounded(
        _ paths: [PDF.Path], step: Int, axis: KeyPath<Position, Int>
    ) -> Bool {
        var remainders: [Int] = []
        return each(of: paths) { x, y in
            let value = Position(x: x, y: y)[keyPath: axis]
            let remainder = ((value % step) + step) % step
            if remainders.contains(remainder) { return true }
            remainders.append(remainder)
            guard remainders.count == 2 else { return remainders.count < 2 }
            let apart = abs(remainders[0] - remainders[1])
            return apart == 1 || apart == step - 1
        }
    }

    /// A pen position in thousandths of a point.
    private struct Position {
        var x: Int
        var y: Int
    }

    /// Calls `body` with each pen position of the stroked `paths`, in thousandths of a point,
    /// until it returns `false`, and returns whether it went through them all.
    ///
    /// A position is the start of a subpath or the end of a straight segment. One that is no
    /// number, or far outside any page, ends the walk.
    private static func each(of paths: [PDF.Path], _ body: (Int, Int) -> Bool) -> Bool {
        for path in paths where path.paint != .fill {
            for subpath in path.subpaths {
                guard let x = units(subpath.start.x), let y = units(subpath.start.y),
                    body(x, y)
                else { return false }
                for case .line(let to) in subpath.segments {
                    guard let x = units(to.x), let y = units(to.y), body(x, y) else {
                        return false
                    }
                }
            }
        }
        return true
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
