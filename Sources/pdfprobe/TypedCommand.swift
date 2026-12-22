// TypedCommand.swift
// pdfprobe
//
// `pdfprobe typed <folder>`: every synthetic pair under a folder (found by its manifest.json),
// scored against its DXF, with the tables of `TypedReport` and, with `--tsv`, three tables for
// looking further: `truth.tsv` (one row for each truth entity), `fits.tsv` (each recovered circle,
// arc or ellipse and what it lies on) and `conics.tsv` (the error of each against its truth).

#if os(macOS)
    import Foundation
    import TypedScoring

    /// The results of the workers, kept by the place of their pair so the order does not depend on
    /// which finished first.
    private final class TypedResults: @unchecked Sendable {
        private let lock = NSLock()
        private var next = 0
        private var results: [TypedPairResult?]

        init(count: Int) { results = Array(repeating: nil, count: count) }

        func take() -> Int? {
            lock.lock()
            defer { lock.unlock() }
            guard next < results.count else { return nil }
            next += 1
            return next - 1
        }

        func store(_ result: TypedPairResult, at index: Int) {
            lock.lock()
            defer { lock.unlock() }
            results[index] = result
        }

        var all: [TypedPairResult] {
            lock.lock()
            defer { lock.unlock() }
            return results.compactMap { $0 }
        }
    }

    private func manifests(in folder: URL) -> [URL] {
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        var found: [URL] = []
        while let next = walker?.nextObject() as? URL {
            if next.lastPathComponent == "manifest.json" { found.append(next) }
        }
        return found.sorted { $0.path < $1.path }
    }

    func typedCommand(_ raw: [String]) {
        // The options of `fittedDrawing()` are the tool's flags for it, as for `arcs`.
        let (options, remaining) = arcOptions(raw)
        var rest = remaining
        func take(_ flag: String) -> String? {
            guard let at = rest.firstIndex(of: flag) else { return nil }
            guard at + 1 < rest.count else {
                print("\(flag) needs a value")
                exit(2)
            }
            let value = rest[at + 1]
            rest.removeSubrange(at...(at + 1))
            return value
        }
        let tables = take("--tsv")
        let jobs = take("--jobs").flatMap(Int.init) ?? ProcessInfo.processInfo.activeProcessorCount
        let only = (producer: take("--producer"), solid: take("--solid"), sheet: take("--sheet"))
        let sensitivity = !rest.contains("--no-sensitivity")
        rest.removeAll { $0 == "--no-sensitivity" }
        guard let folder = rest.first, rest.count == 1 else {
            print(
                "usage: pdfprobe typed [--tsv <folder>] [--jobs <n>] [--producer <id>] "
                    + "[--solid <id>] [--sheet <id>] [--no-sensitivity] [arcs flags] <folder>")
            exit(2)
        }
        let found = manifests(in: URL(fileURLWithPath: folder)).filter { url in
            let parts = url.pathComponents.dropLast().suffix(3)
            guard parts.count == 3 else { return true }
            let names = Array(parts)
            return (only.solid.map { $0 == names[0] } ?? true)
                && (only.sheet.map { $0 == names[1] } ?? true)
                && (only.producer.map { $0 == names[2] } ?? true)
        }
        guard !found.isEmpty else {
            print("no manifest.json under \(folder)")
            exit(1)
        }
        let started = Date()
        let store = TypedResults(count: found.count)
        DispatchQueue.concurrentPerform(iterations: max(1, jobs)) { _ in
            while let index = store.take() {
                let result = typedPair(found[index], sensitivity: sensitivity, options: options)
                store.store(result, at: index)
            }
        }
        let results = store.all
        let elapsed = Date().timeIntervalSince(started)
        TypedReport(results: results, seconds: elapsed).print()
        if let tables {
            do {
                try TypedTables.write(results, to: URL(fileURLWithPath: tables))
            } catch {
                print("cannot write the tables: \(error)")
                exit(1)
            }
        }
    }
#endif
