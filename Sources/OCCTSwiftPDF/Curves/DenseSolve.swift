// DenseSolve.swift
// OCCTSwiftPDF
//
// Small dense linear algebra for the curve fits: a symmetric positive definite solve and an inverse,
// on row-major arrays. The systems are a few tens of unknowns at most.

import Foundation

enum DenseSolve {
    /// Solves `a x = b` for each right-hand side, where `a` is a symmetric positive definite
    /// `n` by `n` matrix in row-major order, by Cholesky; `nil` if `a` is not positive definite.
    static func cholesky(_ a: [Double], count n: Int, rhs: [[Double]]) -> [[Double]]? {
        var l = [Double](repeating: 0, count: n * n)
        for i in 0..<n {
            for j in 0...i {
                var sum = a[i * n + j]
                for k in 0..<j { sum -= l[i * n + k] * l[j * n + k] }
                if i == j {
                    guard sum > 0, sum.isFinite else { return nil }
                    l[i * n + i] = sum.squareRoot()
                } else {
                    l[i * n + j] = sum / l[j * n + j]
                }
            }
        }
        return rhs.map { b in
            var y = [Double](repeating: 0, count: n)
            for i in 0..<n {
                var sum = b[i]
                for k in 0..<i { sum -= l[i * n + k] * y[k] }
                y[i] = sum / l[i * n + i]
            }
            var x = [Double](repeating: 0, count: n)
            for i in stride(from: n - 1, through: 0, by: -1) {
                var sum = y[i]
                for k in (i + 1)..<n { sum -= l[k * n + i] * x[k] }
                x[i] = sum / l[i * n + i]
            }
            return x
        }
    }

    /// The inverse of a symmetric positive definite matrix, or `nil`.
    static func inverse(_ a: [Double], count n: Int) -> [Double]? {
        let identity: [[Double]] = (0..<n).map { column in
            (0..<n).map { $0 == column ? 1.0 : 0.0 }
        }
        guard let columns = cholesky(a, count: n, rhs: identity) else { return nil }
        var out = [Double](repeating: 0, count: n * n)
        for column in 0..<n {
            for row in 0..<n { out[row * n + column] = columns[column][row] }
        }
        return out
    }
}
