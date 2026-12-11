import SwiftUI

public struct FamilyShelfView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedStory: FamilyStoryItem?

    public init() {}

    public var body: some View {
        let theme = store.theme

        ChildCanvas(theme: theme) {
            VStack(spacing: 14) {
                HStack {
                    ChildTapButton {
                        if selectedStory != nil {
                            store.speechService.stop()
                            selectedStory = nil
                        } else {
                            dismiss()
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(theme.cardBackground))
                    }
                    Spacer()
                    Text(selectedStory == nil ? "📸 我们的家庭故事" : "家庭专属绘本")
                        .font(.headline.weight(.bold))
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }

                if let story = selectedStory {
                    detailView(story: story, theme: theme)
                } else {
                    shelfView(theme: theme)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .navigationBarHidden(true)
        .onDisappear { store.speechService.stop() }
    }

    @ViewBuilder
    private func shelfView(theme: ThemeTokens) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                ForEach(store.familyStories) { story in
                    let voice = store.voices.first(where: { $0.id == story.voiceId }) ?? store.activeVoice
                    Button {
                        Haptics.soft()
                        selectedStory = story
                    } label: {
                        ChildCard(theme: theme, padding: 0) {
                            VStack(alignment: .leading, spacing: 0) {
                                storyImage(story)
                                    .frame(height: 140)
                                    .clipped()
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(story.title)
                                            .font(.headline.weight(.bold))
                                        Spacer()
                                        Text("\(voice.emoji) \(voice.role)原声")
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(theme.accent.opacity(0.22)))
                                    }
                                    Text(story.summary)
                                        .font(.caption)
                                        .foregroundStyle(theme.textMuted)
                                        .lineLimit(2)
                                }
                                .padding(14)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func detailView(story: FamilyStoryItem, theme: ThemeTokens) -> some View {
        let voice = store.voices.first(where: { $0.id == story.voiceId }) ?? store.activeVoice
        ChildCard(theme: theme, padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                storyImage(story)
                    .frame(height: 190)
                    .clipped()
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(voice.emoji) \(voice.name)讲述")
                        .font(.caption)
                        .foregroundStyle(theme.textMuted)
                    Text(story.title)
                        .font(.title3.weight(.bold))
                    ScrollView(showsIndicators: false) {
                        Text(story.content)
                            .font(.subheadline)
                            .lineSpacing(5)
                    }
                    HStack(spacing: 10) {
                        Button {
                            Haptics.soft()
                            store.speechService.speak(story.content, role: voice.role)
                            store.showToast("正在播放父母原声与家庭绘本朗读 🔊")
                        } label: {
                            HStack {
                                Image(systemName: "speaker.wave.2.fill")
                                Text("播放朗读")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(theme.accentText)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.accent))
                        }
                        .buttonStyle(.plain)

                        Button {
                            Haptics.soft()
                            Task { await store.favoriteFamilyStory(id: story.id) }
                        } label: {
                            Image(systemName: "star.fill")
                                .font(.title3)
                                .frame(width: 54, height: 54)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous))
        }
    }

    @ViewBuilder
    private func storyImage(_ story: FamilyStoryItem) -> some View {
        if let asset = story.localAssetName {
            Image(asset)
                .resizable()
                .scaledToFill()
        } else {
            Image("zoo")
                .resizable()
                .scaledToFill()
        }
    }
}
