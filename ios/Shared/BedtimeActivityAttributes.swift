import ActivityKit
import Foundation

public struct BedtimeActivityAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var storyTitle: String
        public var voiceName: String
        public var voiceEmoji: String
        public var stageLabel: String
        public var isPlaying: Bool
        public var endsAt: Date
        public var totalMinutes: Int

        public init(
            storyTitle: String,
            voiceName: String,
            voiceEmoji: String,
            stageLabel: String,
            isPlaying: Bool,
            endsAt: Date,
            totalMinutes: Int
        ) {
            self.storyTitle = storyTitle
            self.voiceName = voiceName
            self.voiceEmoji = voiceEmoji
            self.stageLabel = stageLabel
            self.isPlaying = isPlaying
            self.endsAt = endsAt
            self.totalMinutes = totalMinutes
        }
    }

    public var childName: String

    public init(childName: String) {
        self.childName = childName
    }
}
