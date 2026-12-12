import Foundation
import Observation
import SwiftUI

public enum DeviceMode: Equatable {
    case child
    case parent
}

public enum ChildRoute: Hashable {
    case bedtime
    case story
    case chat
    case family
    case memories
}

@Observable
@MainActor
public final class AppStore {
    public var mode: DeviceMode = .child
    public var childPath: [ChildRoute] = []
    public var showParentGate: Bool = false

    // Shared synced state
    public var child: ChildProfile = ChildProfile(id: "ch_local", name: "小橙子", age: 4, starsCount: 18)
    public var voices: [VoiceProfile] = []
    public var activeVoiceId: String = ""
    public var controls: ParentControls = ParentControls()
    public var familyStories: [FamilyStoryItem] = []
    public var favorites: [FavoriteItem] = []
    public var pendingStories: [StoryItem] = []
    public var logs: [InteractionLogItem] = []

    // Active bedtime story
    public var currentBedtimeStoryTitle: String = "《月亮邮差的小恐龙》"
    public var currentBedtimeStoryBody: String = "夜晚降临啦，小恐龙盖好星星被子。妈妈的声音像暖暖的月光一样轻轻说：小橙子，闭上眼睛，我们一起坐上云朵小船去梦乡吧……"

    // Chat state
    public var chatMessages: [ChatMessage] = [
        ChatMessage(isFromChild: false, text: "嗨小橙子！我是你的好朋友，今天想聊点什么呀？按住下面的大圆球跟我说话吧～")
    ]

    // Developer / Offline Mock settings
    public var useOfflineMock: Bool {
        didSet {
            UserDefaults.standard.set(useOfflineMock, forKey: "sw_use_offline_mock")
            rebuildService()
            Task { await bootstrap() }
        }
    }
    public var serverURLString: String {
        didSet {
            UserDefaults.standard.set(serverURLString, forKey: "sw_server_url")
            if !useOfflineMock {
                rebuildService()
            }
        }
    }

    public var now: Date = Date()
    public var toastMessage: String?
    public var isLoading: Bool = false

    public let audioEngine = SleepAudioEngine()
    public let speechService = SpeechService()
    public let voicePlayer: CompositeVoicePlayer
    public let screenDimmer = ScreenDimmer()
    public let liveActivity = LiveActivityManager()

    private let deviceId: String
    private var service: any StarWhisperService
    private var clockTask: Task<Void, Never>?

    public init() {
        let speech = SpeechService()
        self.voicePlayer = CompositeVoicePlayer(fallbackTTS: speech)
        if let saved = UserDefaults.standard.string(forKey: "sw_device_id") {
            self.deviceId = saved
        } else {
            let created = UUID().uuidString
            UserDefaults.standard.set(created, forKey: "sw_device_id")
            self.deviceId = created
        }

        let hasMockPref = UserDefaults.standard.object(forKey: "sw_use_offline_mock") != nil
        self.useOfflineMock = hasMockPref ? UserDefaults.standard.bool(forKey: "sw_use_offline_mock") : true
        self.serverURLString = UserDefaults.standard.string(forKey: "sw_server_url") ?? "http://localhost:8000"
        self.service = MockStarWhisperService()
        rebuildService()
        startClock()
    }

    public var activeVoice: VoiceProfile {
        voices.first(where: { $0.id == activeVoiceId })
            ?? voices.first(where: { $0.isDefault })
            ?? voices.first
            ?? VoiceProfile(
                id: "v_fallback",
                name: "妈妈的声音",
                role: "妈妈",
                style: "温柔哄睡",
                emoji: "👩",
                status: .ready,
                isDefault: true,
                createdAt: Date(),
                consentAt: Date(),
                sampleText: "宝贝晚安。"
            )
    }

    public var isInBedtimeView: Bool {
        childPath.last == .bedtime
    }

    public var effectiveThemeId: AppThemeId {
        ThemeScheduler.effectiveTheme(now: now, controls: controls, inBedtimeView: isInBedtimeView)
    }

    public var theme: ThemeTokens {
        ThemeTokens.tokens(for: effectiveThemeId)
    }

    public var isSleepLocked: Bool {
        ThemeScheduler.isSleepLocked(now: now, controls: controls)
    }

    private func rebuildService() {
        if useOfflineMock {
            service = MockStarWhisperService()
        } else if let remote = try? RemoteStarWhisperService(baseURLString: serverURLString, deviceId: deviceId) {
            service = remote
        } else {
            service = MockStarWhisperService()
            showToast("服务器地址无效，已回退离线模式")
        }
    }

