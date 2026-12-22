import Foundation
import GameCore
import Observation
import OSLog

/// What a game is played for.
enum Challenge: Equatable {
    case firstWall
    /// `isScored` marks the day's one scored try. Everything else is for fun.
    case daily(day: Int, isScored: Bool)

    var isScored: Bool {
        if case .daily(_, let isScored) = self { isScored } else { false }
    }

    /// A day's wall always comes with that day's luck. The first wall is different every time.
    func newRun() -> GameRun {
        switch self {
        case .firstWall: GameRun(board: .firstWall, seed: .random(in: .min ... .max))
        case .daily(let day, _): GameRun(board: Daily.board(day), seed: Daily.seed(for: day))
        }
    }
}

/// Decides what is on screen, and keeps sound and haptics alive between games.
@Observable
final class AppModel {
    /// Created on first use, so the speed test never starts it.
    static let shared = AppModel()

    private(set) var session: GameSession?
    let daily: DailyStore

    @ObservationIgnored private let sound = SoundPlayer()
    @ObservationIgnored private let haptics = Haptics()

    init(daily: DailyStore = DailyStore()) {
        self.daily = daily
        sound.start()
        haptics.start()
        #if DEBUG
        if UserDefaults.standard.object(forKey: "demo") != nil {
            if ProcessInfo.processInfo.arguments.contains("-daily") {
                playDaily(DailyStore.today)
            } else {
                play(.firstWall)
            }
            return
        }
        #endif
        if UserDefaults.standard.bool(forKey: "hasPlayed") {
            sound.setMusicQuiet(true)
        } else {
            // The very first launch goes straight to a ball. Menus can wait.
            UserDefaults.standard.set(true, forKey: "hasPlayed")
            play(.firstWall)
        }
    }

    func play(_ challenge: Challenge) {
        sound.setMusicQuiet(false)
        session = GameSession(challenge: challenge, daily: daily, sound: sound, haptics: haptics)
    }

    /// Plays a day's board, scored if that try is still there to use.
    func playDaily(_ day: Int) {
        switch daily.log.status(of: day, today: DailyStore.today) {
        case .ready, .unfinished: play(.daily(day: day, isScored: true))
        case .scored, .open: play(.daily(day: day, isScored: false))
        }
    }

    func goHome() {
        session?.pause()
        session = nil
        sound.setMusicQuiet(true)
    }

    func becameActive() {
        sound.start()
        haptics.start()
        daily.retryLoading()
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

    @ObservationIgnored private let file: URL
    /// False while the file is there but can't be read, so nothing writes over it.
    @ObservationIgnored private var isLoaded = false
    private static let logger = Logger(subsystem: "Contribrick", category: "daily")

    init(file: URL = .applicationSupportDirectory.appending(path: "daily.json")) {
        self.file = file
        load()
    }

    func retryLoading() {
        if !isLoaded { load() }
    }

    static var today: Int {
        #if DEBUG
        // Launch with `-day 40` to see another day.
        let day = UserDefaults.standard.integer(forKey: "day")
        if day > 0 { return day }
        #endif
        return max(1, Daily.number(atUnixTime: Date.now.timeIntervalSince1970))
    }

    func save(_ replay: Replay, day: Int) {
        log.save(replay, day: day)
        write()
    }

    func finish(_ replay: Replay, day: Int) -> DailyScore? {
        let score = log.finish(replay, day: day)
        write()
        return score
    }

    func practiced(day: Int, points: Int) {
        log.practiced(day: day, points: points)
        write()
    }

    private func write() {
        guard isLoaded else {
            Self.logger.error("Daily log not saved, because the old one could not be read")
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try JSONEncoder().encode(log).write(to: file, options: .atomic)
        } catch {
            Self.logger.error("Could not save the daily log: \(error)")
        }
    }

    private func load() {
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                log = try JSONDecoder().decode(DailyLog.self, from: Data(contentsOf: file))
            }
            isLoaded = true
        } catch is DecodingError {
            // Put it aside instead of writing over it, so an update could still rescue it.
            let name = "daily-unreadable-\(Int(Date.now.timeIntervalSince1970)).json"
            do {
                try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appending(path: name))
                isLoaded = true
                Self.logger.error("Daily log was damaged and is now \(name)")
            } catch {
                Self.logger.error("Could not put the damaged daily log aside: \(error)")
            }
        } catch {
            Self.logger.error("Could not read the daily log: \(error)")
        }
    }
}
