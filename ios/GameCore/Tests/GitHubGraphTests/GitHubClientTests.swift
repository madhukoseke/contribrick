import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import GameCore
import Testing
@testable import GitHubGraph

/// Stands in for GitHub: hands out the replies in order and remembers what was asked.
private actor FakeGitHub {
    enum Reply: Sendable {
        case ok(String)
        case status(Int)
        case noConnection
    }

    private var replies: [Reply]
    private(set) var requests: [URLRequest] = []
    private(set) var pauses: [Int] = []

    init(_ replies: [Reply]) { self.replies = replies }

    func answer(_ request: URLRequest) throws -> (Data, Int) {
        requests.append(request)
        switch replies.isEmpty ? .status(500) : replies.removeFirst() {
        case .ok(let body): return (Data(body.utf8), 200)
        case .status(let status): return (Data("{}".utf8), status)
        case .noConnection: throw URLError(.notConnectedToInternet)
        }
    }

    func pause(_ seconds: Int) { pauses.append(seconds) }

    nonisolated var client: GitHubClient {
        GitHubClient(
            clientID: "test-id",
            send: { try await self.answer($0) },
            sleep: { await self.pause($0) }
        )
    }

    func body(_ index: Int) -> String { String(decoding: requests[index].httpBody ?? Data(), as: UTF8.self) }
}

@Suite("Signing in to GitHub")
struct SignInTests {
    private static let pending = FakeGitHub.Reply.ok(#"{"error":"authorization_pending"}"#)
    private static let approved = FakeGitHub.Reply.ok(#"{"access_token":"gho_test","token_type":"bearer","scope":""}"#)
    private let code = GitHubClient.SignInCode(text: "WDJB-MJHT", device: "device", secondsBetweenChecks: 5, secondsLeft: 60)

    @Test func asksForACodeWithoutAnyScope() async throws {
        let github = FakeGitHub([.ok("""
            {"device_code":"device","user_code":"WDJB-MJHT","verification_uri":"https://github.com/login/device",
             "expires_in":900,"interval":5}
            """)])
        let code = try await github.client.requestCode()
        #expect(code == .init(text: "WDJB-MJHT", device: "device"))
        let request = try #require(await github.requests.first)
        #expect(request.url?.absoluteString == "https://github.com/login/device/code")
        #expect(request.httpMethod == "POST")
        #expect(await github.body(0) == "client_id=test-id")
    }

    @Test func waitsForApproval() async throws {
        let github = FakeGitHub([Self.pending, Self.pending, Self.approved])
        #expect(try await github.client.token(for: code) == "gho_test")
        #expect(await github.pauses == [5, 5, 5])
        let body = await github.body(0)
        #expect(Set(body.split(separator: "&").map(String.init)) == [
            "client_id=test-id", "device_code=device", "grant_type=urn:ietf:params:oauth:grant-type:device_code",
        ])
    }

