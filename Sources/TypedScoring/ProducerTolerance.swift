// ProducerTolerance.swift
// TypedScoring
//
// The tolerance a comparison uses for each producer of the synthetic pairs, set above the measured
// distance between that producer's paths and the truth (`pdfprobe typed` prints it on each run).

/// The tolerance for each producer, in millimetres on the sheet.
public enum ProducerTolerance {
    /// The bound for each, by the producer's id.
    ///
    /// `occtswift-0.1` writes view curves as chords 0.1 mm of deflection from them, 0.2 mm on a
    /// view at 2:1. The rest hold their paths within 0.036 mm of the truth.
    public static let millimetres: [String: Double] = [
        "occtswift-0.1": 0.25,
        "occtswift-0.01": 0.04,
        "coregraphics": 0.04,
        "cairo": 0.04,
        "inkscape": 0.05,
        "libreoffice": 0.05,
    ]

    /// The tolerance for `producer`, 0.05 for one with none set.
    public static func value(for producer: String) -> Double {
        millimetres[producer] ?? 0.05
    }
}
