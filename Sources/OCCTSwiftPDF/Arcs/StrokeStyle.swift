// StrokeStyle.swift
// OCCTSwiftPDF
//
// What two strokes must share to be pieces of one entity: a recovery that reads across strokes
// (the joining of arcs) joins only strokes of one style, so a hidden, dashed part of a circle
// stays apart from its visible, solid parts.

import Foundation

/// The style of a stroked path, as far as a drawing tells one line from another by it.
struct StrokeStyle: Hashable {
    /// The layer of the path's optional content group, `0` where it has none.
    var layer: String
    /// The colour, as the drawing's entities have it: the nearest basic AutoCAD colour.
    var colour: Int
    /// The dash pattern, in thousandths of a page unit, as ``pattern(of:)`` gives it.
    var dash: [Int]

    init(of path: PDF.Path) {
        layer = path.layer ?? "0"
        colour = PDF.Page.aci(path.strokeColour)
        dash = Self.pattern(of: path.dash).map { Int(($0 * 1000).rounded()) }
    }

    /// The style as one string, the key arcs are joined by.
    ///
    /// The line width is not part of it: one writer in the corpus draws the two halves of a
    /// circle with pens of different widths.
    var key: String {
        "\(layer)|\(colour)|\(dash.map(String.init).joined(separator: " "))"
    }

    /// The style without its dash pattern: what the pieces of one outline share where part of
    /// it is hidden, so drawn dashed.
    var outlineKey: String { "\(layer)|\(colour)" }

    /// A dash array as the lengths of one whole period, drawn then skipped: empty for a solid
    /// line.
    ///
    /// An array with no length above zero draws a solid line, and one of an odd number of lengths
    /// is gone through twice to make a period, so `[3]` is `[3 3]`.
    static func pattern(of dash: [Double]) -> [Double] {
        guard dash.contains(where: { $0 > 0 }), !dash.contains(where: { $0 < 0 || !$0.isFinite })
        else { return [] }
        return dash.count % 2 == 0 ? dash : dash + dash
    }
}
