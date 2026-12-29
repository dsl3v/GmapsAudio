import Foundation

struct Step { var meters: Double; var seconds: Double; var text: String }
struct Cue: Equatable { var at: Double; var text: String }

func expand(_ s: String) -> String {
    var t = s.replacingOccurrences(of: "/", with: ", ")
    for (a, b) in [("St","Street"),("Rd","Road"),("Ave","Avenue"),("Blvd","Boulevard"),("Dr","Drive"),("Hwy","Highway"),("Pkwy","Parkway")] {
        t = t.replacingOccurrences(of: "\\b\(a)\\b\\.?(?! [A-Z][a-z])", with: b, options: .regularExpression)
    }
    return t
}
func first(_ s: String) -> String { expand(s.components(separatedBy: "\n")[0]) }
func distanceText(_ m: Double) -> String {
    if m < 950 { return "\(max(10, Int((m / 50).rounded()) * 50)) metres" }
    let k = (m / 100).rounded() / 10
    if k == 1 { return "1 kilometre" }
    return (k == k.rounded() ? "\(Int(k))" : String(format: "%.1f", k)) + " kilometres"
}
func lower(_ s: String) -> String { s.prefix(1).lowercased() + s.dropFirst() }

/// legs -> spoken cues, ordered by distance along the whole route
func makeCues(_ legs: [[Step]]) -> [Cue] {
    var cues: [Cue] = []
    var start = 0.0
    func add(_ at: Double, _ text: String) { cues.append(Cue(at: max(at, cues.last?.at ?? 0), text: text)) }
    for (n, leg) in legs.enumerated() where !leg.isEmpty {
        let finalLeg = n == legs.count - 1
        add(start, first(leg[0].text) + ".")
        let all = leg.map { $0.text }.joined(separator: "\n").lowercased()
        let side = all.contains("destination will be on the left") ? "left" : all.contains("destination will be on the right") ? "right" : nil
        var p = start
        for i in leg.indices {
            let from = p, len = leg[i].meters
            p += len
            let arriving = i == leg.count - 1
            let next = arriving ? "" : first(leg[i + 1].text)
            if len > 2000 { add(from + 30, "Continue straight for \(distanceText(len)).") }
            for (d, minimum) in [(2000.0, 2500.0), (500, 650), (200, 250)] where len > minimum {
                if d == 2000 && arriving { continue }
                if d == 200 && len > 650 && !arriving { continue }
                let what: String
                if arriving {
                    let place = finalLeg ? "your destination" : "stop \(n + 1)"
                    what = side.map { "\(place) will be on the \($0)" } ?? "you will reach \(place)"
                } else { what = lower(next) }
                add(p - d, "In \(distanceText(d)), \(what).")
            }
            if arriving {
                let place = finalLeg ? "your destination" : "stop \(n + 1)"
                add(p, "You have arrived at \(place)." + (side.map { " It is on the \($0)." } ?? ""))
            } else { add(max(from + 5, p - 40), next + ".") }
        }
        start = p
    }
    return cues
}

/// Simulated car. It waits while the voice is busy, so prompts never overlap or reorder.
struct Sim {
    let steps: [Step]; let cues: [Cue]
    var d = 0.0, next = 0
    init(legs: [[Step]]) { steps = legs.flatMap { $0 }; cues = makeCues(legs) }
    var total: Double { steps.reduce(0) { $0 + $1.meters } }
    var done: Bool { next >= cues.count && d >= total }
    var position: (index: Int, left: Double) {
        var end = 0.0
        for (i, s) in steps.enumerated() { end += s.meters; if d < end { return (i, end - d) } }
        return (max(0, steps.count - 1), 0)
    }
    var secondsLeft: Double {
        let (i, left) = position
        guard steps.indices.contains(i) else { return 0 }
        return steps.dropFirst(i + 1).reduce(steps[i].seconds * left / max(1, steps[i].meters)) { $0 + $1.seconds }
    }
    var road: String {
        for s in steps.prefix(position.index + 1).reversed() {
            let t = first(s.text)
            if let r = t.range(of: " onto ") ?? t.range(of: " on ") {
                return String(t[r.upperBound...]).components(separatedBy: " toward")[0]
            }
        }
        return "Local road"
    }
    var turn: String { position.index + 1 < steps.count ? first(steps[position.index + 1].text) : "Arrive" }
    mutating func tick(_ dt: Double, busy: Bool) -> String? {
        let s = steps[position.index]
        d = min(total, d + dt * s.meters / max(1, s.seconds))
        guard next < cues.count, d >= cues[next].at - 0.01 else { return nil }
        d = cues[next].at
        if busy { return nil }
        next += 1
        return cues[next - 1].text
    }
    mutating func skip() -> String? {
        guard next < cues.count else { return nil }
        d = cues[next].at; next += 1
        return cues[next - 1].text
    }
}
