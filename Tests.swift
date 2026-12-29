import XCTest
@testable import RouteVoice

final class SequenceTests: XCTestCase {
    let legs = [[Step(meters: 300, seconds: 30, text: "Head north on King St"),
                 Step(meters: 3000, seconds: 180, text: "Turn right onto Main St\nDestination will be on the right")]]
    func testWording() {
        XCTAssertEqual(makeCues(legs).map { $0.text }, [
            "Head north on King Street.", "In 200 metres, turn right onto Main Street.", "Turn right onto Main Street.",
            "Continue straight for 3 kilometres.", "In 500 metres, your destination will be on the right.", "In 200 metres, your destination will be on the right.",
            "You have arrived at your destination. It is on the right."])
    }
    func testSpokenInOrderAtEverySpeed() {
        for speed in [1.0, 1.5, 2.0] {
            var sim = Sim(legs: legs), heard: [String] = [], busy = 0
            for _ in 0..<5000 where !sim.done {
                if let t = sim.tick(0.25 * speed, busy: busy > 0) { heard.append(t); busy = 16 }
                busy -= 1
            }
            XCTAssertEqual(heard, sim.cues.map { $0.text })
        }
    }
}
