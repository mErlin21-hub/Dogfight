import Foundation
import DogfightPhysics

struct ShellPreferences {
    var victoryMode: MatchConfig.VictoryMode
    var skyTheme: SkyTheme
    var arenaTwist: ArenaTwist
    var arenaMap: ArenaMap
    var balloonsEnabled: Bool
    var teamPlay: Bool
    var isMuted: Bool
    /// Saved seat kinds keyed by playerID: `"kb0"`..`"kb3"`, `"bot_easy"`, `"bot_normal"`, `"bot_ace"`, or `"out"`.
    var seatKinds: [Int: String]

    private enum Keys {
        static let victoryMode = "dogfight.pref.victoryMode"
        static let skyTheme = "dogfight.pref.skyTheme"
        static let arenaTwist = "dogfight.pref.arenaTwist"
        static let arenaMap = "dogfight.pref.arenaMap"
        static let balloonsEnabled = "dogfight.pref.balloonsEnabled"
        static let teamPlay = "dogfight.pref.teamPlay"
        static let isMuted = "dogfight.pref.isMuted"
        static let seatKinds = "dogfight.pref.seatKinds"
    }

    static let `default` = ShellPreferences(
        victoryMode: .livesElimination,
        skyTheme: .classicCobalt,
        arenaTwist: .standard,
        arenaMap: .airfield,
        balloonsEnabled: false,
        teamPlay: false,
        isMuted: false,
        seatKinds: [0: "kb0", 1: "kb1", 2: "out", 3: "out"]
    )

    static func load(from defaults: UserDefaults = .standard) -> ShellPreferences {
        var prefs = Self.default

        if let rawMode = defaults.string(forKey: Keys.victoryMode),
           let mode = MatchConfig.VictoryMode(rawValue: rawMode) {
            prefs.victoryMode = mode
        }
        if let rawTheme = defaults.string(forKey: Keys.skyTheme),
           let theme = SkyTheme(rawValue: rawTheme) {
            prefs.skyTheme = theme
        }
        if let rawTwist = defaults.string(forKey: Keys.arenaTwist),
           let twist = ArenaTwist(rawValue: rawTwist) {
            prefs.arenaTwist = twist
        }
        if let rawMap = defaults.string(forKey: Keys.arenaMap),
           let map = ArenaMap(rawValue: rawMap) {
            prefs.arenaMap = map
        }
        if defaults.object(forKey: Keys.balloonsEnabled) != nil {
            prefs.balloonsEnabled = defaults.bool(forKey: Keys.balloonsEnabled)
        }
        if defaults.object(forKey: Keys.teamPlay) != nil {
            prefs.teamPlay = defaults.bool(forKey: Keys.teamPlay)
        }
        if defaults.object(forKey: Keys.isMuted) != nil {
            prefs.isMuted = defaults.bool(forKey: Keys.isMuted)
        }
        if let savedSeats = defaults.dictionary(forKey: Keys.seatKinds) as? [String: String] {
            var parsed: [Int: String] = [:]
            for (k, v) in savedSeats {
                if let id = Int(k), (0..<4).contains(id) {
                    parsed[id] = v
                }
            }
            if !parsed.isEmpty {
                for id in 0..<4 {
                    prefs.seatKinds[id] = parsed[id] ?? prefs.seatKinds[id]
                }
            }
        }

        return prefs
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(victoryMode.rawValue, forKey: Keys.victoryMode)
        defaults.set(skyTheme.rawValue, forKey: Keys.skyTheme)
        defaults.set(arenaTwist.rawValue, forKey: Keys.arenaTwist)
        defaults.set(arenaMap.rawValue, forKey: Keys.arenaMap)
        defaults.set(balloonsEnabled, forKey: Keys.balloonsEnabled)
        defaults.set(teamPlay, forKey: Keys.teamPlay)
        defaults.set(isMuted, forKey: Keys.isMuted)

        var encodedSeats: [String: String] = [:]
        for (id, kind) in seatKinds {
            encodedSeats[String(id)] = kind
        }
        defaults.set(encodedSeats, forKey: Keys.seatKinds)
    }
}