    @Test func slowsDownWhenAsked() async throws {
        let github = FakeGitHub([.ok(#"{"error":"slow_down"}"#), Self.approved])
        _ = try await github.client.token(for: code)
        #expect(await github.pauses == [5, 10])
    }

    /// Switching apps to look something up drops the connection for a moment.
    @Test func aLostConnectionDoesNotEndTheSignIn() async throws {
        let github = FakeGitHub([.noConnection, .status(503), Self.approved])
        #expect(try await github.client.token(for: code) == "gho_test")
    }

    @Test(arguments: [
        (#"{"error":"expired_token"}"#, GitHubClient.Problem.codeExpired),
        (#"{"error":"access_denied"}"#, .declined),
        (#"{"error":"device_flow_disabled"}"#, .unexpected),
        ("not json", .unexpected),
    ])
    func givesUpWhenGitHubSaysNo(reply: String, problem: GitHubClient.Problem) async {
        let github = FakeGitHub([.ok(reply)])
        await #expect(throws: problem) { try await github.client.token(for: code) }
    }

    @Test func givesUpWhenTheCodeRunsOut() async {
        let github = FakeGitHub(Array(repeating: Self.pending, count: 50))
        await #expect(throws: GitHubClient.Problem.codeExpired) { try await github.client.token(for: code) }
        #expect(await github.requests.count == 12)
    }

    @Test func stopsWhenCancelled() async {
        let client = GitHubClient(clientID: "test-id", send: { _ in throw URLError(.cancelled) })
        let task = Task { try await client.token(for: .init(text: "", device: "", secondsBetweenChecks: 60)) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

@Suite("Reading the graph")
struct GraphTests {
    private static func year(_ year: Int, _ days: [(String, Int, String)]) -> String {
        let days = days.map { #"{"date":"\#($0.0)","contributionCount":\#($0.1),"contributionLevel":"\#($0.2)"}"# }
        return #""y\#(year)":{"contributionCalendar":{"weeks":[{"contributionDays":[\#(days.joined(separator: ","))]}]}}"#
    }

    private static func viewer(_ years: [Int]) -> FakeGitHub.Reply {
        .ok(#"{"data":{"viewer":{"login":"octocat","contributionsCollection":{"contributionYears":\#(years)}}}}"#)
    }

    @Test func readsEveryYear() async throws {
        let github = FakeGitHub([Self.viewer([2026, 2025]), .ok("""
            {"data":{"viewer":{\(Self.year(2026, [("2026-12-20", 7, "FOURTH_QUARTILE"), ("2026-12-21", 0, "NONE"), ("2026-12-22", 0, "NONE")])),
            \(Self.year(2025, [("2025-03-01", 2, "SECOND_QUARTILE")]))}}}
            """)])
        let today = try #require(CalendarDay("2026-12-21"))
        let graph = try await github.client.graph(token: "gho_test", through: today)
        #expect(graph.login == "octocat")
        #expect(graph.days.map(\.date) == ["2025-03-01", "2026-12-20", "2026-12-21"].compactMap { CalendarDay($0) })
        #expect(graph.days.map(\.level) == [2, 4, 0])
        #expect(graph.days.map(\.count) == [2, 7, 0])

        let requests = await github.requests
        #expect(requests.allSatisfy { $0.url?.absoluteString == "https://api.github.com/graphql" })
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer gho_test" })
        #expect(await github.body(1).contains("y2025: contributionsCollection"))
    }

    @Test func splitsLongHistories() async throws {
        let years = Array((2004...2026).reversed())
        let empty = FakeGitHub.Reply.ok(#"{"data":{"viewer":{}}}"#)
        let github = FakeGitHub([Self.viewer(years), empty, empty, empty])
        let graph = try await github.client.graph(token: "gho_test", through: CalendarDay(rawValue: 21_000))
        #expect(graph.days.isEmpty)
        #expect(await github.requests.count == 4)
    }

    @Test func aNewAccountHasNoYears() async throws {
        let github = FakeGitHub([Self.viewer([])])
        let graph = try await github.client.graph(token: "gho_test", through: CalendarDay(rawValue: 21_000))
        #expect(graph.years.isEmpty)
    }

    @Test(arguments: [
        (FakeGitHub.Reply.status(401), GitHubClient.Problem.signedOut), (.status(403), .busy), (.status(502), .busy),
        (.status(404), .unexpected), (.noConnection, .offline), (.ok(#"{"errors":[{"message":"no"}]}"#), .unexpected),
    ])
    private func saysWhatWentWrong(reply: FakeGitHub.Reply, problem: GitHubClient.Problem) async {
        let github = FakeGitHub([reply])
        await #expect(throws: problem) {
            try await github.client.graph(token: "gho_test", through: CalendarDay(rawValue: 21_000))
        }
    }

    /// Checks a reply saved from GitHub's real API. The files hold somebody's graph, so they stay out of the repository.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["REAL_REPLIES"] != nil))
    func readsARealReply() async throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["REAL_REPLIES"]))
        let replies = try ["v1.json", "v10.json"].map {
            FakeGitHub.Reply.ok(String(decoding: try Data(contentsOf: folder.appending(path: $0)), as: UTF8.self))
        }
        let github = FakeGitHub(replies + [.ok(#"{"data":{"viewer":{}}}"#)])
        let graph = try await github.client.graph(token: "gho_test", through: CalendarDay(rawValue: 30_000))
        #expect(graph.days.count > 3650)
        #expect(!graph.years.isEmpty)
        print("real reply: \(graph.days.count) days, \(graph.years.count) years with walls, \(graph.years.flatMap(\.walls).count) walls")
    }
}
