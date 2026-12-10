import Foundation

/// A deliberately tiny Gherkin runner: `.feature` files in, plain Swift step definitions out, no dependency.
/// Only Given/When/Then/And/But and Scenario are understood; a step without a definition fails the run.
final class Steps {
    typealias Body = (World, [String]) throws -> Void
    private var table: [(NSRegularExpression, Body)] = []
    func on(_ pattern: String, _ body: @escaping Body) {
        table.append((try! NSRegularExpression(pattern: "^" + pattern + "$"), body))
    }
    func run(_ text: String, world: World) throws {
        let range = NSRange(text.startIndex..., in: text)
        for (regex, body) in table {
            guard let match = regex.firstMatch(in: text, range: range) else { continue }
            let groups = (1..<match.numberOfRanges).map { String(text[Range(match.range(at: $0), in: text)!]) }
            return try body(world, groups)
        }
        throw Failure("no step definition for: \(text)")
    }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

func check<T: Equatable>(_ actual: T, _ expected: T, _ what: String) throws {
    if actual != expected { throw Failure("\(what): expected \(expected), got \(actual)") }
}

/// Runs every scenario of every feature file in `directory`; returns the number of failures.
func runFeatures(in directory: URL, steps: Steps, world make: () -> World) -> Int {
    let files = ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
        .filter { $0.pathExtension == "feature" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    var failures = 0, total = 0
    for file in files {
        var scenario = "", lines: [String] = []
        func finish() {
            guard !scenario.isEmpty else { return }
            total += 1
            let world = make()
            do { for line in lines { try steps.run(line, world: world) }; print("  ✓ \(scenario)") }
            catch { failures += 1; print("  ✗ \(scenario)\n      \(error)") }
        }
        print(file.lastPathComponent)
        for raw in (try? String(contentsOf: file, encoding: .utf8))?.split(separator: "\n") ?? [] {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Scenario:") { finish(); scenario = String(line.dropFirst(9)).trimmingCharacters(in: .whitespaces); lines = [] }
            else if let keyword = ["Given ", "When ", "Then ", "And ", "But "].first(where: line.hasPrefix) { lines.append(String(line.dropFirst(keyword.count))) }
        }
        finish()
    }
    print("\(total - failures)/\(total) scenarios passed")
    return failures
}
