import Foundation
import Testing
@testable import GameCore

@Suite("Progress on your own graph")
struct GraphProgressTests {
    @Test func aWorseGameNeverTakesStarsAway() {
        var progress = GraphProgress()
        progress.record(stars: 2, wall: "octocat/2026-Q1")
        progress.record(stars: 1, wall: "octocat/2026-Q1")
        #expect(progress.stars(on: "octocat/2026-Q1") == 2)
        progress.record(stars: 3, wall: "octocat/2026-Q1")
        #expect(progress.stars(on: "octocat/2026-Q1") == 3)
    }

    @Test func aLostGameIsNotProgress() {
        var progress = GraphProgress()
        progress.record(stars: 0, wall: "octocat/2026-Q1")
        #expect(progress.stars(on: "octocat/2026-Q1") == nil)
        #expect(progress == GraphProgress())
    }

    @Test func accountsDoNotMix() {
        var progress = GraphProgress()
        progress.record(stars: 3, wall: "octocat/2026-Q1")
        #expect(progress.stars(on: "hubot/2026-Q1") == nil)
    }

    @Test func survivesSaving() throws {
        var progress = GraphProgress()
        progress.record(stars: 3, wall: "octocat/2026-best")
        let copy = try JSONDecoder().decode(GraphProgress.self, from: JSONEncoder().encode(progress))
        #expect(copy == progress)
    }

    /// Unlike the 1.0 files, this one can gain and lose fields without being set aside as damaged.
    @Test func opensFilesFromOtherVersions() throws {
        let older = try JSONDecoder().decode(GraphProgress.self, from: Data("{}".utf8))
        #expect(older == GraphProgress())
        let newer = #"{"stars":{"octocat/2026-Q4":2},"lastWall":"octocat/2026-Q4"}"#
        #expect(try JSONDecoder().decode(GraphProgress.self, from: Data(newer.utf8)).stars(on: "octocat/2026-Q4") == 2)
    }
}
