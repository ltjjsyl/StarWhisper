import Foundation

public enum AgeGroup: String, Codable, CaseIterable, Identifiable, Sendable {
    case twoToFour = "2-4"
    case fourToSix = "4-6"
    case sixToEight = "6-8"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .twoToFour: return "2-4岁 启蒙"
        case .fourToSix: return "4-6岁 探索"
        case .sixToEight: return "6-8岁 成长"
        }
    }
}

public enum AppThemeId: String, Codable, CaseIterable, Identifiable, Sendable {
    case moonlit
    case plush
    case nordic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .moonlit: return "月光绘本风"
        case .plush: return "毛绒云朵风"
        case .nordic: return "自然木作绘本风"
        }
    }

    public var shortLabel: String {
        switch self {
        case .moonlit: return "🌙 月光绘本"
        case .plush: return "☁️ 毛绒云朵"
        case .nordic: return "🪵 自然木作"
        }
    }
}

public enum StoryHero: String, Codable, CaseIterable, Identifiable, Sendable {
    case dinosaur = "小恐龙"
    case rabbit = "小兔子"
    case astronaut = "宇航员"
    case kitten = "小猫咪"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .dinosaur: return "🦕"
        case .rabbit: return "🐰"
        case .astronaut: return "🚀"
        case .kitten: return "🐱"
        }
    }
}

public enum StoryMood: String, Codable, CaseIterable, Identifiable, Sendable {
    case happy = "开心"
    case hug = "想抱抱"
    case curious = "好奇"
    case sleepy = "困困的"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .happy: return "😊"
        case .hug: return "🤗"
        case .curious: return "🤔"
        case .sleepy: return "😴"
        }
    }
}

public enum VoiceRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case mom = "妈妈"
    case dad = "爸爸"
    case grandpa = "爷爷"
    case grandma = "奶奶"
    case maternalGrandpa = "外公"
    case maternalGrandma = "外婆"
    case other = "其他"

    public var id: String { rawValue }

    public var emoji: String {
        switch self {
        case .mom: return "👩"
        case .dad: return "👨"
        case .grandpa, .maternalGrandpa: return "👴"
        case .grandma, .maternalGrandma: return "👵"
        case .other: return "🎙️"
        }
    }
}

public enum ReviewStatus: String, Codable, Sendable {
    case approved
    case pending
    case rejected
}

public enum VoiceStatus: String, Codable, Sendable {
    case processing
    case ready
    case failed
}

public enum JobStatus: String, Codable, Sendable {
    case queued
    case running
    case succeeded
    case failed
}

public struct ChildProfile: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var age: Int
    public var starsCount: Int

    public init(id: String, name: String, age: Int, starsCount: Int) {
        self.id = id
        self.name = name
        self.age = age
        self.starsCount = starsCount
    }
}

public struct VoiceProfile: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var role: String
    public var style: String
    public var emoji: String
    public var status: VoiceStatus
    public var isDefault: Bool
    public var createdAt: Date
    public var consentAt: Date
    public var sampleText: String
    public var providerName: String?

    public init(
        id: String,
        name: String,
        role: String,
        style: String,
        emoji: String,
        status: VoiceStatus,
        isDefault: Bool,
        createdAt: Date,
        consentAt: Date,
        sampleText: String,
        providerName: String? = "mock"
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.style = style
        self.emoji = emoji
        self.status = status
        self.isDefault = isDefault
        self.createdAt = createdAt
        self.consentAt = consentAt
        self.sampleText = sampleText
        self.providerName = providerName
    }
}

public struct SynthesizeResponse: Codable, Sendable {
    public var audioUrl: String?
    public var providerName: String

    public init(audioUrl: String?, providerName: String) {
        self.audioUrl = audioUrl
        self.providerName = providerName
    }
}

public struct ConsentPhraseResponse: Codable, Sendable {
    public var phraseId: String
    public var phrase: String
    public var expiresAt: Date
}

