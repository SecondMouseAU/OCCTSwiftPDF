// Page+DeviceStep.swift
// OCCTSwiftPDF
//
// The device step of a page in millimetres on the paper, for a caller outside the package:
// `compareArcs` is given it to read the radii of a driver's whole circles in units (issue 140).

import Foundation

extension PDF.Page {
    /// The step of the grid that the page's pen positions lie on, in millimetres on the
    /// paper, or 0 where the page shows none.
    ///
    /// A driver that lays a drawing out in whole device units writes the start of every
    /// stroke and the end of every straight segment as a whole number of them: 0.0847 mm at
    /// 300 to the inch, 0.0423 at 600, 0.0212 at 1200. The step is the one the reader asks
    /// of the page for its whole circles (`PageGrid`); the reader's output does not depend on
    /// this property.
    public var deviceStep: Double {
        let transform = toPaper
        let a = Double(transform.a)
        let b = Double(transform.b)
        let scale: Double = (a * a + b * b).squareRoot()
        return PageGrid.step(of: paths, scale: scale) * scale
    }
}
