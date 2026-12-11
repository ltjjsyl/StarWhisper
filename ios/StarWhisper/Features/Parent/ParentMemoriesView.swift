import SwiftUI

public struct ParentMemoriesView: View {
    @Environment(AppStore.self) private var store

    public init() {}

    public var body: some View {
        List {
            Section("成长星星汇总") {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(store.child.name)的成长宝盒")
                            .font(.headline)
                        Text("收藏故事或完成对话即可点亮星星")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(store.child.starsCount) ⭐")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.orange)
                }
            }

            if !store.pendingStories.isEmpty {
                Section("待家长审核的新故事（\(store.pendingStories.count)）") {
                    ForEach(store.pendingStories) { story in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(story.title).font(.subheadline.weight(.bold))
                            Text(story.body).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                            HStack {
                                Button("通过") {
                                    Task { await store.reviewStory(id: story.id, approve: true) }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                Button("驳回", role: .destructive) {
                                    Task { await store.reviewStory(id: story.id, approve: false) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Section("宝宝最爱的故事（\(store.favorites.count)）") {
                ForEach(store.favorites) { fav in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(fav.title).font(.subheadline.weight(.semibold))
                            Text(fav.voiceName).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "star.fill").foregroundStyle(.orange)
                    }
                }
            }
        }
        .navigationTitle("成长记忆")
    }
}
