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
    private static let approved = FakeGitHub.Reply.ok("""
        {"access_token":"gho_test","expires_in":28800,"refresh_token":"ghr_test",
         "refresh_token_expires_in":15897600,"token_type":"bearer","scope":""}
        """)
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
        #expect(try await github.client.token(for: code) == .init(access: "gho_test", refresh: "ghr_test"))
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
        #expect(try await github.client.token(for: code).access == "gho_test")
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

private actor Kept {
    private(set) var tokens: [GitHubClient.Token] = []
    func keep(_ token: GitHubClient.Token) { tokens.append(token) }
}

@Suite("Reading the graph")
struct GraphTests {
    private static let token = GitHubClient.Token(access: "gho_test", refresh: "ghr_test")
    private static let today = CalendarDay(rawValue: 21_000)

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
        let graph = try await github.client.graph(token: Self.token, through: today) { _ in }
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
        let graph = try await github.client.graph(token: Self.token, through: Self.today) { _ in }
        #expect(graph.days.isEmpty)
        #expect(await github.requests.count == 4)
    }

    @Test func aNewAccountHasNoYears() async throws {
        let github = FakeGitHub([Self.viewer([])])
        let graph = try await github.client.graph(token: Self.token, through: Self.today) { _ in }
        #expect(graph.years.isEmpty)
    }

    @Test func swapsATokenThatRanOut() async throws {
        let github = FakeGitHub([.status(401), .ok(#"{"access_token":"gho_new","refresh_token":"ghr_new"}"#), Self.viewer([])])
        let kept = Kept()
        let graph = try await github.client.graph(token: Self.token, through: Self.today) { await kept.keep($0) }
        #expect(graph.login == "octocat")
        #expect(await kept.tokens == [.init(access: "gho_new", refresh: "ghr_new")])
        let requests = await github.requests
        #expect(requests[1].url?.absoluteString == "https://github.com/login/oauth/access_token")
        #expect(requests[1].value(forHTTPHeaderField: "Authorization") == nil)
        #expect(Set(await github.body(1).split(separator: "&").map(String.init)) == [
            "client_id=test-id", "grant_type=refresh_token", "refresh_token=ghr_test",
        ])
        #expect(requests[2].value(forHTTPHeaderField: "Authorization") == "Bearer gho_new")
    }

    /// Only a clear no from GitHub may sign someone out. Anything else can be tried again.
    @Test(arguments: [
        (FakeGitHub.Reply.ok(#"{"error":"bad_refresh_token"}"#), GitHubClient.Problem.signedOut),
        (.ok(#"{"error":"something_else"}"#), .unexpected), (.noConnection, .offline), (.status(503), .busy),
    ])
    private func saysWhyASwapFailed(reply: FakeGitHub.Reply, problem: GitHubClient.Problem) async {
        let github = FakeGitHub([.status(401), reply])
        let kept = Kept()
        await #expect(throws: problem) {
            try await github.client.graph(token: Self.token, through: Self.today) { await kept.keep($0) }
        }
        #expect(await kept.tokens.isEmpty)
        #expect(await github.requests.count == 2)
    }

    @Test func swapsOnlyOnce() async {
        let github = FakeGitHub([.status(401), .ok(#"{"access_token":"gho_new","refresh_token":"ghr_new"}"#), .status(401)])
        await #expect(throws: GitHubClient.Problem.signedOut) {
            try await github.client.graph(token: Self.token, through: Self.today) { _ in }
        }
        #expect(await github.requests.count == 3)
    }

    @Test func aTokenSurvivesBeingStored() throws {
        #expect(try JSONDecoder().decode(GitHubClient.Token.self, from: JSONEncoder().encode(Self.token)) == Self.token)
    }

    @Test(arguments: [
        (FakeGitHub.Reply.status(401), GitHubClient.Problem.signedOut), (.status(403), .busy), (.status(502), .busy),
        (.status(404), .unexpected), (.noConnection, .offline), (.ok(#"{"errors":[{"message":"no"}]}"#), .unexpected),
    ])
    private func saysWhatWentWrong(reply: FakeGitHub.Reply, problem: GitHubClient.Problem) async {
        let github = FakeGitHub([reply])
        await #expect(throws: problem) {
            try await github.client.graph(token: .init(access: "gho_test", refresh: nil), through: Self.today) { _ in }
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
        let graph = try await github.client.graph(token: Self.token, through: CalendarDay(rawValue: 30_000)) { _ in }
        #expect(graph.days.count > 3650)
        #expect(!graph.years.isEmpty)
        print("real reply: \(graph.days.count) days, \(graph.years.count) years with walls, \(graph.years.flatMap(\.walls).count) walls")
    }
}
