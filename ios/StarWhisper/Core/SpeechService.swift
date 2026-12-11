import AVFoundation
import Foundation
import Observation

@Observable
@MainActor
public final class SpeechService {
    public private(set) var isSpeaking: Bool = false
    private let synthesizer = AVSpeechSynthesizer()
    private let delegateBridge = DelegateBridge()
    private var onFinish: (() -> Void)?

    public init() {
        delegateBridge.onDidFinish = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.isSpeaking = false
                let cb = self.onFinish
                self.onFinish = nil
                cb?()
            }
        }
        synthesizer.delegate = delegateBridge
    }

    /// Speaks Chinese text using on-device TTS with pitch/rate variations to simulate cloned family voices in Phase 1.
    public func speak(_ text: String, role: String = "妈妈", onFinish: (() -> Void)? = nil) {
        stop()
        self.onFinish = onFinish
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        switch role {
        case "爸爸", "爷爷", "外公":
            utterance.pitchMultiplier = 0.85
            utterance.rate = 0.44
        case "奶奶", "外婆":
            utterance.pitchMultiplier = 0.95
            utterance.rate = 0.42
        default:
            utterance.pitchMultiplier = 1.08
            utterance.rate = 0.45
        }
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        onFinish = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    private final class DelegateBridge: NSObject, AVSpeechSynthesizerDelegate {
        var onDidFinish: (() -> Void)?

        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            onDidFinish?()
        }
    }
}
