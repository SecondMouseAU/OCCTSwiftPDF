// Ellipse.swift
// OCCTSwiftPDF
//
// An ellipse in the plane, in the terms a DXF `ELLIPSE` has: a centre, a major axis and the ratio of
// the minor to the major, with a parameter that runs counterclockwise from the major axis.

import Foundation

/// An ellipse in the plane.
struct Ellipse: Equatable, Sendable {
    var centre: SIMD2<Double>
    /// The semi-major axis, at least ``minor``.
    var major: Double
    /// The semi-minor axis.
    var minor: Double
    /// The direction of the major axis from the x axis, in radians from 0 up to pi.
    var angle: Double

    /// The minor axis over the major, at most 1.
    var ratio: Double { minor / major }

    /// The major axis as a vector from the centre, as a DXF `ELLIPSE` has it.
    var majorAxis: SIMD2<Double> { SIMD2(major * cos(angle), major * sin(angle)) }

    /// `p` in the ellipse's own axes: along the major axis, then along the minor.
    func local(_ p: SIMD2<Double>) -> SIMD2<Double> {
        let d = p - centre
        let c = cos(angle)
        let s = sin(angle)
        return SIMD2(c * d.x + s * d.y, -s * d.x + c * d.y)
    }

    /// The point at parameter `t`, counterclockwise from the major axis.
    func point(atParameter t: Double) -> SIMD2<Double> {
        let c = cos(angle)
        let s = sin(angle)
        let u = major * cos(t)
        let v = minor * sin(t)
        return SIMD2(centre.x + c * u - s * v, centre.y + s * u + c * v)
    }

    /// The parameter of the point of the ellipse that lies in the direction of `p` in the ellipse's
    /// own axes scaled to a circle: the angle of `(u / major, v / minor)`.
    func parameter(of p: SIMD2<Double>) -> Double {
        let q = local(p)
        return atan2(q.y / minor, q.x / major)
    }

    /// The distance of `p` from the ellipse itself, positive outside, by Newton's steps on the
    /// foot point.
    func deviation(of p: SIMD2<Double>) -> Double {
        let q = local(p)
        // The foot point is found in the first quadrant, where the ellipse is symmetric.
        let x = abs(q.x)
        let y = abs(q.y)
        var t = atan2(y * major, x * minor)
        for _ in 0..<8 {
            let ct = cos(t)
            let st = sin(t)
            // The derivative of the squared distance to (a cos t, b sin t), and its slope.
            let ex = major * ct - x
            let ey = minor * st - y
            let first = -major * st * ex + minor * ct * ey
            let second =
                major * major * st * st + minor * minor * ct * ct - major * ct * ex
                - minor * st * ey
            guard abs(second) > 1e-300 else { break }
            let next = min(max(t - first / second, 0), Double.pi / 2)
            if abs(next - t) < 1e-13 {
                t = next
                break
            }
            t = next
        }
        let dx = major * cos(t) - x
        let dy = minor * sin(t) - y
        let distance = (dx * dx + dy * dy).squareRoot()
        let inside = (x / major) * (x / major) + (y / minor) * (y / minor) < 1
        return inside ? -distance : distance
    }

    /// The first-order distance of `p` from the ellipse, positive outside.
    ///
    /// It is the implicit function over the length of its gradient: the distance to the first
    /// order where `p` is near the ellipse, and it costs no iteration.
    func approximateDeviation(of p: SIMD2<Double>) -> Double {
        let q = local(p)
        let f = (q.x / major) * (q.x / major) + (q.y / minor) * (q.y / minor) - 1
        let gx = 2 * q.x / (major * major)
        let gy = 2 * q.y / (minor * minor)
        let size = (gx * gx + gy * gy).squareRoot()
        return size > 1e-300 ? f / size : -minor
    }

    /// The ellipse with `major >= minor` and the angle in range, whichever way round the two axes
    /// were given.
    static func canonical(
        centre: SIMD2<Double>, _ first: Double, _ second: Double, angle: Double
    ) -> Ellipse {
        var (major, minor, angle) = (first, second, angle)
        if minor > major {
            swap(&major, &minor)
            angle += Double.pi / 2
        }
        angle = angle.truncatingRemainder(dividingBy: Double.pi)
        if angle < 0 { angle += Double.pi }
        return Ellipse(centre: centre, major: major, minor: minor, angle: angle)
    }
}
