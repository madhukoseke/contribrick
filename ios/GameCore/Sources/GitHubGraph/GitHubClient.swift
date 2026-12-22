import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import GameCore

/// Signs in to GitHub and reads the signed-in person's contribution graph.
///
/// It uses GitHub's device flow, which needs no server and no secret: the app shows a short
/// code, and the person types it on github.com. It asks for no scopes, so the token can only
/// read public information.
public struct GitHubClient: Sendable {
    public enum Problem: Error, Equatable {
        case offline
        /// Nobody typed the code in time.
        case codeExpired
        case declined
        /// GitHub no longer accepts the token.
        case signedOut
        /// Too many requests, or GitHub is having trouble.
        case busy
        case unexpected
    }

    /// The code to type on GitHub, and what is needed to ask whether that happened.
    public struct SignInCode: Sendable, Equatable {
        public let text: String
        let device: String
        let secondsBetweenChecks: Int
        let secondsLeft: Int

        public init(text: String, device: String, secondsBetweenChecks: Int = 5, secondsLeft: Int = 900) {
            self.text = text
            self.device = device
            self.secondsBetweenChecks = max(1, secondsBetweenChecks)
            self.secondsLeft = secondsLeft
        }
    }

    /// What GitHub hands out once the code is approved.
    public struct Token: Sendable, Equatable, Codable {
        let access: String
        /// Buys a new token when `access` stops working, after eight hours. It works only once.
        let refresh: String?
    }

    /// Returns the response body and the HTTP status.
    public typealias Send = @Sendable (URLRequest) async throws -> (Data, Int)

    /// Where people type the code.
    public static let signInPage = URL(string: "https://github.com/login/device")!

    private static let yearsPerRequest = 10

    private let clientID: String
    private let send: Send
    private let sleep: @Sendable (Int) async throws -> Void

    /// `clientID` belongs to the OAuth app registered on GitHub. It is public, not a secret.
    public init(
        clientID: String,
        send: @escaping Send,
        sleep: @escaping @Sendable (_ seconds: Int) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        self.clientID = clientID
        self.send = send
        self.sleep = sleep
    }

    // MARK: Signing in

    public func requestCode() async throws -> SignInCode {
        struct Reply: Decodable {
            let device_code: String
            let user_code: String
            let expires_in: Int
            let interval: Int
        }
        let reply = try await reply(Reply.self, to: form("device/code", ["client_id": clientID]))
        return SignInCode(
            text: reply.user_code, device: reply.device_code,
            secondsBetweenChecks: reply.interval, secondsLeft: reply.expires_in
        )
    }

    /// Waits until the person approves the code on GitHub, and returns the token.
    public func token(for code: SignInCode) async throws -> Token {
        var pause = code.secondsBetweenChecks
        var waited = 0
        while waited < code.secondsLeft {
            try await sleep(pause)
            waited += pause
            let reply: TokenReply
            do {
                reply = try await self.reply(TokenReply.self, to: form("oauth/access_token", [
                    "client_id": clientID,
                    "device_code": code.device,
                    "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
                ]))
            } catch Problem.offline, Problem.busy {
                // The app may have been in the background. The code is still good, so keep going.
                continue
            }
            if let token = reply.token { return token }
            switch reply.error {
            case "authorization_pending": break
            case "slow_down": pause += 5
            case "expired_token": throw Problem.codeExpired
            case "access_denied": throw Problem.declined
            default: throw Problem.unexpected
            }
        }
        throw Problem.codeExpired
    }

    /// Swaps a token that ran out for a new one. The old one is useless afterwards.
    private func renewed(_ token: Token) async throws -> Token {
        guard let refresh = token.refresh else { throw Problem.signedOut }
        let reply = try await reply(TokenReply.self, to: form("oauth/access_token", [
            "client_id": clientID, "grant_type": "refresh_token", "refresh_token": refresh,
        ]))
        if let token = reply.token { return token }
        throw reply.error == "bad_refresh_token" ? Problem.signedOut : Problem.unexpected
    }

    private struct TokenReply: Decodable {
        let access_token: String?
        let refresh_token: String?
        let error: String?

        var token: Token? { access_token.map { Token(access: $0, refresh: refresh_token) } }
    }

