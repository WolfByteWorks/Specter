// The timing rules that keep a speaker awake, apart from the app so they can be tested.

/// How often the tone plays, in minutes. All stay well under the 10 minutes some speakers wait
/// after "paused" before they shut off.
public enum Interval {
    public static let choices = [1, 5, 8]

    /// The interval to use for a saved setting. 10 and 15 minutes were removed for cutting it too close.
    public static func from(saved: Int) -> Int {
        if choices.contains(saved) { return saved }
        return saved == 10 || saved == 15 ? 8 : 1
    }
}

/// Decides which tones also tell the speaker "playing". macOS shows its volume pop-up each time,
/// so that happens at most every 5 minutes, not with every 1-minute tone.
public struct PlayingSignal {
    /// 5 minutes, less 10 seconds so timer drift can't push it to the sixth tone.
    static let spacing = Duration.seconds(5 * 60 - 10)
    private var last: ContinuousClock.Instant?

    public init() {}

    /// Forgets the last signal, so the next tone sends one. Used when the timer (re)starts:
    /// otherwise the next chance could be a whole interval away, too late for the speaker.
    public mutating func reset() { last = nil }

    /// True, and remembered as sent, when a tone at `now` should also signal "playing".
    public mutating func isDue(at now: ContinuousClock.Instant) -> Bool {
        if let last, now - last < Self.spacing { return false }
        last = now
        return true
    }
}
