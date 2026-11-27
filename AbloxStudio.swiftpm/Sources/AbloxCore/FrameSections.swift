import Foundation

/// The second line of Settings → Graphics → "Show frame rate": how long each
/// part of a frame took, and how often the game screen was redrawn.
///
/// Asked for by the Last Survivor Games lag reports: knowing which part is
/// slow on a real iPad, while playing and once out, says what to make
/// lighter next.
public enum FrameSections {
    /// The parts, in the order `GameViewport.tick` times them: the world,
    /// moving, the camera and sky, words and names, the rest.
    public static let count = 5

    /// Milliseconds per frame for each part, then redraws per second, e.g.
    /// "1.2 0.4 0.3 0.8 0.5 ms · 12 redraws/s".
    public static func line(seconds: [Double], frames: Int, screenUpdates: Int, over duration: Double) -> String {
        let perFrame = Double(Swift.max(frames, 1))
        let parts = (0..<count).map { index -> String in
            let value = index < seconds.count ? seconds[index] : 0
            let milliseconds = value.isFinite ? Swift.max(0, value) / perFrame * 1000 : 0
            return String(format: "%.1f", milliseconds)
        }
        let rate = duration > 0 && duration.isFinite ? Double(screenUpdates) / duration : 0
        let redraws = Int(rate.rounded())
        return parts.joined(separator: " ") + " ms · " + L("{} redraws/s", String(redraws))
    }
}
