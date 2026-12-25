// DrawnElements.swift
// OCCTSwiftPDF
//
// A subpath's elements without the points it repeats. A writer puts a `lineto` to where the pen
// already is: Distiller between the halves of a circle and before a curve, PDFWriter wherever two
// vertices of a flattened curve round to one place on its grid. Such an element is a vertex
// written twice. Left among the others it is a sample of a fit counted twice, a chord of a run
// that has none there, and a line between two curves that meet. So the searches for runs read
// the elements through this, and put what they find back among all of them.

import Foundation

/// The elements of a subpath that have length, and where each is among all of them.
struct DrawnElements: Sendable {
    /// The elements that are no repeated point (``ArcElement/isPoint``), in order.
    var elements: [ArcElement]
    /// The position of each among all the subpath's elements.
    var places: [Int]

    /// The elements of `all` that have length, or `nil` where every one has: there is nothing
    /// to take out.
    init?(_ all: [ArcElement]) {
        let places = all.indices.filter { !all[$0].isPoint }
        guard places.count < all.count else { return nil }
        self.places = places
        self.elements = places.map { all[$0] }
    }

    /// Of `values`, one for each of the subpath's elements, those of the elements that have
    /// length.
    func drawn<Value>(_ values: [Value]) -> [Value] {
        places.map { values[$0] }
    }

    /// How many repeated points lie between the first and the last element of the run `range`
    /// of the elements that have length.
    func repeats(in range: Range<Int>) -> Int {
        guard let first = range.first, let last = range.last else { return 0 }
        return (places[last] - last) - (places[first] - first)
    }

    /// Where the run `range` of the elements that have length is among all of them: from its
    /// first element to its last, with the repeated points between them.
    func placed(_ range: Range<Int>) -> Range<Int> {
        guard let first = range.first, let last = range.last else { return 0..<0 }
        return places[first]..<(places[last] + 1)
    }
}
