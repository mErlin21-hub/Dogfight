import Foundation

public struct MatchSeat: Equatable, Sendable {
    public var playerID: Int
    public var displayName: String
    public var isActive: Bool
    public var isReady: Bool

    public init(playerID: Int, displayName: String, isActive: Bool = true, isReady: Bool = true) {
        self.playerID = playerID
        self.displayName = displayName
        self.isActive = isActive
        self.isReady = isReady
    }
}

public enum ArenaTwist: String, CaseIterable, Equatable, Sendable {
    case standard
    case suddenDeath
    case dynamicWind

    public var label: String {
        switch self {
        case .standard: return "STANDARD"
        case .suddenDeath: return "SUDDEN DEATH (1 LIFE)"
        case .dynamicWind: return "DYNAMIC WIND"
        }
    }
}

public struct MatchPlayerStats: Equatable, Sendable {
    public var shotsFired: Int
    public var bulletKills: Int
    public var midAirCollisions: Int
    public var environmentCrashes: Int
    public var stalls: Int

    public init(
        shotsFired: Int = 0,
        bulletKills: Int = 0,
        midAirCollisions: Int = 0,
        environmentCrashes: Int = 0,
        stalls: Int = 0
    ) {
        self.shotsFired = shotsFired
        self.bulletKills = bulletKills
        self.midAirCollisions = midAirCollisions
        self.environmentCrashes = environmentCrashes
        self.stalls = stalls
    }
}

public struct MatchAward: Equatable, Sendable {
    public var title: String
    public var playerID: Int
    public var detail: String

    public init(title: String, playerID: Int, detail: String) {
        self.title = title
        self.playerID = playerID
        self.detail = detail
    }
}

public struct MatchConfig: Sendable {
    public enum VictoryMode: String, Sendable {
        case livesElimination
        case killLimit
        case timeLimit
    }

    public var victoryMode: VictoryMode = .livesElimination
    public var killLimit: Int = 10
    public var timeLimit: Double = 180
    public var minPlayersToStart: Int = 2
    public var teamPlay: Bool = false
    public var arenaMap: ArenaMap = .airfield
    public var balloonsEnabled: Bool = false

    public init() {}
}

public enum MatchPhase: String, Equatable, Sendable {
    case waiting
    case running
    case finished
}

public struct MatchState: Equatable, Sendable {
    public var phase: MatchPhase
    public var timeRemaining: Double
    public var winnerPlayerID: Int?
    public var winnerTeamID: Int?
    public var seats: [MatchSeat]
    public var combat: CombatState

    public init(
        seats: [MatchSeat],
        combat: CombatState,
        phase: MatchPhase = .waiting,
        timeRemaining: Double = 0,
        winnerPlayerID: Int? = nil,
        winnerTeamID: Int? = nil
    ) {
        self.phase = phase
        self.timeRemaining = timeRemaining
        self.winnerPlayerID = winnerPlayerID
        self.winnerTeamID = winnerTeamID
        self.seats = seats
        self.combat = combat
    }
}

public struct MatchStepResult: Equatable, Sendable {
    public var state: MatchState
    public var hits: [CombatHit]
    public var respawns: [CombatRespawn]
    public var bulletsFired: Int
    public var started: Bool
    public var finished: Bool
    public var balloonPops: [CombatBalloonPop]
    public var balloonArmorHits: [Vector2]
    public var extraLivesAwarded: [Int]

    public init(
        state: MatchState,
        hits: [CombatHit],
        respawns: [CombatRespawn],
        bulletsFired: Int,
        started: Bool,
        finished: Bool,
        balloonPops: [CombatBalloonPop] = [],
        balloonArmorHits: [Vector2] = [],
        extraLivesAwarded: [Int] = []
    ) {
        self.state = state
        self.hits = hits
        self.respawns = respawns
        self.bulletsFired = bulletsFired
        self.started = started
        self.finished = finished
        self.balloonPops = balloonPops
        self.balloonArmorHits = balloonArmorHits
        self.extraLivesAwarded = extraLivesAwarded
    }
}

