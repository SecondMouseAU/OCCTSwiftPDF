// EllipseStudyReport.swift
// pdfprobe
//
// `pdfprobe ellipse-study`: the synthetic study of how often the ellipse test takes an ellipse, a
// circle or a stretch that is neither, as a table with a row for each cell.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF

    func ellipseStudy(output path: String?) {
        let cells = PDF.EllipseStudy.run(
            drawn: [.chords], grids: [0.0212, 0.0353, 0.0847],
            radii: [0.3, 0.6, 1.2, 3, 10, 40], aspects: [1, 0.8, 0.6], sweepsDeg: [180, 360],
            exponents: [2, 2.2, 2.5, 3])
        var rows: [String] = [
            "drawn\tgrid\tradius\taspect\tsweep\texponent\ttrials\tellipse\tlegacy\tmedRatio\tmedMajor"
                + "\tmedCentre"
        ]
        for c in cells {
            let fields: [String] = [
                c.drawn.rawValue, String(format: "%.4f", c.grid), String(format: "%g", c.radius),
                String(format: "%.2f", c.aspect), String(format: "%g", c.sweepDeg),
                String(format: "%g", c.exponent), "\(c.trials)",
                String(format: "%.3f", c.ellipse), String(format: "%.3f", c.legacy),
                String(format: "%.4f", c.medianRatio), String(format: "%.4f", c.medianMajor),
                String(format: "%.5f", c.medianCentre),
            ]
            rows.append(fields.joined(separator: "\t"))
        }
        let text = rows.joined(separator: "\n")
        if let path {
            try? text.write(toFile: path, atomically: true, encoding: .utf8)
            print("ellipse-study: \(cells.count) cells written to \(path)")
        } else {
            print(text)
        }
    }
#endif
