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
    public var seats: [MatchSeat]
    public var combat: CombatState

    public init(
        seats: [MatchSeat],
        combat: CombatState,
        phase: MatchPhase = .waiting,
        timeRemaining: Double = 0,
        winnerPlayerID: Int? = nil
    ) {
        self.phase = phase
        self.timeRemaining = timeRemaining
        self.winnerPlayerID = winnerPlayerID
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
}

public struct MatchModel: Sendable {
    public var combatModel: CombatModel
    public var config: MatchConfig

    public init(combatModel: CombatModel = CombatModel(), config: MatchConfig = MatchConfig()) {
        self.combatModel = combatModel
        self.config = config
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
        let result = combatModel.step(state: next.combat, inputs: inputs, deltaTime: dt)
        next.combat = result.state

        let activePlayerIDs = Set(activeSeats.map(\.playerID))

        switch config.victoryMode {
        case .livesElimination:
            if let lifeWinner = winnerByLives(in: next.combat, activePlayerIDs: activePlayerIDs) {
                next.phase = .finished
                next.winnerPlayerID = lifeWinner
                finished = true
            }
        case .killLimit:
            if let killWinner = winnerByKills(in: next.combat, activePlayerIDs: activePlayerIDs) {
                next.phase = .finished
                next.winnerPlayerID = killWinner
                finished = true
            }
            if !finished && next.timeRemaining <= 0 {
                next.phase = .finished
                next.winnerPlayerID = winnerByScore(in: next.combat, activePlayerIDs: activePlayerIDs)
                finished = true
            }
        case .timeLimit:
            if next.timeRemaining <= 0 {
                next.phase = .finished
                next.winnerPlayerID = winnerByScore(in: next.combat, activePlayerIDs: activePlayerIDs)
                finished = true
            }
        }

        return MatchStepResult(
            state: next,
            hits: result.hits,
            respawns: result.respawns,
            bulletsFired: result.bulletsFired,
            started: started,
            finished: finished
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

    private func winnerByLives(in combat: CombatState, activePlayerIDs: Set<Int>) -> Int? {
        let contenders = combat.planes.filter { activePlayerIDs.contains($0.playerID) && $0.livesRemaining > 0 }
        guard contenders.count == 1 else { return nil }
        return contenders.first?.playerID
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
}