public struct MatchModel: Sendable {
    public var combatModel: CombatModel
    public var config: MatchConfig

    public init(combatModel: CombatModel = CombatModel(), config: MatchConfig = MatchConfig()) {
        self.combatModel = combatModel
        self.config = config
    }

    public static func teamID(for playerID: Int) -> Int {
        CombatModel.teamID(for: playerID)
    }

    public static func teamLabel(for teamID: Int) -> String {
        teamID == 0 ? "BLUE + GREEN" : "ORANGE + PURPLE"
    }

    public mutating func step(state: MatchState, inputs: [Int: CombatInput], deltaTime: Double) -> MatchStepResult {
        var next = state
        let dt = max(0, deltaTime)
        let activeSeats = next.seats.filter { $0.isActive }
        let readyActiveSeats = activeSeats.filter { $0.isReady }
        var started = false
        var finished = false

        if next.phase == .waiting {
            next.timeRemaining = config.timeLimit
            if readyActiveSeats.count >= config.minPlayersToStart {
                let activePlayerIDs = Set(activeSeats.map(\.playerID))
                next.combat = prepareCombatForStart(next.combat, activePlayerIDs: activePlayerIDs)
                next.phase = .running
                started = true
            } else {
                return MatchStepResult(state: next, hits: [], respawns: [], bulletsFired: 0, started: false, finished: false)
            }
        }

        guard next.phase == .running else {
            return MatchStepResult(state: next, hits: [], respawns: [], bulletsFired: 0, started: started, finished: false)
        }

        next.timeRemaining = max(0, next.timeRemaining - dt)
        combatModel.config.teamPlay = config.teamPlay
        combatModel.config.arenaMap = config.arenaMap
        combatModel.config.balloonsEnabled = config.balloonsEnabled
        let result = combatModel.step(state: next.combat, inputs: inputs, deltaTime: dt)
        next.combat = result.state

        let activePlayerIDs = Set(activeSeats.map(\.playerID))

        if config.teamPlay {
            switch config.victoryMode {
            case .livesElimination:
                let contenders = next.combat.planes.filter {
                    activePlayerIDs.contains($0.playerID) && $0.livesRemaining > 0
                }
                let survivingTeams = Set(contenders.map { Self.teamID(for: $0.playerID) })
                if survivingTeams.count <= 1 {
                    let winTeam = survivingTeams.first
                    next.phase = .finished
                    next.winnerTeamID = winTeam
                    next.winnerPlayerID = winTeam.flatMap { topScorer(in: next.combat, activePlayerIDs: activePlayerIDs, teamID: $0) }
                    finished = true
                }
            case .killLimit:
                if let winTeam = winningTeamByKills(in: next.combat, activePlayerIDs: activePlayerIDs) {
                    next.phase = .finished
                    next.winnerTeamID = winTeam
                    next.winnerPlayerID = topScorer(in: next.combat, activePlayerIDs: activePlayerIDs, teamID: winTeam)
                    finished = true
                }
                if !finished && next.timeRemaining <= 0 {
                    let winTeam = winningTeamByScore(in: next.combat, activePlayerIDs: activePlayerIDs)
                    next.phase = .finished
                    next.winnerTeamID = winTeam
                    next.winnerPlayerID = winTeam.flatMap { topScorer(in: next.combat, activePlayerIDs: activePlayerIDs, teamID: $0) }
                    finished = true
                }
            case .timeLimit:
                if next.timeRemaining <= 0 {
                    let winTeam = winningTeamByScore(in: next.combat, activePlayerIDs: activePlayerIDs)
                    next.phase = .finished
                    next.winnerTeamID = winTeam
                    next.winnerPlayerID = winTeam.flatMap { topScorer(in: next.combat, activePlayerIDs: activePlayerIDs, teamID: $0) }
                    finished = true
                }
            }
        } else {
            switch config.victoryMode {
            case .livesElimination:
                let contenders = next.combat.planes.filter {
                    activePlayerIDs.contains($0.playerID) && $0.livesRemaining > 0
                }
                if contenders.count <= 1 {
                    next.phase = .finished
                    next.winnerTeamID = nil
                    next.winnerPlayerID = contenders.first?.playerID
                    finished = true
                }
            case .killLimit:
                if let killWinner = winnerByKills(in: next.combat, activePlayerIDs: activePlayerIDs) {
                    next.phase = .finished
                    next.winnerTeamID = nil
                    next.winnerPlayerID = killWinner
                    finished = true
                }
                if !finished && next.timeRemaining <= 0 {
                    next.phase = .finished
                    next.winnerTeamID = nil
                    next.winnerPlayerID = winnerByScore(in: next.combat, activePlayerIDs: activePlayerIDs)
                    finished = true
                }
            case .timeLimit:
                if next.timeRemaining <= 0 {
                    next.phase = .finished
                    next.winnerTeamID = nil
                    next.winnerPlayerID = winnerByScore(in: next.combat, activePlayerIDs: activePlayerIDs)
                    finished = true
                }
            }
        }

        return MatchStepResult(
            state: next,
            hits: result.hits,
            respawns: result.respawns,
            bulletsFired: result.bulletsFired,
            started: started,
            finished: finished,
            balloonPops: result.balloonPops,
            balloonArmorHits: result.balloonArmorHits,
            extraLivesAwarded: result.extraLivesAwarded
        )
    }

