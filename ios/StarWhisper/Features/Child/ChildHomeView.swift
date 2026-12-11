import SwiftUI

public struct ChildHomeView: View {
    @Environment(AppStore.self) private var store

    public init() {}

    public var body: some View {
        let theme = store.theme
        let voice = store.activeVoice
        let locked = store.isSleepLocked || store.controls.isQuotaExhausted

        ChildCanvas(theme: theme) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Top bar: voice switcher + parent gate lock
                    HStack {
                        Button {
                            Haptics.soft()
                            store.cycleActiveVoice()
                        } label: {
                            HStack(spacing: 6) {
                                Text(voice.emoji)
                                Text(voice.name)
                                    .font(.subheadline.weight(.semibold))
                                Image(systemName: "chevron.down")
                                    .font(.caption2)
                                    .opacity(0.75)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(theme.cardBackground))
                            .overlay(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            Haptics.soft()
                            store.showParentGate = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                Text("家长")
                                    .font(.subheadline.weight(.medium))
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(theme.cardBackground))
                            .overlay(Capsule().stroke(theme.cardBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    // Mascot greeting card
                    ChildCard(theme: theme) {
                        HStack(spacing: 14) {
                            Image(theme.mascotAsset)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 80, height: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .stroke(Color.white.opacity(0.3), lineWidth: 1)
                                )
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(theme.mascotName) · 陪伴中")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.textMuted)
                                Text("\(store.child.name)，\(theme.mascotGreeting)")
                                    .font(.subheadline.weight(.semibold))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }

                    // Hero CTA: Bedtime Companion (always available, never quota-limited)
                    Button {
                        Haptics.soft()
                        store.childPath.append(.bedtime)
                    } label: {
                        HStack(spacing: 14) {
                            Text("🌙")
                                .font(.title)
                                .frame(width: 56, height: 56)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.24)))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("睡前陪伴")
                                    .font(.title3.weight(.bold))
                                Text("\(voice.name)讲故事 · 哄睡儿歌 · 白噪音")
                                    .font(.caption)
                                    .opacity(0.88)
                            }
                            Spacer()
                            Image(systemName: "play.fill")
                                .font(.body)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color.white.opacity(0.25)))
                        }
                        .foregroundStyle(theme.primaryCardText)
                        .padding(18)
                        .background(
                            RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [theme.primaryCardTop, theme.primaryCardBottom],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                    }
                    .buttonStyle(.plain)

                    if locked {
                        ChildCard(theme: theme, padding: 14) {
                            HStack(spacing: 10) {
                                Text("🌟")
                                    .font(.title2)
                                Text(store.isSleepLocked ? "已经到休眠时间啦，点击上方「睡前陪伴」安心入睡吧～" : "今天的星星要睡觉啦，现在只保留「睡前陪伴」陪你入睡哦。")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(theme.textMuted)
                                Spacer(minLength: 0)
                            }
                        }
                    }

                    // 2x2 Visual Feature Grid (spacing >= 14pt, large tap targets)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        featureTile(
                            icon: "✨",
                            title: "变个故事",
                            subtitle: "点点图标听故事",
                            tint: .orange.opacity(0.22),
                            disabled: locked
                        ) {
                            store.childPath.append(.story)
                        }

                        featureTile(
                            icon: "🎙️",
                            title: "聊聊吧",
                            subtitle: "和\(theme.mascotName)说话",
                            tint: .blue.opacity(0.22),
                            disabled: locked
                        ) {
                            store.childPath.append(.chat)
                        }

                        featureTile(
                            icon: "📸",
                            title: "家庭故事",
                            subtitle: "\(store.familyStories.count) 本专属绘本",
                            tint: .pink.opacity(0.22),
                            disabled: locked
                        ) {
                            store.childPath.append(.family)
                        }

                        featureTile(
                            icon: "⭐",
                            title: "成长宝盒",
                            subtitle: "已收集 \(store.child.starsCount) 颗星星",
                            tint: .green.opacity(0.22),
                            disabled: false
                        ) {
                            store.childPath.append(.memories)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
        .navigationBarHidden(true)
    }

    @ViewBuilder
    private func featureTile(
        icon: String,
        title: String,
        subtitle: String,
        tint: Color,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let theme = store.theme
        Button {
            Haptics.soft()
            if disabled {
                store.showToast("今天的星星要睡觉啦，先去听睡前陪伴吧 🌙")
            } else {
                action()
            }
        } label: {
            ChildCard(theme: theme, padding: 16) {
                VStack(spacing: 10) {
                    Text(icon)
                        .font(.largeTitle)
                        .frame(width: 56, height: 56)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint))
                    Text(title)
                        .font(.headline.weight(.bold))
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(theme.textMuted)
                }
                .frame(maxWidth: .infinity, minHeight: 132)
            }
            .opacity(disabled ? 0.45 : 1.0)
        }
        .buttonStyle(.plain)
    }
}
