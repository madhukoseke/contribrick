import CoreGraphics
import GameCore
import Testing
@testable import ContribrickNotch

struct MacSessionTests {
    /// Plays for a while at 60 frames a second.
    private func play(_ session: MacSession, seconds: Double, from start: Double = 0) -> Frame {
        var frame = session.frame(at: start)
        for tick in 1...Int(seconds * 60) { frame = session.frame(at: start + Double(tick) / 60) }
        return frame
    }

    private func launched() -> MacSession {
        let session = MacSession(today: { 27 })
        session.click()
        _ = play(session, seconds: 0.2)
        return session
    }

    @Test func playsTheSameWallAsTheIPhone() {
        let game = MacSession(today: { 27 }).frame(at: 0).game
        #expect(game.fingerprint == Game(board: Daily.board(27), seed: Daily.seed(for: 27)).fingerprint)
    }

    @Test func waitsForAClick() {
        let session = MacSession(today: { 27 })
        _ = play(session, seconds: 1)
        #expect(session.isWaitingToLaunch && !session.hasLaunched)
        session.click()
        _ = play(session, seconds: 0.2, from: 1)
        #expect(session.hasLaunched && !session.isWaitingToLaunch)
    }

    @Test func paddleFollowsThePointerAndStaysOnTheField() {
        let session = MacSession(today: { 27 })
        session.steer(to: 200)
        #expect(abs(play(session, seconds: 0.5).game.paddle.x - 200) < 1)
        session.steer(to: 9_000)
        let paddle = play(session, seconds: 0.5, from: 1).game.paddle
        #expect(paddle.x + paddle.width / 2 <= Rules.right + 0.1)
    }

    @Test func spacePullsWhileTheBallFlies() {
        let session = launched()
        let before = session.pulls
        session.space()
        let frame = play(session, seconds: 0.1, from: 1)
        #expect(session.pulls <= before - 0.9 && frame.game.pullTime > 0)
    }

    @Test func closingPausesAndClickingCarriesOn() {
        let session = launched()
        session.closed()
        #expect(session.stage == .paused)
        let before = session.frame(at: 5).game.tick
        #expect(play(session, seconds: 1, from: 6).game.tick == before)
        session.opened()
        #expect(session.stage == .paused)
        session.click()
        #expect(play(session, seconds: 1, from: 20).game.tick > before)
    }

    @Test func closingBeforeTheFirstLaunchDoesNotPause() {
        let session = MacSession(today: { 27 })
        session.closed()
        #expect(session.stage == .playing)
    }

    @Test func losingShowsAResultAndSpaceStartsOver() {
        let session = MacSession(today: { 27 })
        var time = 0.0
        while session.stage != .finished, time < 600 {
            // Keep away from the ball.
            let ball = session.frame(at: time).game.balls.first?.x ?? 0
            session.steer(to: ball > Rules.width / 2 ? 0 : Rules.width)
            session.click()
            time += 1.0 / 60
        }
        #expect(session.result?.stars == 0)
        session.space()
        #expect(session.stage == .playing && session.result == nil && session.lives == Rules.startingLives)
    }

    @Test func aNewDayBringsANewWallButNeverInterruptsAGame() {
        var day = 27
        let fresh = MacSession(today: { day })
        let playing = MacSession(today: { day })
        playing.click()
        _ = play(playing, seconds: 0.2)
        playing.closed()
        day = 28
        fresh.opened()
        playing.opened()
        #expect(fresh.frame(at: 0).game.board.id == Daily.board(28).id)
        #expect(playing.frame(at: 9).game.board.id == Daily.board(27).id)
    }
}

struct NotchGeometryTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 932)

    @Test func findsTheNotch() {
        let notch = NotchGeometry.notch(screen: screen, leftWidth: 630, rightWidth: 630, height: 32)
        #expect(notch == CGRect(x: 630, y: 900, width: 180, height: 32))
        #expect(NotchGeometry.notch(screen: screen, leftWidth: 720, rightWidth: 720, height: 0) == nil)
    }

    @Test func panelHangsFromTheTopAndFitsShortScreens() {
        let size = CGSize(width: 360, height: 720)
        let tall = NotchGeometry.panel(screen: screen, visibleBottom: 0, centerX: 720, topInset: 32, wanted: size)
        #expect(tall == CGRect(x: 540, y: 180, width: 360, height: 752))
        let short = NotchGeometry.panel(
            screen: CGRect(x: -1280, y: 100, width: 1280, height: 640), visibleBottom: 170,
            centerX: -640, topInset: 24, wanted: size
        )
        #expect(short.maxY == 740 && short.minY == 178)
    }
}
