import Foundation
import Testing
@testable import GameCore

/// Files exactly as version 1.0 wrote them. Phones out there hold files like these.
///
/// If a test here fails, an update would set those files aside as damaged, and players would
/// lose their scores. Teach the type to read the old text. Never change the text to fit the type.
@Suite("Files from version 1.0")
struct SavedFilesTests {
    @Test func dailyLogStillOpens() throws {
        let saved = """
        {"bests":{"3":900,"5":8510},"scores":{"5":{"bricksLeft":0,"graph":["quiet","bricks","lost","best","merged"],\
        "points":8510,"seconds":94,"stars":3}},"unfinished":{"6":{"board":{"id":"daily-6","name":"Side project",\
        "rows":["34G4434343444","0100001000110","1110011000010","3022222221322","0000011101000","1111011111112",\
        "2233332233332"]},"entries":[[0,6400],[0,-1],[119,4800],[199,-2]],"lastTick":240,"rulesVersion":1,\
        "seed":1942736204}}}
        """
        let log = try JSONDecoder().decode(DailyLog.self, from: Data(saved.utf8))
        guard case .scored(let score) = log.status(of: 5, today: 6) else {
            Issue.record("The scored try is gone")
            return
        }
        #expect(score.points == 8510)
        #expect(score.stars == 3)
        #expect(score.graph == [.quiet, .bricks, .lost, .best, .merged])
        #expect(log.best(on: 3) == 900)
        // New rules end old tries on purpose. See `DailyLog.status`.
        if Rules.version == 1, case .unfinished(let replay) = log.status(of: 6, today: 6) {
            #expect(replay.play()?.tick == 240)
        } else if Rules.version == 1 {
            Issue.record("The unfinished try is gone")
        }
    }

    @Test func highScoresStillOpen() throws {
        let saved = """
        {"bests":{"daily-5":12480,"octocat/2026-Q4":9000},"top":[{"name":"Daily #5","points":12480,"wall":"daily-5"},\
        {"name":"Q4 2026","points":9000,"wall":"octocat/2026-Q4"}]}
        """
        let scores = try JSONDecoder().decode(HighScores.self, from: Data(saved.utf8))
        #expect(scores.top.map(\.points) == [12480, 9000])
        #expect(scores.top.map(\.name) == ["Daily #5", "Q4 2026"])
        #expect(scores.best(on: "octocat/2026-Q4") == 9000)
    }
}
