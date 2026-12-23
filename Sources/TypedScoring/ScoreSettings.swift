// ScoreSettings.swift
// TypedScoring
//
// The bounds a comparison is made with.

/// The bounds of one comparison, in millimetres on the sheet and degrees.
public struct ScoreSettings: Sendable, Equatable {
    /// How far a piece of one curve may be from another and count as lying on it.
    public var tolerance: Double
    /// The largest angle between the two directions there, so a line that only crosses a curve
    /// does not count as covering it.
    public var gateDeg: Double
    /// How far to look for the nearest curve when a largest distance is measured.
    public var farSearch: Double
    /// The smallest turn between two truth curves that meet which makes a corner of the joint.
    public var cornerTurnDeg: Double
    /// How far outside a view's bounds a stray curve still counts as inside the view.
    public var viewMargin: Double

    public init(
        tolerance: Double, gateDeg: Double = 30, farSearch: Double = 5, cornerTurnDeg: Double = 20,
        viewMargin: Double = 2
    ) {
        self.tolerance = tolerance
        self.gateDeg = gateDeg
        self.farSearch = farSearch
        self.cornerTurnDeg = cornerTurnDeg
        self.viewMargin = viewMargin
    }
}
