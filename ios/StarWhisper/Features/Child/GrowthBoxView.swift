import SwiftUI

public struct GrowthBoxView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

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
                    Text("⭐ \(store.child.name)的成长宝盒")
                        .font(.headline.weight(.bold))
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }

                // Star Jar Card
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("已点亮成长小星星")
                            .font(.caption.weight(.semibold))
                            .opacity(0.85)
                        Text("\(store.child.starsCount) 颗 ⭐")
                            .font(.largeTitle.weight(.bold))
                    }
                    Spacer()
                    Text("🫙")
                        .font(.system(size: 48))
                }
                .foregroundStyle(theme.primaryCardText)
                .padding(18)
                .background(
                    RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                        .fill(LinearGradient(colors: [theme.primaryCardTop, theme.primaryCardBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                )

                // Favorites List
                VStack(alignment: .leading, spacing: 10) {
                    Text("❤️ 最爱听的故事")
                        .font(.subheadline.weight(.bold))
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 10) {
                            ForEach(store.favorites) { fav in
                                ChildCard(theme: theme, padding: 14) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(fav.title)
                                                .font(.subheadline.weight(.bold))
                                            Text(fav.voiceName)
                                                .font(.caption2)
                                                .foregroundStyle(theme.textMuted)
                                        }
                                        Spacer()
                                        Button {
                                            Haptics.soft()
                                            store.setBedtimeStory(
                                                title: fav.title,
                                                body: "夜晚降临啦，\(fav.voiceName)轻声为你讲起你最喜欢的\(fav.title)……"
                                            )
                                        } label: {
                                            Image(systemName: "play.fill")
                                                .font(.caption)
                                                .foregroundStyle(theme.accentText)
                                                .frame(width: 44, height: 44)
                                                .background(Circle().fill(theme.accent))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .navigationBarHidden(true)
    }
}
