// CurveStudyReport.swift
// pdfprobe
//
// `pdfprobe curve-study`: the synthetic study of how far a circle can be told from a curve that is not
// one, as a table with a row for each cell.

#if os(macOS)
    import Foundation
    import OCCTSwiftPDF

    func curveStudy(output path: String?) {
        let cells = PDF.CurveStudy.run()
        var rows: [String] = [
            "drawn\tgrid\tradius\taspect\tsweep\ttested\tmedVariation\tmedChi\tinsignificant"
                + "\taccepted\tmedRadiusSigma\tmedControls\tmedSplineErr\tlegacy\tacceptedDev"
                + "\tmedZ\tp90Z\tmedVertexZ\tp90VertexZ"
        ]
        for c in cells {
            let fields: [String] = [
                c.drawn.rawValue, String(format: "%.4f", c.grid), String(format: "%g", c.radius),
                String(format: "%.2f", c.aspect), String(format: "%g", c.sweepDeg), "\(c.tested)",
                String(format: "%.4f", c.medianVariation),
                String(format: "%.2f", c.medianChiSquare),
                String(format: "%.3f", c.insignificant), String(format: "%.3f", c.accepted),
                String(format: "%.5f", c.medianRadiusSigma),
                String(format: "%.1f", c.medianControlPoints),
                String(format: "%.5f", c.medianSplineError),
                String(format: "%.3f", c.legacyAccepted),
                String(format: "%.4f", c.medianAcceptedDeviation),
                String(format: "%.3f", c.medianRadiusZ), String(format: "%.3f", c.p90RadiusZ),
                String(format: "%.3f", c.medianVertexRadiusZ),
                String(format: "%.3f", c.p90VertexRadiusZ),
            ]
            rows.append(fields.joined(separator: "\t"))
        }
        let text = rows.joined(separator: "\n")
        if let path {
            try? text.write(toFile: path, atomically: true, encoding: .utf8)
            print("curve-study: \(cells.count) cells written to \(path)")
        } else {
            print(text)
        }
    }
#endif
