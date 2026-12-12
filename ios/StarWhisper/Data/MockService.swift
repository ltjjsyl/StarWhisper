import Foundation

public actor MockStarWhisperService: StarWhisperService {
    private var child: ChildProfile
    private var voices: [VoiceProfile]
    private var controls: ParentControls
    private var stories: [StoryItem] = []
    private var familyStories: [FamilyStoryItem]
    private var favorites: [FavoriteItem]
    private var logs: [InteractionLogItem]
    private var usedPhrases: Set<String> = []
    private var validPhrases: [String: Date] = [:]
    private var storyCounter = 0

    private static let scaryKeywords = ["恐怖", "鬼", "杀", "血", "死", "怪兽吃人", "暴力", "打架", "恶魔", "僵尸"]
    private static let titleThemes = ["星星糖果", "月亮小船", "云朵秋千", "萤火虫灯笼", "会唱歌的晚风", "彩虹被子"]
    private static let cannedAnswers: [String: (String, String)] = [
        "为什么月亮跟着我走？": ("因为月亮离我们超级超级远呀！就像你在远处看一座大山，不管你走到哪里，月亮都会温柔地看着小橙子回家哦。", "好奇探索"),
        "我今天交了新朋友！": ("哇太棒啦！能和新朋友一起玩真开心，明天你还可以把今天听的小恐龙故事分享给新朋友听呢！", "开心愉悦"),
        "我晚上有点怕黑…": ("没关系呀，黑夜只是天空盖上了深蓝色的小被子。打开妈妈的声音和月亮灯，小星熊会一直守在床边陪你的。", "情绪安抚"),
        "小恐龙怎么睡觉呀？": ("小恐龙会找一块软软的蕨类草垫，把长尾巴卷成一个圈，听着树叶沙沙的雨声呼噜呼噜睡着啦！", "好奇探索")
    ]

    public init() {
        let now = Date()
        self.child = ChildProfile(id: "ch_local", name: "小橙子", age: 4, starsCount: 18)
        let mom = VoiceProfile(
            id: "v_mom",
            name: "妈妈的声音",
            role: "妈妈",
            style: "温柔哄睡",
            emoji: "👩",
            status: .ready,
            isDefault: true,
            createdAt: now,
            consentAt: now,
            sampleText: "宝贝别怕，妈妈的声音一直陪着你慢慢进入梦乡。"
        )
        let dad = VoiceProfile(
            id: "v_dad",
            name: "爸爸的声音",
            role: "爸爸",
            style: "幽默冒险",
            emoji: "👨",
            status: .ready,
            isDefault: false,
            createdAt: now,
            consentAt: now,
            sampleText: "小橙子出发咯！今天爸爸带你坐着小火箭去看月亮！"
        )
        let grandma = VoiceProfile(
            id: "v_grandma",
            name: "奶奶的声音",
            role: "奶奶",
            style: "暖心童谣",
            emoji: "👵",
            status: .ready,
            isDefault: false,
            createdAt: now,
            consentAt: now,
            sampleText: "摇啊摇，摇到外婆桥，乖宝宝闭上眼睛睡大觉。"
        )
        self.voices = [mom, dad, grandma]
        self.controls = ParentControls()
        self.familyStories = [
            FamilyStoryItem(
                id: "fs_1",
                title: "周末去动物园看长颈鹿",
                summary: "爸爸妈妈带小橙子认识了爱吃嫩树叶的长颈鹿「小高」。",
                content: "星期天下午，阳光像蜂蜜一样洒在动物园的小路上。小橙子穿着最喜欢的黄色背带裤，拉着爸爸妈妈的手，远远就看见了一位脖子长长的新朋友——长颈鹿小高。妈妈轻声说：『你看，小高正低着头向你打招呼呢。』",
                voiceId: mom.id,
                photoUrl: "",
                illustrationUrl: "",
                createdAt: now.addingTimeInterval(-86400 * 3),
                localAssetName: "zoo"
            ),
            FamilyStoryItem(
                id: "fs_2",
                title: "小橙子的四岁生日蜡烛",
                summary: "吹灭四根小蜡烛的那一刻，许下了想要飞去星星上的愿望。",
                content: "客厅的灯轻轻关上了，蛋糕上亮起四朵暖暖的小火苗。爸爸抱着小橙子一起数『一、二、三』，小橙子鼓起圆圆的腮帮子，呼——一下子吹灭了所有蜡烛，屋子里响起爸爸妈妈温柔的掌声。",
                voiceId: dad.id,
                photoUrl: "",
                illustrationUrl: "",
                createdAt: now.addingTimeInterval(-86400 * 10),
                localAssetName: "moonlit"
            )
        ]
        self.favorites = [
            FavoriteItem(id: "fav_1", kind: "story", refId: "seed_1", title: "《月亮邮差的小恐龙》", voiceName: "妈妈的声音", createdAt: now.addingTimeInterval(-86400)),
            FavoriteItem(id: "fav_2", kind: "familyStory", refId: "fs_1", title: "周末去动物园看长颈鹿", voiceName: "妈妈的声音", createdAt: now.addingTimeInterval(-86400 * 3))
        ]
        self.logs = [
            InteractionLogItem(id: "log_1", at: now.addingTimeInterval(-600), type: "bedtime", detail: "用「妈妈的声音」收听《月亮邮差的小恐龙》", mood: "情绪平稳"),
            InteractionLogItem(id: "log_2", at: now.addingTimeInterval(-1800), type: "chat", detail: "提问：「为什么月亮会跟着我走？」", mood: "好奇探索"),
            InteractionLogItem(id: "log_3", at: now.addingTimeInterval(-3600), type: "familyStory", detail: "回听《周末去动物园看长颈鹿》", mood: "开心愉悦")
        ]
    }

    public func bootstrap(childName: String?, childAge: Int?) async throws -> AppSnapshot {
        if let childName, !childName.isEmpty { child.name = childName }
        if let childAge { child.age = childAge }
        return AppSnapshot(
            child: child,
            voices: voices,
            controls: controls,
            familyStories: familyStories,
            favorites: favorites,
            logs: logs
        )
    }

    public func updateChild(name: String?, age: Int?) async throws -> ChildProfile {
        if let name, !name.isEmpty { child.name = name }
        if let age { child.age = age }
        return child
    }

    public func fetchVoices() async throws -> [VoiceProfile] {
        voices
    }

    public func requestConsentPhrase() async throws -> ConsentPhraseResponse {
        let code = String(format: "%04d", Int.random(in: 0...9999))
        let id = "cp_\(UUID().uuidString.prefix(8))"
        let exp = Date().addingTimeInterval(600)
        validPhrases[id] = exp
        return ConsentPhraseResponse(
            phraseId: id,
            phrase: "本人自愿授权晚安星语录制声纹，仅用于家庭内部儿童陪伴，授权码 \(code)。",
            expiresAt: exp
        )
    }

    public func createVoice(
        role: VoiceRole,
        style: String,
        phraseId: String,
        consentAudio: Data,
        sampleAudios: [Data],
        sampleTexts: [String]
    ) async throws -> VoiceProfile {
        guard sampleAudios.count == 3 else {
            throw StarWhisperError.serverError(code: "invalid_sample_count", message: "请录制 3 句引导朗读")
        }
        guard let exp = validPhrases[phraseId], exp > Date(), !usedPhrases.contains(phraseId) else {
            throw StarWhisperError.serverError(code: "invalid_consent_phrase", message: "授权口令无效或已使用")
        }
        usedPhrases.insert(phraseId)
        let now = Date()
        let v = VoiceProfile(
            id: "v_\(UUID().uuidString.prefix(8))",
            name: "\(role.rawValue)的声音",
            role: role.rawValue,
            style: style,
            emoji: role.emoji,
            status: .ready,
            isDefault: false,
            createdAt: now,
            consentAt: now,
            sampleText: "\(child.name)，这是\(role.rawValue)专门为你录制的温暖声音礼物哦！",
            providerName: "mock"
        )
        voices.append(v)
        logs.insert(
            InteractionLogItem(id: "log_\(UUID().uuidString.prefix(6))", at: now, type: "voice", detail: "授权并克隆「\(v.name)」", mood: "家庭共建"),
            at: 0
        )
        return v
    }

    public func synthesizeVoice(id: String, text: String, style: String?) async throws -> SynthesizeResponse {
        SynthesizeResponse(audioUrl: nil, providerName: "mock")
    }

    public func setDefaultVoice(id: String) async throws -> VoiceProfile {
        guard let idx = voices.firstIndex(where: { $0.id == id }) else {
            throw StarWhisperError.serverError(code: "voice_not_found", message: "未找到对应声音")
        }
        for i in voices.indices {
            voices[i].isDefault = (i == idx)
        }
        return voices[idx]
    }

    public func deleteVoice(id: String) async throws {
        let readyCount = voices.filter { $0.status == .ready }.count
        guard let idx = voices.firstIndex(where: { $0.id == id }) else { return }
        if voices[idx].status == .ready && readyCount <= 1 {
            throw StarWhisperError.serverError(code: "cannot_delete_last_voice", message: "至少需要保留一个可用声音")
        }
        let wasDefault = voices[idx].isDefault
        let name = voices[idx].name
        voices.remove(at: idx)
        if wasDefault, !voices.isEmpty {
            voices[0].isDefault = true
        }
        logs.insert(
            InteractionLogItem(id: "log_\(UUID().uuidString.prefix(6))", at: Date(), type: "voice", detail: "已永久销毁「\(name)」声纹", mood: "隐私安全"),
            at: 0
        )
    }

    public func generateStory(hero: StoryHero, mood: StoryMood, voiceId: String) async throws -> StoryItem {
        if controls.isQuotaExhausted {
            throw StarWhisperError.dailyLimitReached("今天的星星要睡觉啦，每日陪伴时长已用完（睡前哄睡不受限制哦）。")
        }
        let voice = voices.first(where: { $0.id == voiceId }) ?? voices[0]
        let theme = Self.titleThemes[storyCounter % Self.titleThemes.count]
        storyCounter += 1

        var body = "在一个暖融融的傍晚，一只\(mood.rawValue)的\(hero.rawValue)坐在云朵秋千上。这时，\(voice.role)温柔的声音从星星里飘出来：「\(child.name)，你看，\(hero.rawValue)找到了一颗会发光的\(theme)呢！」"
        if controls.ageGroup != .twoToFour {
            body += "他们沿着银色的月光小路慢慢走，遇见了一只会提灯笼的萤火虫，把白天的欢笑都藏进了柔软的云朵里。"
        }
        if controls.ageGroup == .sixToEight {
            body += "每一颗星星里都装着一个关于勇气的秘密，\(hero.rawValue)把最亮的那一颗放进\(child.name)的枕头边，让温柔的星光整晚守护着你。"
        }
        body += "于是\(child.name)和\(hero.rawValue)盖好星星被子，慢慢进入了甜甜的梦乡。"

        let item = StoryItem(
            id: "st_\(UUID().uuidString.prefix(8))",
            title: "《\(mood.rawValue)的\(hero.rawValue)与\(theme)》",
            body: body,
            hero: hero.rawValue,
            mood: mood.rawValue,
            voiceId: voice.id,
            ageGroup: controls.ageGroup.rawValue,
            reviewStatus: controls.reviewNewStories ? .pending : .approved,
            audioUrl: nil,
            createdAt: Date(),
            isFavorite: false
        )
        stories.insert(item, at: 0)
        logs.insert(
            InteractionLogItem(id: "log_\(UUID().uuidString.prefix(6))", at: Date(), type: "story", detail: "生成故事\(item.title)", mood: mood.rawValue),
            at: 0
        )
        return item
    }

    public func fetchPendingStories() async throws -> [StoryItem] {
        stories.filter { $0.reviewStatus == .pending }
    }

    public func reviewStory(id: String, approve: Bool) async throws -> StoryItem {
        guard let idx = stories.firstIndex(where: { $0.id == id }) else {
            throw StarWhisperError.serverError(code: "story_not_found", message: "未找到故事")
        }
        stories[idx].reviewStatus = approve ? .approved : .rejected
        return stories[idx]
    }

    public func favoriteStory(id: String) async throws -> FavoriteResult {
        if let existing = favorites.first(where: { $0.kind == "story" && $0.refId == id }) {
            return FavoriteResult(favorite: existing, child: child)
        }
        let story = stories.first(where: { $0.id == id })
        let voice = voices.first(where: { $0.id == story?.voiceId }) ?? voices.first
        let fav = FavoriteItem(
            id: "fav_\(UUID().uuidString.prefix(6))",
            kind: "story",
            refId: id,
            title: story?.title ?? "晚安故事",
            voiceName: voice?.name ?? "妈妈的声音",
            createdAt: Date()
        )
        favorites.insert(fav, at: 0)
        child.starsCount += 1
        return FavoriteResult(favorite: fav, child: child)
    }

    public func sendChatTurn(text: String, context: String) async throws -> ChatTurnResponse {
        if context == "chat" && controls.isQuotaExhausted {
            throw StarWhisperError.dailyLimitReached("今天的星星要睡觉啦，每日陪伴时长已用完。")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if controls.filterScary && Self.scaryKeywords.contains(where: { trimmed.contains($0) }) {
            let reply = "这个话题有点太刺激啦，夜晚我们聊点暖暖的星星、云朵或小动物的故事好不好？"
            logs.insert(
                InteractionLogItem(id: "log_\(UUID().uuidString.prefix(6))", at: Date(), type: context == "goodnight" ? "bedtime" : "chat", detail: "安全过滤拦截敏感提问", mood: "安全守护"),
                at: 0
            )
            return ChatTurnResponse(reply: reply, mood: "安全守护", safe: false, child: child)
        }

        let role = voices.first(where: { $0.isDefault })?.role ?? "妈妈"
        let (reply, mood): (String, String)
        if let canned = Self.cannedAnswers[trimmed] {
            reply = canned.0
            mood = canned.1
        } else if context == "goodnight" {
            if trimmed.contains("抱抱") {
                reply = "给\(child.name)一个大大的云朵抱抱～\(role)的声音就像小夜灯一样一直陪在枕头边哦。"
                mood = "情绪安抚"
            } else if trimmed.contains("晚安") {
                reply = "晚安呀\(child.name)，闭上眼睛，我们听着轻轻的八音盒和雨声，一起去梦里玩吧。"
                mood = "情绪平稳"
            } else {
                reply = "听起来今天真美好呀！把这份开心收进星星罐子里，\(child.name)现在盖好被子，准备和月亮说晚安吧。"
                mood = "开心愉悦"
            }
        } else if trimmed.contains("怕黑") || trimmed.contains("害怕") {
            reply = "别怕呀\(child.name)，黑夜只是天空盖上了软软的深蓝色被子。有\(role)的声音和小星熊陪着你，房间里可安全啦。"
            mood = "情绪安抚"
        } else if trimmed.contains("为什么") || trimmed.contains("怎么") {
            reply = "\(child.name)这个问题真棒！大自然里藏着好多奇妙的小秘密，等明天我们一起探索，今晚先把它变成星星故事吧。"
            mood = "好奇探索"
        } else {
            reply = "\(child.name)说得真有趣！小星熊听得很认真哦，给你点亮一颗小星星！"
            mood = "积极互动"
        }

        if context == "chat" { child.starsCount += 1 }
        logs.insert(
            InteractionLogItem(id: "log_\(UUID().uuidString.prefix(6))", at: Date(), type: context == "goodnight" ? "bedtime" : "chat", detail: "提问：「\(trimmed)」", mood: mood),
            at: 0
        )
        return ChatTurnResponse(reply: reply, mood: mood, safe: true, child: child)
    }

    public func fetchFamilyStories() async throws -> [FamilyStoryItem] {
        familyStories
    }

    public func createFamilyStory(
        topic: String,
        voiceId: String,
        photoData: Data,
        voiceNoteData: Data?
    ) async throws -> FamilyStoryItem {
        if controls.isQuotaExhausted {
            throw StarWhisperError.dailyLimitReached("今天的星星要睡觉啦，每日陪伴时长已用完。")
        }
        let voice = voices.first(where: { $0.id == voiceId }) ?? voices[0]
        let cleanTitle = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? "秋日公园捡落叶的午后" : cleanTitle
        let item = FamilyStoryItem(
            id: "fs_\(UUID().uuidString.prefix(8))",
            title: finalTitle,
            summary: "\(voice.role)和\(child.name)一起珍藏的家庭回忆：\(finalTitle)。",
            content: "那天阳光暖暖的，\(voice.role)牵着\(child.name)的小手，一起经历了「\(finalTitle)」的奇妙时刻。我们把这张珍贵的照片和\(voice.role)的声音封存在晚安星语的绘本里，让温暖的回忆永远陪伴着你。",
            voiceId: voice.id,
            photoUrl: "",
            illustrationUrl: "",
            voiceNoteUrl: voiceNoteData != nil ? "local://voiceNote" : nil,
            createdAt: Date(),
            localAssetName: "nordic"
        )
        familyStories.insert(item, at: 0)
        logs.insert(
            InteractionLogItem(id: "log_\(UUID().uuidString.prefix(6))", at: Date(), type: "familyStory", detail: "生成家庭绘本《\(item.title)》", mood: "亲子记忆"),
            at: 0
        )
        return item
    }

    public func favoriteFamilyStory(id: String) async throws -> FavoriteResult {
        if let existing = favorites.first(where: { $0.kind == "familyStory" && $0.refId == id }) {
            return FavoriteResult(favorite: existing, child: child)
        }
        let fs = familyStories.first(where: { $0.id == id })
        let voice = voices.first(where: { $0.id == fs?.voiceId }) ?? voices.first
        let fav = FavoriteItem(
            id: "fav_\(UUID().uuidString.prefix(6))",
            kind: "familyStory",
            refId: id,
            title: fs?.title ?? "家庭绘本",
            voiceName: voice?.name ?? "妈妈的声音",
            createdAt: Date()
        )
        favorites.insert(fav, at: 0)
        child.starsCount += 1
        return FavoriteResult(favorite: fav, child: child)
    }

    public func updateControls(_ controls: ParentControls) async throws -> ParentControls {
        var next = controls
        next.usedTodayMin = self.controls.usedTodayMin
        self.controls = next
        return self.controls
    }

    public func reportUsage(minutes: Int, feature: String) async throws -> ParentControls {
        controls.usedTodayMin += minutes
        return controls
    }

    public func fetchLogs(type: String?) async throws -> [InteractionLogItem] {
        guard let type else { return logs }
        return logs.filter { $0.type == type }
    }

    public func appendLog(type: String, detail: String, mood: String) async throws -> InteractionLogItem {
        let item = InteractionLogItem(id: "log_\(UUID().uuidString.prefix(6))", at: Date(), type: type, detail: detail, mood: mood)
        logs.insert(item, at: 0)
        return item
    }
}
