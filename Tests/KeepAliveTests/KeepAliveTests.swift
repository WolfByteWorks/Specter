import XCTest
@testable import KeepAlive

final class KeepAliveTests: XCTestCase {
    /// Some speakers shut off 10 minutes after "paused"; keep at least 90 seconds clear of that.
    private let limit = Duration.seconds(8.5 * 60)

    /// Longest time between "playing" signals over 3 hours, when the timer starts at 0 and is
    /// restarted (resume or new interval) `restart` seconds later.
    private func longestGap(first: Int, then second: Int, restart: Int) -> Duration {
        let zero = ContinuousClock.now
        var signal = PlayingSignal(), sent: [Int] = []
        func tone(_ second: Int) {
            if signal.isDue(at: zero + .seconds(second)) { sent.append(second) }
        }
        signal.reset()
        for t in stride(from: 0, to: restart, by: first * 60) { tone(t) }
        signal.reset()
        for t in stride(from: restart, to: 3 * 3600, by: second * 60) { tone(t) }
        return .seconds(zip(sent, sent.dropFirst()).map { $1 - $0 }.max() ?? .max)
    }

    func testSpeakerNeverWaitsTooLongForPlaying() {
        for first in Interval.choices {
            for second in Interval.choices {
                for restart in stride(from: 5, through: 1200, by: 5) {
                    let gap = longestGap(first: first, then: second, restart: restart)
                    XCTAssertLessThanOrEqual(gap, limit, "\(first) to \(second) min, restarted at \(restart) s")
                }
            }
        }
    }

    func testOneMinuteTonesSignalEveryFifthTimeDespiteDrift() {
        let zero = ContinuousClock.now
        var signal = PlayingSignal()
        // Tones up to a second early.
        let sent = (0..<60).filter { signal.isDue(at: zero + .seconds(Double($0) * 60 - ($0 % 2 == 0 ? 0 : 1))) }
        XCTAssertEqual(sent, Array(stride(from: 0, to: 60, by: 5)))
    }

    func testSavedIntervals() {
        XCTAssertEqual([0, 1, 5, 8, 10, 15, 99].map(Interval.from(saved:)), [1, 1, 5, 8, 8, 8, 1])
    }
}
