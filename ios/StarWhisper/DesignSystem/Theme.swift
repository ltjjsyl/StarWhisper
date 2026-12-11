import SwiftUI

public struct ThemeTokens: Sendable {
    public let id: AppThemeId
    public let name: String
    public let mascotName: String
    public let mascotAsset: String
    public let mascotGreeting: String
    public let cornerRadius: CGFloat
    public let canvasTop: Color
    public let canvasBottom: Color
    public let cardBackground: Color
    public let cardBorder: Color
    public let primaryCardTop: Color
    public let primaryCardBottom: Color
    public let primaryCardText: Color
    public let textPrimary: Color
    public let textMuted: Color
    public let accent: Color
    public let accentText: Color
    public let parentAccent: Color
    public let isDark: Bool

    public static func tokens(for id: AppThemeId) -> ThemeTokens {
        switch id {
        case .moonlit:
            return ThemeTokens(
                id: .moonlit,
                name: "月光绘本风",
                mascotName: "小星熊",
                mascotAsset: "moonlit",
                mascotGreeting: "晚上好，月亮灯亮起来啦，听妈妈讲个故事好吗？",
                cornerRadius: 26,
                canvasTop: Color(hex: 0x151B36),
                canvasBottom: Color(hex: 0x26234D),
                cardBackground: Color.white.opacity(0.11),
                cardBorder: Color(hex: 0xF5BE58).opacity(0.24),
                primaryCardTop: Color(hex: 0xF5BE58),
                primaryCardBottom: Color(hex: 0xE59A38),
                primaryCardText: Color(hex: 0x1A1730),
                textPrimary: Color(hex: 0xFFF8E7),
                textMuted: Color(hex: 0xFFF4DA).opacity(0.72),
                accent: Color(hex: 0xF5BE58),
                accentText: Color(hex: 0x1A1730),
                parentAccent: Color(hex: 0x4338CA),
                isDark: true
            )
        case .plush:
            return ThemeTokens(
                id: .plush,
                name: "毛绒云朵风",
                mascotName: "云朵小软兔",
                mascotAsset: "plush",
                mascotGreeting: "嗨！今天想和软绵绵的小兔一起听什么魔法故事呀？",
                cornerRadius: 30,
                canvasTop: Color(hex: 0xFFF9F3),
                canvasBottom: Color(hex: 0xFFEFE8),
                cardBackground: Color.white,
                cardBorder: Color(hex: 0xFF8A75).opacity(0.22),
                primaryCardTop: Color(hex: 0xFF9E8A),
                primaryCardBottom: Color(hex: 0xFF7B6B),
                primaryCardText: .white,
                textPrimary: Color(hex: 0x4A3531),
                textMuted: Color(hex: 0x8D6E63),
                accent: Color(hex: 0xFF8A75),
                accentText: .white,
                parentAccent: Color(hex: 0xE05D4E),
                isDark: false
            )
        case .nordic:
            return ThemeTokens(
                id: .nordic,
                name: "自然木作绘本风",
                mascotName: "木作小狐狸",
                mascotAsset: "nordic",
                mascotGreeting: "森林里静悄悄的，我们一起听听家的声音吧。",
                cornerRadius: 22,
                canvasTop: Color(hex: 0xF4EFE6),
                canvasBottom: Color(hex: 0xEAE2D3),
                cardBackground: Color(hex: 0xFAF7F2),
                cardBorder: Color(hex: 0x787166).opacity(0.20),
                primaryCardTop: Color(hex: 0x6F8C74),
                primaryCardBottom: Color(hex: 0x4E6B54),
                primaryCardText: Color(hex: 0xFAF7F2),
                textPrimary: Color(hex: 0x36322B),
                textMuted: Color(hex: 0x787166),
                accent: Color(hex: 0xC86D4B),
                accentText: .white,
                parentAccent: Color(hex: 0x4E6B54),
                isDark: false
            )
        }
    }
}

public extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}
