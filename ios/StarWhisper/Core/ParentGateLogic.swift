import Foundation

public struct ParentGateQuestion: Equatable, Sendable {
    public let prompt: String
    public let answer: Int
    public let options: [Int]

    public static func random() -> ParentGateQuestion {
        let a = Int.random(in: 3...9)
        let b = Int.random(in: 3...9)
        let ans = a * b
        var opts: Set<Int> = [ans]
        while opts.count < 3 {
            let delta = Int.random(in: -5...5)
            let candidate = ans + delta
            if candidate > 0 && candidate != ans {
                opts.insert(candidate)
            }
        }
        return ParentGateQuestion(prompt: "\(a) × \(b) = ?", answer: ans, options: opts.sorted())
    }
}
