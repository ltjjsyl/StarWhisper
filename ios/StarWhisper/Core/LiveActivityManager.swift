import ActivityKit
import Foundation

@MainActor
public final class LiveActivityManager {
    private var currentActivity: Activity<BedtimeActivityAttributes>?

    public init() {}

    public func start(
        childName: String,
        storyTitle: String,
        voiceName: String,
        voiceEmoji: String,
        stageLabel: String,
        isPlaying: Bool,
        totalMinutes: Int
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attrs = BedtimeActivityAttributes(childName: childName)
        let state = BedtimeActivityAttributes.ContentState(
            storyTitle: storyTitle,
            voiceName: voiceName,
            voiceEmoji: voiceEmoji,
            stageLabel: stageLabel,
            isPlaying: isPlaying,
            endsAt: Date().addingTimeInterval(TimeInterval(totalMinutes * 60)),
            totalMinutes: totalMinutes
        )
        let content = ActivityContent(state: state, staleDate: state.endsAt)
        do {
            currentActivity = try Activity.request(attributes: attrs, content: content)
        } catch {
            // Silently ignore on simulator/devices where Live Activities are unavailable
        }
    }

    public func update(
        storyTitle: String,
        voiceName: String,
        voiceEmoji: String,
        stageLabel: String,
        isPlaying: Bool,
        remainingSeconds: Int,
        totalMinutes: Int
    ) {
        guard let activity = currentActivity else { return }
        let state = BedtimeActivityAttributes.ContentState(
            storyTitle: storyTitle,
            voiceName: voiceName,
            voiceEmoji: voiceEmoji,
            stageLabel: stageLabel,
            isPlaying: isPlaying,
            endsAt: Date().addingTimeInterval(TimeInterval(max(0, remainingSeconds))),
            totalMinutes: totalMinutes
        )
        Task {
            await activity.update(ActivityContent(state: state, staleDate: state.endsAt))
        }
    }

    public func end() {
        guard let activity = currentActivity else { return }
        currentActivity = nil
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
