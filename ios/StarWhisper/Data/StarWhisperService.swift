import Foundation

public protocol StarWhisperService: Sendable {
    func bootstrap(childName: String?, childAge: Int?) async throws -> AppSnapshot
    func updateChild(name: String?, age: Int?) async throws -> ChildProfile
    func fetchVoices() async throws -> [VoiceProfile]
    func requestConsentPhrase() async throws -> ConsentPhraseResponse
    func createVoice(
        role: VoiceRole,
        style: String,
        phraseId: String,
        consentAudio: Data,
        sampleAudios: [Data],
        sampleTexts: [String]
    ) async throws -> VoiceProfile
    func synthesizeVoice(id: String, text: String, style: String?) async throws -> SynthesizeResponse
    func setDefaultVoice(id: String) async throws -> VoiceProfile
    func deleteVoice(id: String) async throws
    func generateStory(hero: StoryHero, mood: StoryMood, voiceId: String) async throws -> StoryItem
    func fetchPendingStories() async throws -> [StoryItem]
    func reviewStory(id: String, approve: Bool) async throws -> StoryItem
    func favoriteStory(id: String) async throws -> FavoriteResult
    func sendChatTurn(text: String, context: String) async throws -> ChatTurnResponse
    func fetchFamilyStories() async throws -> [FamilyStoryItem]
    func createFamilyStory(
        topic: String,
        voiceId: String,
        photoData: Data,
        voiceNoteData: Data?
    ) async throws -> FamilyStoryItem
    func favoriteFamilyStory(id: String) async throws -> FavoriteResult
    func updateControls(_ controls: ParentControls) async throws -> ParentControls
    func reportUsage(minutes: Int, feature: String) async throws -> ParentControls
    func fetchLogs(type: String?) async throws -> [InteractionLogItem]
    func appendLog(type: String, detail: String, mood: String) async throws -> InteractionLogItem
}
