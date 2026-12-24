// CoordinateNoise.swift
// OCCTSwiftPDF
//
// How far a coordinate of a path may be from where the drawing's maker put it, which sets how
// close a circle, an ellipse or a spline must be to the points it is fitted to, and how well a
// radius is known. A writer that rounds to a grid of `g` leaves a standard deviation of
// `g / sqrt(12)` in each coordinate. The grid is found in the file itself where there is enough of
// it, and otherwise taken from the writer.

import Foundation

extension PDF {
    /// Where the standard deviation of a coordinate on the paper came from.
    public enum NoiseSource: String, Sendable {
        /// The caller gave it (``ArcFitting/coordinateNoise``).
        case caller
        /// The grid the coordinates of the subpath lie on (``ArcFit/gridStep``).
        case subpathGrid
        /// The grid most of the page's subpaths lie on, for a subpath with too few points to
        /// show its own.
        case pageGrid
        /// The grid of the writer named in the document's producer, for a page whose subpaths
        /// show none.
        case producer
        /// None of these: the floor, which is what an exact writer's coordinates still leave.
        case floor
    }
}

/// The noise model of one page.
struct CoordinateNoise: Sendable {
    /// The least standard deviation, in millimetres on the paper: a few microns, which even a
    /// writer that keeps six decimals leaves.
    static let floor = 0.0005
    /// The coarsest grid, in millimetres on the paper, that is taken for a writer's rounding.
    ///
    /// Jw_cad through Acrobat PDFWriter writes multiples of 0.24 point (0.085 mm), the coarsest
    /// measured. A coarser step found in a few coordinates is more likely round numbers.
    static let coarsestGrid = 0.09

    /// The grid of a writer whose files are on one, in millimetres on the paper.
    ///
    /// Acrobat PDFWriter rounds to 0.1 point and Acrobat Distiller to 1/1200 inch.
    static func producerGrid(_ producer: String?) -> Double {
        guard let producer else { return 0 }
        if producer.contains("Acrobat PDFWriter") { return 0.0353 }
        if producer.contains("Acrobat Distiller") { return 0.0212 }
        return 0
    }

    /// The caller's value, if one was given.
    var override: Double?
    /// The grid most subpaths of the page lie on, or 0.
    var pageGrid: Double
    var producerGrid: Double
    /// The step the page's joints of curves are rounded to, as their own turns show it
    /// (``JointPrecision``), or 0 where they are too few or the caller gave the noise.
    var jointScatter = 0.0

    /// A noise model for a page whose subpaths have `grids` (millimetres on the paper, 0 for a
    /// subpath that shows none) and whose document was made by `producer`.
    init(override: Double?, grids: [Double], producer: String?) {
        self.override = override
        pageGrid = Self.mode(of: grids)
        producerGrid = Self.producerGrid(producer)
    }

    /// The grid most of `grids` share, among those that are a rounding grid (a step finer than
    /// a few microns is an exact writer's), or 0 when no value has half of them.
    private static func mode(of grids: [Double]) -> Double {
        var counts: [Int: Int] = [:]
        var total = 0
        for grid in grids where grid > 0 && grid <= coarsestGrid {
            counts[Int((grid * 1e5).rounded()), default: 0] += 1
            total += 1
        }
        // A tie goes to the finer grid, so the same page gives the same grid on every run: a
        // dictionary's order is not the same from one run to the next.
        guard
            let best = counts.max(by: {
                $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key)
            }), best.value * 2 >= total
        else {
            return 0
        }
        return Double(best.key) / 1e5
    }

    /// The step of the grid the page's coordinates are rounded to, in millimetres on the paper:
    /// the grid most of its subpaths show, else the producer's, else 0 where neither is known.
    ///
    /// It is what the file shows, whatever noise the caller gave in ``override``.
    var gridStep: Double { pageGrid > 0 ? pageGrid : producerGrid }

    /// The step, in millimetres on the paper, that a joint of curves in a subpath whose own grid is
    /// `grid` is taken to be rounded to: the grid the noise says (a step is the square root of 12
    /// deviations), or the page's joints' own rounding where that is coarser.
    func jointGrid(grid: Double) -> Double {
        max(sigma(grid: grid).value * 12.0.squareRoot(), jointScatter)
    }

    /// The standard deviation of a coordinate of a subpath whose own grid is `grid` (0 if it has
    /// too few points to show one, or the step is coarser than a writer rounds to), and where that
    /// came from.
    func sigma(grid: Double) -> (value: Double, source: PDF.NoiseSource) {
        if let override { return (override, .caller) }
        // A subpath that shows a grid finer than any writer's rounding is exact, whatever else is
        // known of the page.
        if grid > 0 && grid <= Self.coarsestGrid {
            return (max(grid / 12.0.squareRoot(), Self.floor), .subpathGrid)
        }
        if pageGrid > 0 { return (max(pageGrid / 12.0.squareRoot(), Self.floor), .pageGrid) }
        if producerGrid > 0 {
            return (max(producerGrid / 12.0.squareRoot(), Self.floor), .producer)
        }
        return (Self.floor, .floor)
    }
}