    private func prepareCombatForStart(_ combat: CombatState, activePlayerIDs: Set<Int>) -> CombatState {
        var prepared = combat
        for index in prepared.planes.indices {
            if activePlayerIDs.contains(prepared.planes[index].playerID) {
                if !prepared.planes[index].isAlive && prepared.planes[index].livesRemaining == 0 {
                    prepared.planes[index].phase = .eliminated
                    prepared.planes[index].respawnTimer = 0
                    continue
                }
                prepared.planes[index].isAlive = true
                if prepared.planes[index].phase == .dead || prepared.planes[index].phase == .eliminated {
                    prepared.planes[index].phase = .runway
                }
                prepared.planes[index].livesRemaining = combatModel.config.startingLives
                prepared.planes[index].balloonPoints = 0
                prepared.planes[index].respawnTimer = 0
                prepared.planes[index].fireCooldown = 0
                if prepared.planes[index].phase == .runway {
                    prepared.planes[index].flight.velocity = .zero
                    prepared.planes[index].flight.angularVelocity = 0
                    prepared.planes[index].flight.isStalled = false
                }
            } else {
                prepared.planes[index].isAlive = false
                prepared.planes[index].phase = .eliminated
                prepared.planes[index].livesRemaining = 0
                prepared.planes[index].respawnTimer = 0
            }
        }
        prepared.bullets = []
        return prepared
    }

    private func winnerByKills(in combat: CombatState, activePlayerIDs: Set<Int>) -> Int? {
        for plane in combat.planes where activePlayerIDs.contains(plane.playerID) && plane.score >= config.killLimit {
            return plane.playerID
        }
        return nil
    }

    private func winnerByScore(in combat: CombatState, activePlayerIDs: Set<Int>) -> Int? {
        let best = combat.planes.filter { activePlayerIDs.contains($0.playerID) }.sorted {
            if $0.score == $1.score {
                return $0.playerID < $1.playerID
            }
            return $0.score > $1.score
        }
        return best.first?.playerID
    }

    private func teamScores(in combat: CombatState, activePlayerIDs: Set<Int>) -> [Int: Int] {
        var totals: [Int: Int] = [:]
        for plane in combat.planes where activePlayerIDs.contains(plane.playerID) {
            let team = Self.teamID(for: plane.playerID)
            totals[team, default: 0] += plane.score
        }
        return totals
    }

