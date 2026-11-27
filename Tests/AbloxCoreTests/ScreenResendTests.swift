import XCTest
@testable import AbloxCore

/// Last Survivor Games was heavy while playing and light once out: the game
/// set the same warning every tick for the players still in it, and every
/// screen item makes the iPad redraw its whole game screen (suggestion box,
/// 2026-11-23).
final class ScreenResendTests: RuntimeTestCase {

    private func screenItems(_ peer: PeerID, _ effects: [GameRuntime.Effect]) -> [ScriptEffect] {
        scripted(peer, effects).filter {
            switch $0 {
            case .ui, .removeUI: return true
            default: return false
            }
        }
    }

    func testTheRuleItself() {
        XCTAssertTrue(ScreenResend.shouldSend(changed: true, lastSent: 1, now: 1))
        XCTAssertTrue(ScreenResend.shouldSend(changed: false, lastSent: nil, now: 1))
        XCTAssertFalse(ScreenResend.shouldSend(changed: false, lastSent: 1, now: 2.5))
        XCTAssertTrue(ScreenResend.shouldSend(changed: false, lastSent: 1, now: 3))
        XCTAssertTrue(ScreenResend.shouldSend(changed: false, lastSent: 9, now: 1), "a clock that went back")
    }

    func testTheSameItemEveryTickIsSentOnceAndThenNowAndAgain() {
        let game = game(#"""
        on tick(dt)
          for p in players() do
            p.ui_text("warn", "Jump!", {at: "center"})
            ui_text("clock", "Time", {at: "top"})
          end
        end
        """#)
        startWithBoth(game)
        var sent: [ScriptEffect] = []
        for step in 1...60 { sent += screenItems(alice, game.advance(to: Double(step) / 60)) }
        // One of each in the first second, not sixty.
        XCTAssertEqual(sent.count, 2)
        var later: [ScriptEffect] = []
        for step in 61...150 { later += screenItems(alice, game.advance(to: Double(step) / 60)) }
        XCTAssertEqual(later.count, 2, "sent again after two seconds, for an iPad that missed it")
    }

    func testAChangedItemGoesAtOnce() {
        let game = game(#"""
        let n = 0
        on tick(dt)
          n = n + 1
          for p in players() do p.ui_text("count", "" + n, {at: "top"}) end
        end
        """#)
        startWithBoth(game)
        var sent: [ScriptEffect] = []
        for step in 1...10 { sent += screenItems(bob, game.advance(to: Double(step) * 0.1)) }
        XCTAssertEqual(sent.count, 10)
        XCTAssertEqual(screen(bob, game.advance(to: 1.1)).element("count")?.text, "11")
    }

    func testTakingAwayWhatIsNotThereIsNotSentEveryTick() {
        let game = game(#"""
        on tick(dt)
          for p in players() do p.ui_remove("warn") end
        end
        """#)
        startWithBoth(game)
        var sent: [ScriptEffect] = []
        for step in 1...60 { sent += screenItems(alice, game.advance(to: Double(step) / 60)) }
        XCTAssertLessThanOrEqual(sent.count, 1)
    }

    func testAnItemShownAgainAfterItWasTakenAwayArrives() {
        let game = game(#"""
        let shown = true
        on tick(dt)
          for p in players() do
            if shown then p.ui_text("warn", "Jump!", {}) else p.ui_remove("warn") end
          end
          shown = not shown
        end
        """#)
        startWithBoth(game)
        var state = ScriptedPlayerState()
        for step in 1...9 {
            scripted(alice, game.advance(to: Double(step) * 0.1)).forEach { state.apply($0) }
            XCTAssertEqual(state.element("warn") != nil, step % 2 == 1, "step \(step)")
        }
    }

    func testAPlayersOwnItemComesBackAfterTheSameNameWasTakenFromEveryone() {
        let game = game(#"""
        let ticks = 0
        on tick(dt)
          ticks = ticks + 1
          for p in players() do p.ui_text("tip", "Hi", {}) end
          if ticks == 3 then ui_remove("tip") end
        end
        """#)
        startWithBoth(game)
        var state = ScriptedPlayerState()
        for step in 1...4 {
            scripted(alice, game.advance(to: Double(step) * 0.1)).forEach { state.apply($0) }
        }
        XCTAssertEqual(state.element("tip")?.text, "Hi")
    }

    func testTheFrameRateLine() {
        let line = FrameSections.line(seconds: [0.012, 0.004, 0.003, 0.008, 0.005], frames: 10,
                                      screenUpdates: 6, over: 0.5)
        XCTAssertTrue(line.hasPrefix("1.2 0.4 0.3 0.8 0.5 ms · "), line)
        XCTAssertTrue(line.contains("12"), line)
        XCTAssertFalse(FrameSections.line(seconds: [], frames: 0, screenUpdates: 0, over: 0).isEmpty)
    }
}
