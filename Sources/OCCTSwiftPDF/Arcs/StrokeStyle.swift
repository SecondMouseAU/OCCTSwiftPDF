// StrokeStyle.swift
// OCCTSwiftPDF
//
// What two strokes must share to be pieces of one entity: a recovery that reads across strokes
// (the joining of arcs) joins only strokes of one style, so a hidden, dashed part of a circle
// stays apart from its visible, solid parts.

import Foundation

/// The style of a stroked path, as far as a drawing tells one line from another by it.
struct StrokeStyle {
    /// The layer of the path's optional content group, `0` where it has none.
    var layer: String
    /// The colour, as the drawing's entities have it: the nearest basic AutoCAD colour.
    var colour: Int
    /// The dash pattern in page units, as ``pattern(of:)`` gives it: empty for a solid line.
    var dash: [Double]

    init(of path: PDF.Path) {
        layer = path.layer ?? "0"
        colour = PDF.Page.aci(path.strokeColour)
        dash = Self.pattern(of: path.dash)
    }

    /// The style as one string, the key arcs are joined by, where `dashClass` stands for the
    /// dash pattern (``DashClasses``: patterns that differ by a rounding have one class).
    ///
    /// The line width is not part of it: one writer in the corpus draws the two halves of a
    /// circle with pens of different widths.
    func key(dashClass: Int) -> String { "\(layer)|\(colour)|\(dashClass)" }

    /// The style without its dash pattern: what the pieces of one outline share where part of
    /// it is hidden, so drawn dashed.
    var outlineKey: String { "\(layer)|\(colour)" }

    /// The longest length of a dash array that is read as a dash, in page units: a longer one
    /// is longer than anything on a page, so the line is solid.
    static let longest = 1e9

    /// A dash array as the lengths of its shortest period, drawn then skipped: empty for a solid
    /// line.
    ///
    /// An array of an odd number of lengths is gone through twice to make a period, so `[3]` is
    /// `[3 3]`, and a period that repeats inside the array is given once, so `[3 2 3 2]` is
    /// `[3 2]`. Solid: an array with no length above zero, one with no gap (every skipped length
    /// zero, as `[3 0]`), and one that is not a pattern at all (a negative length, one that is
    /// not finite, or one beyond ``longest``).
    static func pattern(of dash: [Double]) -> [Double] {
        guard dash.contains(where: { $0 > 0 }),
            dash.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= longest })
        else { return [] }
        let whole = dash.count % 2 == 0 ? dash : dash + dash
        let gaps = stride(from: 1, to: whole.count, by: 2).map { whole[$0] }
        guard gaps.contains(where: { $0 > 0 }) else { return [] }
        let slack = tolerance * whole.reduce(0, +)
        for period in stride(from: 2, to: whole.count, by: 2) where whole.count % period == 0 {
            let repeats = whole.indices.allSatisfy {
                abs(whole[$0] - whole[$0 % period]) <= slack
            }
            if repeats { return Array(whole[..<period]) }
        }
        return whole
    }

    /// How far two lengths may differ, as a fraction of the length of the period, and still be
    /// one length: the same pattern under two transforms differs by their rounding.
    static let tolerance = 1e-6

    /// Whether two patterns, each as ``pattern(of:)`` gives it, are one pattern.
    static func samePattern(_ a: [Double], _ b: [Double]) -> Bool {
        guard a.count == b.count else { return false }
        let slack = tolerance * max(a.reduce(0, +), b.reduce(0, +))
        return zip(a, b).allSatisfy { abs($0 - $1) <= slack }
    }
}
