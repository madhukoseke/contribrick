import Foundation
import Testing
@testable import GameCore

@Suite("High scores")
struct HighScoresTests {
    @Test func bestGamesComeFirst() {
        var scores = HighScores()
        #expect(scores.record(500, wall: "a", name: "A") == 1)
        #expect(scores.record(900, wall: "b", name: "B") == 1)
        #expect(scores.record(700, wall: "a", name: "A") == 2)
        #expect(scores.top.map(\.points) == [900, 700, 500])
        #expect(scores.best(on: "a") == 700)
        #expect(scores.best(on: "never played") == 0)
    }

    @Test func aTieKeepsTheOlderGameAhead() {
        var scores = HighScores()
        scores.record(500, wall: "old", name: "Old")
        #expect(scores.record(500, wall: "new", name: "New") == 2)
        #expect(scores.top.map(\.wall) == ["old", "new"])
    }

    @Test func theListIsShortButEveryWallKeepsItsBest() {
        var scores = HighScores()
        for points in 1...HighScores.places { scores.record(points * 100, wall: "a", name: "A") }
        #expect(scores.record(50, wall: "b", name: "B") == nil)
        #expect(scores.best(on: "b") == 50)
        #expect(scores.record(1050, wall: "c", name: "C") == 1)
        #expect(scores.top.count == HighScores.places)
        #expect(scores.top.last?.points == 200)
    }

    @Test func aGameWithNoPointsIsNotListed() {
        var scores = HighScores()
        #expect(scores.record(0, wall: "a", name: "A") == nil)
        #expect(scores.top.isEmpty)
    }

    @Test func survivesSaving() throws {
        var scores = HighScores()
        scores.record(500, wall: "octocat/2026-Q4", name: "Q4 2026")
        let copy = try JSONDecoder().decode(HighScores.self, from: JSONEncoder().encode(scores))
        #expect(copy == scores)
        #expect(copy.best(on: "octocat/2026-Q4") == 500)
    }
}