    private func winningTeamByKills(in combat: CombatState, activePlayerIDs: Set<Int>) -> Int? {
        let totals = teamScores(in: combat, activePlayerIDs: activePlayerIDs)
        for team in [0, 1] {
            if (totals[team] ?? 0) >= config.killLimit {
                return team
            }
        }
        return nil
    }

    private func winningTeamByScore(in combat: CombatState, activePlayerIDs: Set<Int>) -> Int? {
        let totals = teamScores(in: combat, activePlayerIDs: activePlayerIDs)
        let s0 = totals[0] ?? 0
        let s1 = totals[1] ?? 0
        if s0 == s1 { return nil }
        return s0 > s1 ? 0 : 1
    }

    private func topScorer(in combat: CombatState, activePlayerIDs: Set<Int>, teamID: Int) -> Int? {
        combat.planes
            .filter { activePlayerIDs.contains($0.playerID) && Self.teamID(for: $0.playerID) == teamID }
            .sorted { $0.score == $1.score ? $0.playerID < $1.playerID : $0.score > $1.score }
            .first?.playerID
    }

    public static func computeAwards(stats: [Int: MatchPlayerStats], activePlayerIDs: Set<Int>) -> [MatchAward] {
        let candidates = activePlayerIDs.sorted().map { ($0, stats[$0] ?? MatchPlayerStats()) }
        var awards: [MatchAward] = []

        if let best = candidates.filter({ $0.1.bulletKills >= 1 }).max(by: {
            $0.1.bulletKills == $1.1.bulletKills ? $0.0 > $1.0 : $0.1.bulletKills < $1.1.bulletKills
        }) {
            let label = best.1.bulletKills == 1 ? "KILL" : "KILLS"
            awards.append(MatchAward(title: "TOP ACE", playerID: best.0, detail: "\(best.1.bulletKills) \(label)"))
        }

        if let best = candidates.filter({ $0.1.shotsFired >= 4 && $0.1.bulletKills >= 1 }).max(by: { lhs, rhs in
            let la = Double(lhs.1.bulletKills) / Double(lhs.1.shotsFired)
            let ra = Double(rhs.1.bulletKills) / Double(rhs.1.shotsFired)
            return la == ra ? lhs.0 > rhs.0 : la < ra
        }) {
            let pct = Int((Double(best.1.bulletKills) / Double(best.1.shotsFired) * 100.0).rounded())
            awards.append(MatchAward(title: "SHARPSHOOTER", playerID: best.0, detail: "\(pct)% HIT"))
        }

        if let best = candidates.filter({ $0.1.midAirCollisions >= 1 }).max(by: {
            $0.1.midAirCollisions == $1.1.midAirCollisions ? $0.0 > $1.0 : $0.1.midAirCollisions < $1.1.midAirCollisions
        }) {
            awards.append(MatchAward(title: "KAMIKAZE", playerID: best.0, detail: "\(best.1.midAirCollisions) MID-AIR"))
        }

        if let best = candidates.filter({ $0.1.environmentCrashes >= 2 }).max(by: {
            $0.1.environmentCrashes == $1.1.environmentCrashes ? $0.0 > $1.0 : $0.1.environmentCrashes < $1.1.environmentCrashes
        }) {
            awards.append(MatchAward(title: "GRAVITY'S FRIEND", playerID: best.0, detail: "\(best.1.environmentCrashes) CRASHES"))
        }

        if let best = candidates.filter({ $0.1.stalls >= 2 }).max(by: {
            $0.1.stalls == $1.1.stalls ? $0.0 > $1.0 : $0.1.stalls < $1.1.stalls
        }) {
            awards.append(MatchAward(title: "STALL KING", playerID: best.0, detail: "\(best.1.stalls) STALLS"))
        }

        return Array(awards.prefix(3))
    }
}