public struct StoryItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var body: String
    public var hero: String
    public var mood: String
    public var voiceId: String
    public var ageGroup: String
    public var reviewStatus: ReviewStatus
    public var audioUrl: String?
    public var createdAt: Date
    public var isFavorite: Bool
}

public struct FamilyStoryItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var summary: String
    public var content: String
    public var voiceId: String
    public var photoUrl: String
    public var illustrationUrl: String
    public var voiceNoteUrl: String?
    public var createdAt: Date
    public var localAssetName: String?

    public init(
        id: String,
        title: String,
        summary: String,
        content: String,
        voiceId: String,
        photoUrl: String,
        illustrationUrl: String,
        voiceNoteUrl: String? = nil,
        createdAt: Date = Date(),
        localAssetName: String? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.content = content
        self.voiceId = voiceId
        self.photoUrl = photoUrl
        self.illustrationUrl = illustrationUrl
        self.voiceNoteUrl = voiceNoteUrl
        self.createdAt = createdAt
        self.localAssetName = localAssetName
    }
}

public struct ParentControls: Codable, Equatable, Sendable {
    public var dailyLimitMin: Int
    public var usedTodayMin: Int
    public var bedtimeStart: String
    public var sleepLockTime: String
    public var ageGroup: AgeGroup
    public var eyeProtection: Bool
    public var filterScary: Bool
    public var reviewNewStories: Bool
    public var dayTheme: AppThemeId

    public init(
        dailyLimitMin: Int = 45,
        usedTodayMin: Int = 0,
        bedtimeStart: String = "20:30",
        sleepLockTime: String = "21:30",
        ageGroup: AgeGroup = .fourToSix,
        eyeProtection: Bool = true,
        filterScary: Bool = true,
        reviewNewStories: Bool = false,
        dayTheme: AppThemeId = .moonlit
    ) {
        self.dailyLimitMin = dailyLimitMin
        self.usedTodayMin = usedTodayMin
        self.bedtimeStart = bedtimeStart
        self.sleepLockTime = sleepLockTime
        self.ageGroup = ageGroup
        self.eyeProtection = eyeProtection
        self.filterScary = filterScary
        self.reviewNewStories = reviewNewStories
        self.dayTheme = dayTheme
    }

    public var isQuotaExhausted: Bool {
        usedTodayMin >= dailyLimitMin
    }
}

public struct FavoriteItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var kind: String
    public var refId: String
    public var title: String
    public var voiceName: String
    public var createdAt: Date
}

public struct FavoriteResult: Codable, Sendable {
    public var favorite: FavoriteItem
    public var child: ChildProfile
}

public struct InteractionLogItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var at: Date
    public var type: String
    public var detail: String
    public var mood: String
}

public struct ChatTurnResponse: Codable, Sendable {
    public var reply: String
    public var mood: String
    public var safe: Bool
    public var child: ChildProfile
}

public struct ChatMessage: Identifiable, Equatable, Sendable {
    public var id: UUID = UUID()
    public var isFromChild: Bool
    public var text: String
    public var at: Date = Date()
}

public struct JobResponse: Codable, Sendable {
    public var id: String
    public var kind: String
    public var status: JobStatus
    public var resultId: String?
    public var error: String?
}

public struct AppSnapshot: Codable, Sendable {
    public var child: ChildProfile
    public var voices: [VoiceProfile]
    public var controls: ParentControls
    public var familyStories: [FamilyStoryItem]
    public var favorites: [FavoriteItem]
    public var logs: [InteractionLogItem]
}

public struct APIErrorPayload: Codable, Sendable {
    public struct Detail: Codable, Sendable {
        public var code: String
        public var message: String
    }
    public var error: Detail
}

public enum StarWhisperError: LocalizedError, Sendable {
    case dailyLimitReached(String)
    case serverError(code: String, message: String)
    case network(String)
    case invalidURL

    public var errorDescription: String? {
        switch self {
        case .dailyLimitReached(let msg): return msg
        case .serverError(_, let msg): return msg
        case .network(let msg): return msg
        case .invalidURL: return "服务器地址格式无效"
        }
    }
}
