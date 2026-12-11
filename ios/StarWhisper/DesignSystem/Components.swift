import SwiftUI
import UIKit

public enum Haptics {
    @MainActor
    public static func soft() {
        let gen = UIImpactFeedbackGenerator(style: .soft)
        gen.impactOccurred()
    }

    @MainActor
    public static func success() {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(.success)
    }
}

public struct ChildCanvas<Content: View>: View {
    public let theme: ThemeTokens
    @ViewBuilder public let content: () -> Content

    public init(theme: ThemeTokens, @ViewBuilder content: @escaping () -> Content) {
        self.theme = theme
        self.content = content
    }

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [theme.canvasTop, theme.canvasBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            content()
        }
        .foregroundStyle(theme.textPrimary)
        .fontDesign(.rounded)
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }
}

public struct ChildCard<Content: View>: View {
    public let theme: ThemeTokens
    public var padding: CGFloat = 16
    @ViewBuilder public let content: () -> Content

    public init(theme: ThemeTokens, padding: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.theme = theme
        self.padding = padding
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                    .fill(theme.cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                            .stroke(theme.cardBorder, lineWidth: 1)
                    )
            )
    }
}

public struct ChildTapButton<Label: View>: View {
    public let action: () -> Void
    @ViewBuilder public let label: () -> Label

    public init(action: @escaping () -> Void, @ViewBuilder label: @escaping () -> Label) {
        self.action = action
        self.label = label
    }

    public var body: some View {
        Button {
            Haptics.soft()
            action()
        } label: {
            label()
                .frame(minWidth: 56, minHeight: 56)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
