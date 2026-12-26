// OrderedSum.swift
// TypedScoring
//
// A sum of lengths that is the same from one run of the program to the next. A sum of
// floating-point numbers depends on their order in its last digit, and a dictionary gives its
// values in an order that differs between runs, so the lengths a score keeps by outcome are
// added from the least to the greatest.

extension Sequence where Element == Double {
    /// The sum of the numbers taken from the least to the greatest, whatever order they come in.
    public func sumInOrder() -> Double {
        sorted().reduce(0, +)
    }
}