    private func startClock() {
        clockTask?.cancel()
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                self?.now = Date()
            }
        }
    }

    public func showToast(_ message: String) {
        toastMessage = message
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }

    public func bootstrap() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let snap = try await service.bootstrap(childName: nil, childAge: nil)
            child = snap.child
            voices = snap.voices
            activeVoiceId = snap.voices.first(where: { $0.isDefault })?.id ?? snap.voices.first?.id ?? ""
            controls = snap.controls
            familyStories = snap.familyStories
            favorites = snap.favorites
            logs = snap.logs
            pendingStories = (try? await service.fetchPendingStories()) ?? []
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func cycleActiveVoice() {
        guard !voices.isEmpty else { return }
        if let idx = voices.firstIndex(where: { $0.id == activeVoiceId }) {
            let next = voices[(idx + 1) % voices.count]
            activeVoiceId = next.id
            showToast("已切换：\(next.name)")
        } else {
            activeVoiceId = voices[0].id
        }
    }

    public func selectVoice(id: String) {
        activeVoiceId = id
    }

    // MARK: - Story Builder

    public func generateStory(hero: StoryHero, mood: StoryMood) async -> StoryItem? {
        do {
            let story = try await service.generateStory(hero: hero, mood: mood, voiceId: activeVoice.id)
            if story.reviewStatus == .pending {
                pendingStories.insert(story, at: 0)
            }
            logs = (try? await service.fetchLogs(type: nil)) ?? logs
            return story
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func reviewStory(id: String, approve: Bool) async {
        do {
            _ = try await service.reviewStory(id: id, approve: approve)
            pendingStories.removeAll { $0.id == id }
            logs = (try? await service.fetchLogs(type: nil)) ?? logs
            showToast(approve ? "已通过该故事" : "已驳回该故事")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func favoriteStory(id: String) async {
        do {
            let res = try await service.favoriteStory(id: id)
            child = res.child
            if !favorites.contains(where: { $0.id == res.favorite.id }) {
                favorites.insert(res.favorite, at: 0)
            }
            Haptics.success()
            showToast("已收藏到成长宝盒 (+1 星星 ⭐)")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func setBedtimeStory(title: String, body: String) {
        currentBedtimeStoryTitle = title
        currentBedtimeStoryBody = body
        childPath = [.bedtime]
    }

    // MARK: - Chat

    public func sendChat(text: String, context: String = "chat") async -> ChatTurnResponse? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if context == "chat" {
            chatMessages.append(ChatMessage(isFromChild: true, text: trimmed))
        }
        do {
            let res = try await service.sendChatTurn(text: trimmed, context: context)
            child = res.child
            if context == "chat" {
                chatMessages.append(ChatMessage(isFromChild: false, text: res.reply))
            }
            logs = (try? await service.fetchLogs(type: nil)) ?? logs
            speechService.speak(res.reply, role: activeVoice.role)
            return res
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    // MARK: - Voice Studio

    public func requestConsentPhrase() async -> ConsentPhraseResponse? {
        do {
            return try await service.requestConsentPhrase()
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func createVoice(
        role: VoiceRole,
        style: String,
        phraseId: String,
        consentAudio: Data,
        sampleAudios: [Data],
        sampleTexts: [String]
    ) async -> Bool {
        do {
            let created = try await service.createVoice(
                role: role,
                style: style,
                phraseId: phraseId,
                consentAudio: consentAudio,
                sampleAudios: sampleAudios,
                sampleTexts: sampleTexts
            )
            voices.append(created)
            activeVoiceId = created.id
            logs = (try? await service.fetchLogs(type: nil)) ?? logs
            Haptics.success()
            showToast("「\(created.name)」克隆成功，已同步至儿童端！")
            return true
        } catch {
            showToast(error.localizedDescription)
            return false
        }
    }

    public func playAudioOrTTS(
        text: String,
        role: String,
        rawAudioURL: String?,
        onFinish: (() -> Void)? = nil
    ) {
        let resolved = VoiceURLResolver.resolve(rawAudioURL, baseURLString: serverURLString)
        voicePlayer.speak(text: text, role: role, audioURL: resolved, onFinish: onFinish)
    }

    public func previewVoice(_ voice: VoiceProfile) async {
        let resp = try? await service.synthesizeVoice(id: voice.id, text: voice.sampleText, style: voice.style)
        playAudioOrTTS(text: voice.sampleText, role: voice.role, rawAudioURL: resp?.audioUrl)
    }

    public func setDefaultVoice(id: String) async {
        do {
            _ = try await service.setDefaultVoice(id: id)
            voices = (try? await service.fetchVoices()) ?? voices
            activeVoiceId = id
            showToast("已设为默认讲述声音")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func deleteVoice(id: String) async {
        do {
            try await service.deleteVoice(id: id)
            voices.removeAll { $0.id == id }
            if activeVoiceId == id, let first = voices.first {
                activeVoiceId = first.id
            }
            logs = (try? await service.fetchLogs(type: nil)) ?? logs
            showToast("已永久销毁声纹数据")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Family Stories

    public func createFamilyStory(topic: String, photoData: Data, voiceNoteData: Data?) async -> Bool {
        do {
            let created = try await service.createFamilyStory(
                topic: topic,
                voiceId: activeVoice.id,
                photoData: photoData,
                voiceNoteData: voiceNoteData
            )
            familyStories.insert(created, at: 0)
            logs = (try? await service.fetchLogs(type: nil)) ?? logs
            Haptics.success()
            showToast("家庭绘本已同步到儿童端书架！")
            return true
        } catch {
            showToast(error.localizedDescription)
            return false
        }
    }

    public func favoriteFamilyStory(id: String) async {
        do {
            let res = try await service.favoriteFamilyStory(id: id)
            child = res.child
            if !favorites.contains(where: { $0.id == res.favorite.id }) {
                favorites.insert(res.favorite, at: 0)
            }
            showToast("已收藏家庭绘本 (+1 星星 ⭐)")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Controls & Usage

    public func saveControls(_ updated: ParentControls) async {
        controls = updated
        do {
            controls = try await service.updateControls(updated)
            logs = (try? await service.fetchLogs(type: nil)) ?? logs
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func recordUsage(minutes: Int, feature: String) async {
        guard minutes > 0 else { return }
        do {
            controls = try await service.reportUsage(minutes: minutes, feature: feature)
        } catch {
            // Best-effort usage reporting
        }
    }

    public func logBedtimeEvent(_ detail: String) async {
        if let log = try? await service.appendLog(type: "bedtime", detail: detail, mood: "情绪平稳") {
            logs.insert(log, at: 0)
        }
    }
}