    private func form(_ path: String, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://github.com/login/\(path)")!)
        var body = URLComponents()
        body.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpMethod = "POST"
        request.httpBody = Data((body.percentEncodedQuery ?? "").utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        return request
    }

    // MARK: Reading the graph

    /// Every year of the signed-in person's graph.
    ///
    /// If the token has run out, this gets a new one first. `keep` has to store it, because
    /// the old one no longer works.
    public func graph(
        token: Token, through today: CalendarDay, keep: @Sendable (Token) async throws -> Void
    ) async throws -> ContributionGraph {
        do {
            return try await graph(token: token.access, through: today)
        } catch Problem.signedOut {
            let token = try await renewed(token)
            try await keep(token)
            return try await graph(token: token.access, through: today)
        }
    }

    private func graph(token: String, through today: CalendarDay) async throws -> ContributionGraph {
        struct Viewer: Decodable {
            struct Contributions: Decodable { let contributionYears: [Int] }
            let login: String
            let contributionsCollection: Contributions
        }
        let viewer = try await query(
            "login contributionsCollection { contributionYears }", as: Viewer.self, token: token
        )
        let years = viewer.contributionsCollection.contributionYears
        var days: [ContributionGraph.Day] = []
        for start in stride(from: 0, to: years.count, by: Self.yearsPerRequest) {
            // GitHub answers for one year at a time, so ask for several under different names.
            let fields = years[start..<min(start + Self.yearsPerRequest, years.count)].map { year in
                """
                y\(year): contributionsCollection(from: "\(year)-01-01T00:00:00Z", to: "\(year)-12-31T23:59:59Z") {
                  contributionCalendar { weeks { contributionDays { date contributionCount contributionLevel } } }
                }
                """
            }
            let reply = try await query(fields.joined(separator: "\n"), as: [String: YearReply].self, token: token)
            days += try reply.values.flatMap { try $0.days() }
        }
        return ContributionGraph(login: viewer.login, days: days, through: today)
    }

    private struct YearReply: Decodable {
        struct Calendar: Decodable { let weeks: [Week] }
        struct Week: Decodable { let contributionDays: [Day] }
        struct Day: Decodable {
            let date: String
            let contributionCount: Int
            let contributionLevel: String
        }
        let contributionCalendar: Calendar

        private static let levels = ["NONE", "FIRST_QUARTILE", "SECOND_QUARTILE", "THIRD_QUARTILE", "FOURTH_QUARTILE"]

        func days() throws -> [ContributionGraph.Day] {
            try contributionCalendar.weeks.flatMap(\.contributionDays).map { day in
                guard let date = CalendarDay(day.date) else { throw Problem.unexpected }
                return ContributionGraph.Day(
                    date: date, count: day.contributionCount,
                    level: Self.levels.firstIndex(of: day.contributionLevel) ?? 1
                )
            }
        }
    }

    private func query<Viewer: Decodable>(_ fields: String, as type: Viewer.Type, token: String) async throws -> Viewer {
        var request = URLRequest(url: URL(string: "https://api.github.com/graphql")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(["query": "query { viewer { \(fields) } }"])
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let data = try await reply(QueryReply<Viewer>.self, to: request).data else { throw Problem.unexpected }
        return data.viewer
    }

    private struct QueryReply<Viewer: Decodable>: Decodable {
        struct Contents: Decodable { let viewer: Viewer }
        /// Missing when GitHub could not run the query.
        let data: Contents?
    }

    // MARK: Talking to GitHub

    private func reply<Reply: Decodable>(_ type: Reply.Type, to request: URLRequest) async throws -> Reply {
        var request = request
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        // GitHub's API turns away requests that don't name the app.
        request.setValue("Contribrick", forHTTPHeaderField: "User-Agent")
        let body: Data
        let status: Int
        do {
            (body, status) = try await send(request)
        } catch {
            try Task.checkCancellation()
            throw Problem.offline
        }
        switch status {
        case 200: break
        case 401: throw Problem.signedOut
        case 403, 429, 500...: throw Problem.busy
        default: throw Problem.unexpected
        }
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw Problem.unexpected
        }
    }
}
