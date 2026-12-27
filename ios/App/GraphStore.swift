import GameCore
import GitHubGraph
import SwiftUI
import UniformTypeIdentifiers

/// The signed-in person's contribution graph, kept on this device so its walls work offline.
@Observable
final class GraphStore {
    enum Step: Equatable {
        case idle
        case askingForCode
        /// The code is on screen and GitHub is waiting for it.
        case waiting(GitHubClient.SignInCode)
        case loading
    }

    private nonisolated struct Saved: Codable {
        let graph: ContributionGraph
        let loadedAt: Date
    }

    private(set) var login: String?
    private(set) var years: [ContributionGraph.Year] = []
    private(set) var step = Step.idle
    private(set) var problem: GitHubClient.Problem?
    private(set) var hasToken: Bool
    /// The stars earned on this graph's walls.
    private(set) var progress = GraphProgress()

    /// False in builds without a GitHub client ID. See `Config/Base.xcconfig`.
    let isAvailable: Bool

    @ObservationIgnored private var loadedAt = Date.distantPast
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let client: GitHubClient
    @ObservationIgnored private let page = SignInPage()
    @ObservationIgnored private let file = SavedFile<Saved>("graph.json")
    @ObservationIgnored private let progressFile = SavedFile<GraphProgress>("graph-progress.json")

    private static let tokenFlag = "hasGitHubToken"
    private static let refreshAfter: TimeInterval = 3600

    init() {
        let clientID = Bundle.main.object(forInfoDictionaryKey: "GitHubClientID") as? String ?? ""
        // Nothing GitHub sends is written to disk except the graph below.
        let session = URLSession(configuration: .ephemeral)
        client = GitHubClient(clientID: clientID, send: { request in
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        })
        hasToken = UserDefaults.standard.bool(forKey: Self.tokenFlag)
        #if DEBUG
        let sample = UserDefaults.standard.string(forKey: "github")
        isAvailable = !clientID.isEmpty || sample != nil
        #else
        isAvailable = !clientID.isEmpty
        #endif
        // The keychain outlives the app. After a reinstall, don't bring an old sign-in back.
        if !hasToken { Keychain.deleteToken() }
        load()
        loadProgress()
        #if DEBUG
        if let sample { show(sample) }
        #endif
    }

    func retryLoading() {
        if !file.isLoaded { load() }
        if !progressFile.isLoaded { loadProgress() }
    }

    func record(stars: Int, wall: String) {
        guard stars > 0 else { return }
        progress.record(stars: stars, wall: wall)
        progressFile.save(progress)
    }

    // MARK: Signing in and out

    func signIn() {
        run {
            self.step = .askingForCode
            let code = try await self.client.requestCode()
            self.step = .waiting(code)
            let token = try await self.client.token(for: code)
            // Approved at the same moment as Cancel was tapped: Cancel wins.
            try self.keep(token)
            self.page.close()
            try await self.fetch(with: token)
        }
    }

    /// Copies the code, so it only has to be pasted.
    func openGitHub() {
        guard case .waiting(let code) = step else { return }
        UIPasteboard.general.setItems(
            [[UTType.plainText.identifier: code.text]],
            options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(900)]
        )
        page.open()
    }

    func cancel() {
        task?.cancel()
        task = nil
        page.close()
        step = .idle
    }

    /// Forgets the token, the graph and its stars. High scores stay.
    func signOut() {
        cancel()
        Keychain.deleteToken()
        setHasToken(false)
        file.delete()
        progressFile.delete()
        progress = GraphProgress()
        login = nil
        years = []
        problem = nil
        loadedAt = .distantPast
    }

    // MARK: Reading the graph

    /// Asks GitHub for the newest graph, at most once an hour unless `now` is true.
    func refresh(now: Bool = false) {
        guard hasToken, step == .idle, now || Date.now.timeIntervalSince(loadedAt) > Self.refreshAfter else { return }
        run {
            guard let token = Keychain.token else { throw GitHubClient.Problem.signedOut }
            try await self.fetch(with: token)
        }
    }

    private func keep(_ token: GitHubClient.Token) throws {
        // Signing out must not be undone by a token that was still on its way.
        try Task.checkCancellation()
        setHasToken(Keychain.save(token))
    }

    private func fetch(with token: GitHubClient.Token) async throws {
        step = .loading
        let date = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
        let today = CalendarDay(year: date.year ?? 0, month: date.month ?? 1, day: date.day ?? 1)
        let graph = try await client.graph(token: token, through: today) { try await self.keep($0) }
        // Nor by a graph.
        try Task.checkCancellation()
        show(Saved(graph: graph, loadedAt: .now))
        file.save(Saved(graph: graph, loadedAt: loadedAt))
    }

    private func run(_ work: @escaping () async throws -> Void) {
        task?.cancel()
        problem = nil
        task = Task {
            do {
                try await work()
            } catch is CancellationError {
                return
            } catch {
                problem = error as? GitHubClient.Problem ?? .unexpected
                page.close()
                if problem == .signedOut {
                    Keychain.deleteToken()
                    setHasToken(false)
                }
            }
            step = .idle
        }
    }

    private func setHasToken(_ value: Bool) {
        hasToken = value
        UserDefaults.standard.set(value, forKey: Self.tokenFlag)
    }

    private func load() {
        if let saved = file.load() { show(saved) }
    }

    private func loadProgress() {
        if let saved = progressFile.load() { progress = saved }
    }

    private func show(_ saved: Saved) {
        login = saved.graph.login
        years = saved.graph.years
        loadedAt = saved.loadedAt
    }

    #if DEBUG
    /// Launch with `-github none` for the sign-in screen, `-github code` for the code, or
    /// `-github sample` for a made-up graph.
    private func show(_ sample: String) {
        if sample == "none" { return }
        if sample == "code" {
            step = .waiting(.init(text: "WDJB-MJHT", device: ""))
            return
        }
        var random = SeededRandom(seed: 7)
        let first = CalendarDay(year: 2025, month: 2, day: 10).rawValue
        let last = CalendarDay(year: 2026, month: 12, day: 21).rawValue
        let days = (first...last).map(CalendarDay.init).map { date in
            let isWeekend = [0, 6].contains(date.weekday)
            let isBusy = random.next() < (isWeekend ? 0.2 : 0.45 + 0.35 * Double(date.month % 4) / 3)
            let count = isBusy ? 1 + Int(random.next() * 12) : 0
            return ContributionGraph.Day(date: date, count: count, level: 1 + count / 4)
        }
        let graph = ContributionGraph(login: "octocat", days: days, through: CalendarDay(rawValue: last))
        show(Saved(graph: graph, loadedAt: .now))
    }
    #endif
}
