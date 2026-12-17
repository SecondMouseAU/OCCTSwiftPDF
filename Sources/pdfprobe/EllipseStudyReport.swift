// EllipseStudyReport.swift
// pdfprobe
//
// `pdfprobe ellipse-study`: the synthetic study of how often the ellipse test takes an ellipse, a
// circle or a stretch that is neither, as a table with a row for each cell.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF

    func ellipseStudy(output path: String?) {
        let cells = PDF.EllipseStudy.run()
        var rows: [String] = [
            "drawn\tgrid\tradius\taspect\tsweep\ttrials\tellipse\tlegacy\tmedRatio\tmedMajor"
                + "\tmedCentre"
        ]
        for c in cells {
            let fields: [String] = [
                c.drawn.rawValue, String(format: "%.4f", c.grid), String(format: "%g", c.radius),
                String(format: "%.2f", c.aspect), String(format: "%g", c.sweepDeg), "\(c.trials)",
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
