import Foundation

/// When the host sends a screen item to an iPad again.
///
/// A script often sets the same thing every tick ("⤵ the rope is coming!"
/// while you stand on the bridge, a timer that only changes once a second).
/// Every item that arrives makes the iPad redraw its whole game screen, so
/// sixty a second made a game heavy for the players still in it and light
/// for those already out (suggestion box, 2026-11-23). A changed item always
/// goes at once; the same one again only after `interval`, so an iPad that
/// somehow missed it still gets it.
public enum ScreenResend {
    /// Seconds before the same item is sent again.
    public static let interval: Double = 2

    public static func shouldSend(changed: Bool, lastSent: Double?, now: Double) -> Bool {
        if changed { return true }
        guard let lastSent, lastSent <= now else { return true }
        return now - lastSent >= interval
    }
}
