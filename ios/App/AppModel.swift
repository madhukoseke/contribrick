import Foundation
import GameCore
import Observation

/// What a game is played for.
enum Challenge: Equatable {
    case firstWall
    /// `isScored` marks the day's one scored try. Everything else is for fun.
    case daily(day: Int, isScored: Bool)
    /// A wall from the player's own contribution graph.
    case graph(Board)

    var isScored: Bool {
        if case .daily(_, let isScored) = self { isScored } else { false }
    }

    /// A day's wall always comes with that day's luck. Other walls are different every time.
    func newRun() -> GameRun {
        switch self {
        case .firstWall: GameRun(board: .firstWall, seed: .random(in: .min ... .max))
        case .daily(let day, _): GameRun(board: Daily.board(day), seed: Daily.seed(for: day))
        case .graph(let board): GameRun(board: board, seed: .random(in: .min ... .max))
        }
    }
}

/// The screens behind the home screen.
enum Route: Hashable { case pastBoards, graph, scores }

/// Decides what is on screen, and keeps sound and haptics alive between games.
@Observable
final class AppModel {
    /// Created on first use, so the speed test never starts it.
    static let shared = AppModel()

    private(set) var session: GameSession?
    /// Nothing played yet, so the home screen says hello instead of showing everything at once.
    private(set) var isNewPlayer = !UserDefaults.standard.bool(forKey: "hasPlayed")
    /// The screens open on top of the home screen.
    var path: [Route] = []
    let daily: DailyStore
    let scores: ScoreStore
    let graph = GraphStore()

    @ObservationIgnored private let sound = SoundPlayer()
    @ObservationIgnored private let haptics = Haptics()

    init(daily: DailyStore = DailyStore()) {
        self.daily = daily
        scores = ScoreStore(olderDaily: daily.log)
        sound.start()
        haptics.start()
        #if DEBUG
        // Launch with `-past`, `-graph` or `-scores` to open that screen.
        let arguments = ProcessInfo.processInfo.arguments
        let routes: [String: Route] = ["-past": .pastBoards, "-graph": .graph, "-scores": .scores]
        path = arguments.compactMap { routes[$0] }
        if UserDefaults.standard.object(forKey: "demo") != nil {
            if arguments.contains("-daily") {
                playDaily(DailyStore.today)
            } else if path == [.graph], let wall = graph.years.first?.walls.first {
                play(.graph(wall))
            } else {
                // Add `-intro` for the result of the very first game.
                play(.firstWall, isIntro: arguments.contains("-intro"))
            }
            return
        }
        #endif
        sound.setMusicQuiet(true)
    }

    /// The welcome is over, whether the player started the first wall or skipped it.
    func finishWelcome() {
        UserDefaults.standard.set(true, forKey: "hasPlayed")
        isNewPlayer = false
    }

    /// `isIntro` marks the very first game, which ends by showing what else there is.
    func play(_ challenge: Challenge, isIntro: Bool = false) {
        sound.setMusicQuiet(false)
        session = GameSession(
            challenge: challenge, isIntro: isIntro,
            daily: daily, scores: scores, graph: graph, sound: sound, haptics: haptics
        )
    }

    /// Plays a day's board, scored if that try is still there to use.
    func playDaily(_ day: Int) {
        switch daily.log.status(of: day, today: DailyStore.today) {
        case .ready, .unfinished: play(.daily(day: day, isScored: true))
        case .scored, .open: play(.daily(day: day, isScored: false))
        }
    }

    /// Leaves the game for the home screen, or for a screen on top of it.
    func goHome(to route: Route? = nil) {
        path = route.map { [$0] } ?? []
        session?.pause()
        session = nil
        sound.setMusicQuiet(true)
    }

    func becameActive() {
        sound.start()
        haptics.start()
        daily.retryLoading()
        scores.retryLoading()
        graph.retryLoading()
        session?.becameActive()
        // A board left open overnight without a launch gives way to the new day's board.
        if let session, !session.hasLaunched, case .daily(let day, true) = session.challenge, day != DailyStore.today {
            playDaily(DailyStore.today)
        }
    }

    func becameInactive() {
        session?.pause()
        haptics.stop()
    }
}

/// Keeps the daily log in one file on this device. Nothing is sent anywhere.
@Observable
final class DailyStore {
    private(set) var log = DailyLog()
    @ObservationIgnored private let file: SavedFile<DailyLog>

    init(file: SavedFile<DailyLog> = SavedFile("daily.json")) {
        self.file = file
        load()
    }

    func retryLoading() {
        if !file.isLoaded { load() }
    }

    static var today: Int {
        #if DEBUG
        // Launch with `-day 40` to see another day.
        let day = UserDefaults.standard.integer(forKey: "day")
        if day > 0 { return day }
        #endif
        return max(1, Daily.number(atUnixTime: Date.now.timeIntervalSince1970))
    }

    /// "Dec 26". Players see dates and never board numbers: "#26" on the first day looks like
    /// 25 missed ones. Boards change at midnight UTC, so the date is the one in UTC.
    static func date(of day: Int) -> String {
        var style = Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day()
        if today - day >= 365 { style = style.year() }
        return Date(timeIntervalSince1970: Daily.unixTime(of: day)).formatted(style)
    }

    static func title(of day: Int) -> String {
        day == today ? "Today's board" : "Daily board, \(date(of: day))"
    }

    func save(_ replay: Replay, day: Int) {
        log.save(replay, day: day)
        file.save(log)
    }

    func finish(_ replay: Replay, day: Int) -> DailyScore? {
        let score = log.finish(replay, day: day)
        file.save(log)
        return score
    }

    func practiced(day: Int, points: Int) {
        log.practiced(day: day, points: points)
        file.save(log)
    }

    private func load() {
        if let saved = file.load() { log = saved }
    }
}

/// Keeps the high scores in one file on this device. Nothing is sent anywhere.
@Observable
final class ScoreStore {
    private(set) var scores = HighScores()
    @ObservationIgnored private let file: SavedFile<HighScores>

    init(olderDaily: DailyLog, file: SavedFile<HighScores> = SavedFile("scores.json")) {
        self.file = file
        load()
        if file.isLoaded, scores == HighScores() { addOlderScores(olderDaily) }
    }

    func retryLoading() {
        if !file.isLoaded { load() }
    }

    /// Returns the place the game took on the list, or nil if it missed.
    func record(_ points: Int, wall: String, name: String) -> Int? {
        let place = scores.record(points, wall: wall, name: name)
        file.save(scores)
        return place
    }

    private func load() {
        if let saved = file.load() { scores = saved }
    }

    /// The first builds had no list, only a best score for each wall.
    private func addOlderScores(_ daily: DailyLog) {
        let firstWall = Board.firstWall
        scores.record(UserDefaults.standard.integer(forKey: "bestScore"), wall: firstWall.id, name: firstWall.name)
        for (day, points) in daily.bests.sorted(by: { $0.key < $1.key }) {
            scores.record(points, wall: Daily.board(day).id, name: "Daily #\(day)")
        }
        file.save(scores)
    }
}
