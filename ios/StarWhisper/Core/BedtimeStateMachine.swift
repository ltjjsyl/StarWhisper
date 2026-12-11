import Foundation

public enum BedtimeStage: Int, CaseIterable, Equatable, Sendable {
    case story = 1
    case goodnight = 2
    case lullaby = 3
    case fading = 4
    case ended = 5

    public var displayLabel: String {
        switch self {
        case .story: return "1. 听故事"
        case .goodnight: return "2. 晚安对话"
        case .lullaby, .fading, .ended: return "3. 哄睡入眠"
        }
    }
}

public struct BedtimeStateMachine: Equatable, Sendable {
    public private(set) var stage: BedtimeStage = .story
    public private(set) var goodnightTurns: Int = 0
    public let maxGoodnightTurns: Int
    public var timerMinutes: Int = 30
    public let fadeDurationSeconds: Int = 180

    public init(maxGoodnightTurns: Int = 3, timerMinutes: Int = 30) {
        self.maxGoodnightTurns = maxGoodnightTurns
        self.timerMinutes = timerMinutes
    }

    public mutating func jump(to target: BedtimeStage) {
        stage = target
    }

    public mutating func storyDidFinish() {
        if stage == .story {
            stage = .goodnight
        }
    }

    public mutating func recordGoodnightTurn(isGoodbye: Bool = false) {
        guard stage == .goodnight else { return }
        goodnightTurns += 1
        if isGoodbye || goodnightTurns >= maxGoodnightTurns {
            stage = .lullaby
        }
    }

    /// Evaluates remaining seconds in stage 3 and returns master volume multiplier [0, 1].
    public mutating func tickLullaby(remainingSeconds: Int) -> Float {
        if remainingSeconds <= 0 {
            stage = .ended
            return 0
        }
        if remainingSeconds <= fadeDurationSeconds {
            stage = .fading
            return Float(remainingSeconds) / Float(fadeDurationSeconds)
        }
        if stage == .lullaby || stage == .fading {
            stage = .lullaby
        }
        return 1.0
    }

    public mutating func cycleTimer() {
        let options = [15, 30, 45]
        if let idx = options.firstIndex(of: timerMinutes) {
            timerMinutes = options[(idx + 1) % options.count]
        } else {
            timerMinutes = 30
        }
    }
}
