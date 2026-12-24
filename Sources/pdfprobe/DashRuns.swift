// DashRuns.swift
// pdfprobe
//
// A census, not a recovery: the solid strokes of a drawing that look like the dashes of one
// dashed line, which some writers draw stroke by stroke with no dash array.

#if os(macOS)
    import Foundation
    import SwiftDXF

    /// Runs of short solid lines, one after another along one straight line with even gaps.
    ///
    /// A writer that draws a dashed line itself emits its dashes in order, so a run is looked for
    /// among `LINE` entities that follow one another in the drawing: each on the line of the one
    /// before, on the same layer and in the same colour, ahead of its end by a gap of 0.05 to 10
    /// mm. A run counts where it has at least `minimumPieces` lines and no gap differs from the
    /// middle gap by more than a quarter. Curved dashed lines are not looked for, so the count is
    /// a floor.
    struct DashRuns {
        /// The entities in a run, by index in the drawing.
        var entities: Set<Int> = []
        /// The number of runs.
        var count = 0
        /// The length drawn by the runs' lines, in the drawing's units.
        var length = 0.0

        static let minimumPieces = 4

        init(_ drawing: DXF.Drawing) {
            struct Piece {
                var index: Int
                var a: DXF.Point
                var b: DXF.Point
                var layer: String
                var colour: Int
                var length: Double { hypot(b.x - a.x, b.y - a.y) }
            }
            var run: [Piece] = []
            var gaps: [Double] = []
            func close() {
                defer {
                    run = []
                    gaps = []
                }
                guard run.count >= Self.minimumPieces else { return }
                let middle = gaps.sorted()[gaps.count / 2]
                guard gaps.allSatisfy({ abs($0 - middle) <= 0.25 * middle }) else { return }
                count += 1
                for piece in run {
                    entities.insert(piece.index)
                    length += piece.length
                }
            }
            for (index, entity) in drawing.entities.enumerated() {
                guard case .line(let a, let b, let layer, let colour) = entity,
                    drawing.effectiveLineType(ofEntityAt: index).lowercased() == "continuous"
                else {
                    close()
                    continue
                }
                let piece = Piece(index: index, a: a, b: b, layer: layer, colour: colour)
                guard piece.length > 0, piece.length <= 30 else {
                    close()
                    continue
                }
                if let last = run.last, let first = run.first {
                    // The line the run lies on is that of its first piece to the last one's end.
                    let dx = last.b.x - first.a.x
                    let dy = last.b.y - first.a.y
                    let span = hypot(dx, dy)
                    let ux = dx / span
                    let uy = dy / span
                    func along(_ p: DXF.Point) -> Double {
                        (p.x - last.b.x) * ux + (p.y - last.b.y) * uy
                    }
                    func off(_ p: DXF.Point) -> Double {
                        abs((p.x - last.b.x) * uy - (p.y - last.b.y) * ux)
                    }
                    let gap = along(a)
                    let continues =
                        layer == last.layer && colour == last.colour && off(a) <= 0.05
                        && off(b) <= 0.05 && gap >= 0.05 && gap <= 10 && along(b) > gap
                    if continues {
                        run.append(piece)
                        gaps.append(gap)
                        continue
                    }
                    close()
                }
                run = [piece]
            }
            close()
        }
    }
#endif
