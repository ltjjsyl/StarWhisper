import SwiftUI

public struct StoryBuilderView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedHero: StoryHero = .dinosaur
    @State private var selectedMood: StoryMood = .sleepy
    @State private var generatedStory: StoryItem?
    @State private var isGenerating = false
    @State private var enteredAt = Date()

    public init() {}

    public var body: some View {
        let theme = store.theme

        ChildCanvas(theme: theme) {
            VStack(spacing: 16) {
                HStack {
                    ChildTapButton { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(theme.cardBackground))
                    }
                    Spacer()
                    Text("✨ 变个专属故事")
                        .font(.headline.weight(.bold))
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }

                if let story = generatedStory {
                    generatedCard(story: story, theme: theme)
                } else {
                    pickerFlow(theme: theme)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .navigationBarHidden(true)
        .onAppear { enteredAt = Date() }
        .onDisappear {
            store.voicePlayer.stop()
            store.speechService.stop()
            let mins = max(0, Int(Date().timeIntervalSince(enteredAt) / 60))
            if mins > 0 {
                Task { await store.recordUsage(minutes: mins, feature: "story") }
            }
        }
    }

    @ViewBuilder
    private func pickerFlow(theme: ThemeTokens) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("1. 选今天的小主角")
                    .font(.subheadline.weight(.bold))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(StoryHero.allCases) { hero in
                        let active = selectedHero == hero
                        Button {
                            Haptics.soft()
                            selectedHero = hero
                        } label: {
                            ChildCard(theme: theme, padding: 10) {
                                VStack(spacing: 6) {
                                    Text(hero.icon).font(.title)
                                    Text(hero.rawValue).font(.caption2.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity, minHeight: 68)
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                                    .stroke(active ? theme.accent : Color.clear, lineWidth: 2.5)
                            )
                            .opacity(active ? 1 : 0.78)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("2. \(store.child.name)现在的心情")
                    .font(.subheadline.weight(.bold))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(StoryMood.allCases) { mood in
                        let active = selectedMood == mood
                        Button {
                            Haptics.soft()
                            selectedMood = mood
                        } label: {
                            ChildCard(theme: theme, padding: 10) {
                                VStack(spacing: 6) {
                                    Text(mood.icon).font(.title)
                                    Text(mood.rawValue).font(.caption2.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity, minHeight: 68)
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                                    .stroke(active ? theme.accent : Color.clear, lineWidth: 2.5)
                            )
                            .opacity(active ? 1 : 0.78)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("3. 请谁来给你讲？")
                    .font(.subheadline.weight(.bold))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(store.voices) { voice in
                            let active = voice.id == store.activeVoice.id
                            Button {
                                Haptics.soft()
                                store.selectVoice(id: voice.id)
                            } label: {
                                Text("\(voice.emoji) \(voice.name)")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 48)
                                    .background(Capsule().fill(theme.cardBackground))
                                    .overlay(Capsule().stroke(active ? theme.accent : theme.cardBorder, lineWidth: active ? 2 : 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }

        Button {
            Haptics.soft()
            isGenerating = true
            Task {
                generatedStory = await store.generateStory(hero: selectedHero, mood: selectedMood)
                isGenerating = false
                if let s = generatedStory, s.reviewStatus == .approved {
                    store.playAudioOrTTS(text: s.body, role: store.activeVoice.role, rawAudioURL: s.audioUrl)
                }
            }
        } label: {
            HStack(spacing: 8) {
                if isGenerating {
                    ProgressView().tint(theme.primaryCardText)
                } else {
                    Text("✨")
                }
                Text(isGenerating ? "正在施展故事魔法…" : "魔法变出专属故事")
                    .font(.headline.weight(.bold))
            }
            .foregroundStyle(theme.primaryCardText)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(
                RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                    .fill(LinearGradient(colors: [theme.primaryCardTop, theme.primaryCardBottom], startPoint: .leading, endPoint: .trailing))
            )
        }
        .buttonStyle(.plain)
        .disabled(isGenerating)
    }

    @ViewBuilder
    private func generatedCard(story: StoryItem, theme: ThemeTokens) -> some View {
        ChildCard(theme: theme) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("\(store.activeVoice.emoji) \(store.activeVoice.name)讲述")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(theme.accent.opacity(0.22)))
                    Spacer()
                    Text(store.controls.ageGroup.displayName)
                        .font(.caption2)
                        .foregroundStyle(theme.textMuted)
                }

                if story.reviewStatus == .pending {
                    VStack(spacing: 12) {
                        Text("🛡️")
                            .font(.largeTitle)
                        Text("等爸爸妈妈看一下哦")
                            .font(.headline.weight(.bold))
                        Text("家长已开启「新故事先审核」，确认通过后就可以收听啦。")
                            .font(.caption)
                            .foregroundStyle(theme.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    Text(story.title)
                        .font(.title3.weight(.bold))
                    ScrollView(showsIndicators: false) {
                        Text(story.body)
                            .font(.subheadline)
                            .lineSpacing(6)
                    }
                }

                Spacer(minLength: 8)

                if story.reviewStatus == .approved {
                    Button {
                        Haptics.soft()
                        Task { await store.favoriteStory(id: story.id) }
                    } label: {
                        Text("⭐ 收藏到成长宝盒 (+1 星星)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(theme.accentText)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.accent))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 12) {
                    if story.reviewStatus == .approved {
                        Button {
                            Haptics.soft()
                            store.speechService.stop()
                            store.setBedtimeStory(title: story.title, body: story.body)
                        } label: {
                            Text("🌙 设为睡前听")
                                .font(.footnote.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        Haptics.soft()
                        store.speechService.stop()
                        generatedStory = nil
                    } label: {
                        Text("🔄 再变一个")
                            .font(.footnote.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
