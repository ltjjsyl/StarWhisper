import SwiftUI

public struct RootView: View {
    @Environment(AppStore.self) private var store

    public init() {}

    public var body: some View {
        @Bindable var bindableStore = store

        ZStack(alignment: .bottom) {
            Group {
                switch store.mode {
                case .child:
                    NavigationStack(path: $bindableStore.childPath) {
                        ChildHomeView()
                            .navigationDestination(for: ChildRoute.self) { route in
                                switch route {
                                case .bedtime: BedtimeView()
                                case .story: StoryBuilderView()
                                case .chat: ChatView()
                                case .family: FamilyShelfView()
                                case .memories: GrowthBoxView()
                                }
                            }
                    }
                case .parent:
                    ParentRootView()
                }
            }
            .animation(.easeInOut(duration: 0.45), value: store.effectiveThemeId)

            if let toast = store.toastMessage {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $bindableStore.showParentGate) {
            ParentGateView()
        }
    }
}
