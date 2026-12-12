import XCTest
@testable import StarWhisper

final class StarWhisperTests: XCTestCase {
    func testThemeSchedulerSwitchesToMoonlitAtBedtime() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

        var controls = ParentControls()
        controls.dayTheme = .plush
        controls.bedtimeStart = "20:30"
        controls.sleepLockTime = "21:30"
        controls.eyeProtection = true

        let afternoon = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 15, minute: 0))!
        XCTAssertEqual(ThemeScheduler.effectiveTheme(now: afternoon, controls: controls, inBedtimeView: false, calendar: cal), .plush)
        XCTAssertFalse(ThemeScheduler.isSleepLocked(now: afternoon, controls: controls, calendar: cal))

        let evening = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 20, minute: 45))!
        XCTAssertEqual(ThemeScheduler.effectiveTheme(now: evening, controls: controls, inBedtimeView: false, calendar: cal), .moonlit)
        XCTAssertFalse(ThemeScheduler.isSleepLocked(now: evening, controls: controls, calendar: cal))

        let lateNight = cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 21, minute: 45))!
        XCTAssertTrue(ThemeScheduler.isSleepLocked(now: lateNight, controls: controls, calendar: cal))
    }

    func testBedtimeStateMachineTransitionsAndLinearFade() {
        var sm = BedtimeStateMachine(maxGoodnightTurns: 2, timerMinutes: 15)
        XCTAssertEqual(sm.stage, .story)

        sm.storyDidFinish()
        XCTAssertEqual(sm.stage, .goodnight)

        sm.recordGoodnightTurn(isGoodbye: false)
        XCTAssertEqual(sm.stage, .goodnight)
        sm.recordGoodnightTurn(isGoodbye: false)
        XCTAssertEqual(sm.stage, .lullaby)

        XCTAssertEqual(sm.tickLullaby(remainingSeconds: 600), 1.0, accuracy: 0.001)
        XCTAssertEqual(sm.stage, .lullaby)

        XCTAssertEqual(sm.tickLullaby(remainingSeconds: 90), 0.5, accuracy: 0.001)
        XCTAssertEqual(sm.stage, .fading)

        XCTAssertEqual(sm.tickLullaby(remainingSeconds: 0), 0.0, accuracy: 0.001)
        XCTAssertEqual(sm.stage, .ended)
    }

    func testParentGateQuestionContainsAnswer() {
        for _ in 0..<20 {
            let q = ParentGateQuestion.random()
            XCTAssertEqual(q.options.count, 3)
            XCTAssertTrue(q.options.contains(q.answer))
        }
    }

    func testMockServiceStoryQuotaAndReview() async throws {
        let svc = MockStarWhisperService()
        let snap = try await svc.bootstrap(childName: nil, childAge: nil)
        XCTAssertEqual(snap.voices.count, 3)

        var ctl = snap.controls
        ctl.reviewNewStories = true
        _ = try await svc.updateControls(ctl)

        let pending = try await svc.generateStory(hero: .dinosaur, mood: .sleepy, voiceId: snap.voices[0].id)
        XCTAssertEqual(pending.reviewStatus, .pending)

        let approved = try await svc.reviewStory(id: pending.id, approve: true)
        XCTAssertEqual(approved.reviewStatus, .approved)

        // Exhaust quota: story fails, goodnight chat still succeeds
        ctl.dailyLimitMin = 15
        _ = try await svc.updateControls(ctl)
        _ = try await svc.reportUsage(minutes: 15, feature: "story")

        do {
            _ = try await svc.generateStory(hero: .rabbit, mood: .happy, voiceId: snap.voices[0].id)
            XCTFail("Expected dailyLimitReached error")
        } catch StarWhisperError.dailyLimitReached {
            // expected
        }

        let gn = try await svc.sendChatTurn(text: "晚安啦", context: "goodnight")
        XCTAssertTrue(gn.safe)
    }

    func testContractJSONDecodingRoundTrip() throws {
        let json = """
        {
          "id": "ch_1234567890ab",
          "name": "小橙子",
          "age": 4,
          "starsCount": 20
        }
        """
        let decoded = try JSONDecoder().decode(ChildProfile.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.name, "小橙子")
        XCTAssertEqual(decoded.starsCount, 20)
    }

    func testVoiceURLResolverHandlesRelativeAbsoluteAndNil() {
        XCTAssertNil(VoiceURLResolver.resolve(nil, baseURLString: "http://localhost:8000"))
        XCTAssertNil(VoiceURLResolver.resolve("   ", baseURLString: "http://localhost:8000"))

        let rel = VoiceURLResolver.resolve("/api/v1/media/tts/abc.wav", baseURLString: "http://localhost:8000")
        XCTAssertEqual(rel?.absoluteString, "http://localhost:8000/api/v1/media/tts/abc.wav")

        let abs = VoiceURLResolver.resolve("https://cdn.example.com/voice.mp3", baseURLString: "http://localhost:8000")
        XCTAssertEqual(abs?.absoluteString, "https://cdn.example.com/voice.mp3")
    }

    func testMockServiceSynthesizeReturnsNilForTTSFallback() async throws {
        let svc = MockStarWhisperService()
        let snap = try await svc.bootstrap(childName: nil, childAge: nil)
        let synth = try await svc.synthesizeVoice(id: snap.voices[0].id, text: "宝贝晚安", style: "温柔哄睡")
        XCTAssertEqual(synth.providerName, "mock")
        XCTAssertNil(synth.audioUrl)
    }
}
