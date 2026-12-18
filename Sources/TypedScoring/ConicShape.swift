// ConicShape.swift
// TypedScoring
//
// The parameters of a circle or ellipse, or of part of one, as the comparison measures them.

import simd

/// The centre, radii and rotation of a circle or ellipse, and how much of it there is.
public struct ConicShape: Sendable, Equatable {
    public var center: SIMD2<Double>
    /// The larger radius; the radius of a circle.
    public var major: Double
    /// The smaller radius; the radius of a circle.
    public var minor: Double
    /// The direction of the major axis in degrees, from 0 up to 180.
    public var rotationDeg: Double
    /// The angle of it drawn, in degrees; 360 for the whole.
    public var sweepDeg: Double

    public init(
        center: SIMD2<Double>, major: Double, minor: Double, rotationDeg: Double = 0,
        sweepDeg: Double = 360
    ) {
        self.center = center
        self.major = major
        self.minor = minor
        let turned = rotationDeg.truncatingRemainder(dividingBy: 180)
        self.rotationDeg = turned < 0 ? turned + 180 : turned
        self.sweepDeg = sweepDeg
    }

    /// A circle or arc of one radius.
    public static func circle(
        center: SIMD2<Double>, radius: Double, sweepDeg: Double = 360
    ) -> ConicShape {
        ConicShape(center: center, major: radius, minor: radius, sweepDeg: sweepDeg)
    }

    /// The angle between the major axes of two ellipses, in degrees from 0 to 90.
    public func rotationError(to other: ConicShape) -> Double {
        let difference = abs(rotationDeg - other.rotationDeg)
        return min(difference, 180 - difference)
    }
}
