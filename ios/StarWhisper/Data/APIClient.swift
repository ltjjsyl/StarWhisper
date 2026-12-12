import Foundation

public final class RemoteStarWhisperService: StarWhisperService, @unchecked Sendable {
    private let baseURL: URL
    private let deviceId: String
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    public init(baseURLString: String, deviceId: String, session: URLSession = .shared) throws {
        guard let url = URL(string: baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw StarWhisperError.invalidURL
        }
        self.baseURL = url
        self.deviceId = deviceId
        self.session = session

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            let fmtWithFrac = ISO8601DateFormatter()
            fmtWithFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = fmtWithFrac.date(from: str) { return d }
            let fmt = ISO8601DateFormatter()
            fmt.formatOptions = [.withInternetDateTime]
            if let d = fmt.date(from: str) { return d }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(str)")
        }
        self.decoder = dec

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc
    }

    private func makeRequest(path: String, method: String = "GET") -> URLRequest {
        let clean = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let url = baseURL.appendingPathComponent("api/v1").appendingPathComponent(clean)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
        return req
    }

    private func send<T: Decodable>(_ req: URLRequest) async throws -> T {
        let (data, resp) = try await session.data(for: req)
        try validate(response: resp, data: data)
        return try decoder.decode(T.self, from: data)
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw StarWhisperError.network("无效的服务器响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            if let payload = try? decoder.decode(APIErrorPayload.self, from: data) {
                if http.statusCode == 429 || payload.error.code == "daily_limit_reached" {
                    throw StarWhisperError.dailyLimitReached(payload.error.message)
                }
                throw StarWhisperError.serverError(code: payload.error.code, message: payload.error.message)
            }
            throw StarWhisperError.network("请求失败（HTTP \(http.statusCode)）")
        }
    }

    private func pollJob(id: String) async throws -> JobResponse {
        for _ in 0..<30 {
            let req = makeRequest(path: "jobs/\(id)")
            let job: JobResponse = try await send(req)
            if job.status == .succeeded {
                return job
            }
            if job.status == .failed {
                throw StarWhisperError.serverError(code: "job_failed", message: job.error ?? "任务处理失败")
            }
            try await Task.sleep(nanoseconds: 400_000_000)
        }
        throw StarWhisperError.network("任务处理超时，请稍后重试")
    }

    public func bootstrap(childName: String?, childAge: Int?) async throws -> AppSnapshot {
        struct Body: Encodable { let childName: String?; let childAge: Int? }
        var req = makeRequest(path: "bootstrap", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(childName: childName, childAge: childAge))
        return try await send(req)
    }

    public func updateChild(name: String?, age: Int?) async throws -> ChildProfile {
        struct Body: Encodable { let name: String?; let age: Int? }
        var req = makeRequest(path: "child", method: "PATCH")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(name: name, age: age))
        return try await send(req)
    }

    public func fetchVoices() async throws -> [VoiceProfile] {
        try await send(makeRequest(path: "voices"))
    }

    public func requestConsentPhrase() async throws -> ConsentPhraseResponse {
        try await send(makeRequest(path: "voices/consent-phrase", method: "POST"))
    }

    public func createVoice(
        role: VoiceRole,
        style: String,
        phraseId: String,
        consentAudio: Data,
        sampleAudios: [Data],
        sampleTexts: [String]
    ) async throws -> VoiceProfile {
        let boundary = "Boundary-\(UUID().uuidString)"
        var req = makeRequest(path: "voices", method: "POST")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.appendFormField(name: "role", value: role.rawValue, boundary: boundary)
        body.appendFormField(name: "style", value: style, boundary: boundary)
        body.appendFormField(name: "phraseId", value: phraseId, boundary: boundary)
        body.appendFormField(name: "consentAgreed", value: "true", boundary: boundary)
        if let textsData = try? encoder.encode(sampleTexts),
           let textsJSON = String(data: textsData, encoding: .utf8) {
            body.appendFormField(name: "sampleTexts", value: textsJSON, boundary: boundary)
        }
        body.appendFileField(
            name: "consentAudio",
            filename: "consent.wav",
            mimeType: "audio/wav",
            data: consentAudio,
            boundary: boundary
        )
        for (idx, sample) in sampleAudios.enumerated() {
            body.appendFileField(
                name: "samples",
                filename: "sample_\(idx + 1).wav",
                mimeType: "audio/wav",
                data: sample,
                boundary: boundary
            )
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        req.httpBody = body

        let job: JobResponse = try await send(req)
        let done = try await pollJob(id: job.id)
        let voices = try await fetchVoices()
        if let id = done.resultId, let found = voices.first(where: { $0.id == id }) {
            return found
        }
        guard let last = voices.last else {
            throw StarWhisperError.network("未获取到新声音")
        }
        return last
    }

    public func synthesizeVoice(id: String, text: String, style: String?) async throws -> SynthesizeResponse {
        struct Body: Encodable { let text: String; let style: String? }
        var req = makeRequest(path: "voices/\(id)/synthesize", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(text: text, style: style))
        return try await send(req)
    }

    public func setDefaultVoice(id: String) async throws -> VoiceProfile {
        struct Body: Encodable { let isDefault: Bool }
        var req = makeRequest(path: "voices/\(id)", method: "PATCH")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(isDefault: true))
        return try await send(req)
    }

    public func deleteVoice(id: String) async throws {
        let req = makeRequest(path: "voices/\(id)", method: "DELETE")
        let (data, resp) = try await session.data(for: req)
        try validate(response: resp, data: data)
    }

    public func generateStory(hero: StoryHero, mood: StoryMood, voiceId: String) async throws -> StoryItem {
        struct Body: Encodable { let hero: String; let mood: String; let voiceId: String }
        var req = makeRequest(path: "stories/generate", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(hero: hero.rawValue, mood: mood.rawValue, voiceId: voiceId))
        return try await send(req)
    }

    public func fetchPendingStories() async throws -> [StoryItem] {
        var comps = URLComponents(
            url: baseURL.appendingPathComponent("api/v1/stories"),
            resolvingAgainstBaseURL: false
        )
        comps?.queryItems = [URLQueryItem(name: "reviewStatus", value: "pending")]
        guard let url = comps?.url else { throw StarWhisperError.invalidURL }
        var req = URLRequest(url: url)
        req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
        return try await send(req)
    }

    public func reviewStory(id: String, approve: Bool) async throws -> StoryItem {
        struct Body: Encodable { let approve: Bool }
        var req = makeRequest(path: "stories/\(id)/review", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(approve: approve))
        return try await send(req)
    }

    public func favoriteStory(id: String) async throws -> FavoriteResult {
        try await send(makeRequest(path: "stories/\(id)/favorite", method: "POST"))
    }

    public func sendChatTurn(text: String, context: String) async throws -> ChatTurnResponse {
        struct Body: Encodable { let text: String; let context: String }
        var req = makeRequest(path: "chat/turn", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(text: text, context: context))
        return try await send(req)
    }

    public func fetchFamilyStories() async throws -> [FamilyStoryItem] {
        try await send(makeRequest(path: "family-stories"))
    }

    public func createFamilyStory(
        topic: String,
        voiceId: String,
        photoData: Data,
        voiceNoteData: Data?
    ) async throws -> FamilyStoryItem {
        let boundary = "Boundary-\(UUID().uuidString)"
        var req = makeRequest(path: "family-stories", method: "POST")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.appendFormField(name: "topic", value: topic, boundary: boundary)
        body.appendFormField(name: "voiceId", value: voiceId, boundary: boundary)
        body.appendFileField(
            name: "photo",
            filename: "photo.jpg",
            mimeType: "image/jpeg",
            data: photoData,
            boundary: boundary
        )
        if let vn = voiceNoteData {
            body.appendFileField(
                name: "voiceNote",
                filename: "note.m4a",
                mimeType: "audio/mp4",
                data: vn,
                boundary: boundary
            )
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        req.httpBody = body

        let job: JobResponse = try await send(req)
        let done = try await pollJob(id: job.id)
        let all = try await fetchFamilyStories()
        if let id = done.resultId, let found = all.first(where: { $0.id == id }) {
            return found
        }
        guard let first = all.first else {
            throw StarWhisperError.network("未获取到新家庭绘本")
        }
        return first
    }

    public func favoriteFamilyStory(id: String) async throws -> FavoriteResult {
        try await send(makeRequest(path: "family-stories/\(id)/favorite", method: "POST"))
    }

    public func updateControls(_ controls: ParentControls) async throws -> ParentControls {
        struct Body: Encodable {
            let dailyLimitMin: Int
            let bedtimeStart: String
            let sleepLockTime: String
            let ageGroup: AgeGroup
            let eyeProtection: Bool
            let filterScary: Bool
            let reviewNewStories: Bool
            let dayTheme: AppThemeId
        }
        var req = makeRequest(path: "controls", method: "PUT")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(
            Body(
                dailyLimitMin: controls.dailyLimitMin,
                bedtimeStart: controls.bedtimeStart,
                sleepLockTime: controls.sleepLockTime,
                ageGroup: controls.ageGroup,
                eyeProtection: controls.eyeProtection,
                filterScary: controls.filterScary,
                reviewNewStories: controls.reviewNewStories,
                dayTheme: controls.dayTheme
            )
        )
        return try await send(req)
    }

    public func reportUsage(minutes: Int, feature: String) async throws -> ParentControls {
        struct Body: Encodable { let minutes: Int; let feature: String }
        var req = makeRequest(path: "usage", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(minutes: minutes, feature: feature))
        return try await send(req)
    }

    public func fetchLogs(type: String?) async throws -> [InteractionLogItem] {
        var comps = URLComponents(
            url: baseURL.appendingPathComponent("api/v1/logs"),
            resolvingAgainstBaseURL: false
        )
        if let type {
            comps?.queryItems = [URLQueryItem(name: "type", value: type)]
        }
        guard let url = comps?.url else { throw StarWhisperError.invalidURL }
        var req = URLRequest(url: url)
        req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
        return try await send(req)
    }

    public func appendLog(type: String, detail: String, mood: String) async throws -> InteractionLogItem {
        struct Body: Encodable { let type: String; let detail: String; let mood: String }
        var req = makeRequest(path: "logs", method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(Body(type: type, detail: detail, mood: mood))
        return try await send(req)
    }
}

private extension Data {
    mutating func appendFormField(name: String, value: String, boundary: String) {
        append(Data("--\(boundary)\r\n".utf8))
        append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
        append(Data("\(value)\r\n".utf8))
    }

    mutating func appendFileField(
        name: String,
        filename: String,
        mimeType: String,
        data: Data,
        boundary: String
    ) {
        append(Data("--\(boundary)\r\n".utf8))
        append(Data("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n".utf8))
        append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        append(data)
        append(Data("\r\n".utf8))
    }
}
