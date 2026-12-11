import ActivityKit
import SwiftUI
import WidgetKit

struct BedtimeLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BedtimeActivityAttributes.self) { context in
            // Lock Screen / Banner Live Activity
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text("🌙")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.25)))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.storyTitle)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(context.state.voiceEmoji) \(context.state.voiceName) · \(context.state.stageLabel)")
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.75))
                    }

                    Spacer()

                    Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                        .font(.headline)
                        .foregroundStyle(Color.yellow)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }

                HStack {
                    Text(context.state.isPlaying ? "正在轻柔哄睡" : "已暂停")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.7))
                    Spacer()
                    Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.yellow)
                }
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.12, green: 0.14, blue: 0.25))
            .activitySystemActionForegroundColor(.yellow)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("🌙")
                        .font(.title2)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(.yellow)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.storyTitle)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("\(context.state.voiceEmoji) \(context.state.voiceName) · \(context.state.stageLabel)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Text("🌙")
            } compactTrailing: {
                Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                    .foregroundStyle(.yellow)
            } minimal: {
                Text("🌙")
            }
        }
    }
}
