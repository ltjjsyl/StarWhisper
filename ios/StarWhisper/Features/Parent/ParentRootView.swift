import SwiftUI

public struct ParentRootView: View {
    @Environment(AppStore.self) private var store

    public init() {}

    public var body: some View {
        TabView {
            NavigationStack {
                VoiceStudioView()
                    .toolbar { backToChildToolbar }
            }
            .tabItem {
                Label("声音克隆", systemImage: "mic.fill")
            }

            NavigationStack {
                FamilyWorkshopView()
                    .toolbar { backToChildToolbar }
            }
            .tabItem {
                Label("家庭故事", systemImage: "photo.on.rectangle.angled")
            }

            NavigationStack {
                ParentMemoriesView()
                    .toolbar { backToChildToolbar }
            }
            .tabItem {
                Label("成长记忆", systemImage: "sparkles")
            }

            NavigationStack {
                ParentControlsView()
                    .toolbar { backToChildToolbar }
            }
            .tabItem {
                Label("家长控制", systemImage: "shield.lefthalf.filled")
            }
        }
        .tint(store.theme.parentAccent)
        .preferredColorScheme(.light)
    }

    @ToolbarContentBuilder
    private var backToChildToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                store.mode = .child
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("儿童端")
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Text("\(store.child.name)·\(store.child.age)岁")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
