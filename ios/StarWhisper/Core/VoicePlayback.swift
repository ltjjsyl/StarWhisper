import AVFoundation
import Foundation
import Observation

public enum VoiceURLResolver {
    public static func resolve(_ rawURL: String?, baseURLString: String) -> URL? {
        guard let raw = rawURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let absolute = URL(string: raw), absolute.scheme != nil {
            return absolute
        }
        guard let base = URL(string: baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        return URL(string: raw, relativeTo: base)?.absoluteURL
    }
}

@MainActor
public protocol VoicePlaybackProviding: AnyObject {
    var isSpeaking: Bool { get }
    func speak(text: String, role: String, audioURL: URL?, onFinish: (() -> Void)?)
    func stop()
}

/// Unified voice playback middleware:
/// - Plays remote/local synthesized audio via AVPlayer when `audioURL` is present.
/// - Falls back to on-device AVSpeechSynthesizer (`fallbackTTS`) when `audioURL` is nil.
/// - Swap or inject a custom on-device neural TTS implementation conforming to `VoicePlaybackProviding`
///   without modifying any SwiftUI view.
@Observable
@MainActor
public final class CompositeVoicePlayer: VoicePlaybackProviding {
    public private(set) var isSpeaking: Bool = false

    private let fallbackTTS: SpeechService
    private var avPlayer: AVPlayer?
    private var endObserver: NSObjectProtocol?
    private var onFinish: (() -> Void)?

    public init(fallbackTTS: SpeechService? = nil) {
        self.fallbackTTS = fallbackTTS ?? SpeechService()
    }

    public func speak(text: String, role: String = "妈妈", audioURL: URL? = nil, onFinish: (() -> Void)? = nil) {
        stop()
        guard let url = audioURL else {
            isSpeaking = true
            fallbackTTS.speak(text, role: role) { [weak self] in
                self?.isSpeaking = false
                onFinish?()
            }
            return
        }

        self.onFinish = onFinish
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        self.avPlayer = player
        self.isSpeaking = true

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isSpeaking = false
                let cb = self.onFinish
                self.onFinish = nil
                cb?()
            }
        }
        player.play()
    }

    public func stop() {
        onFinish = nil
        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
            endObserver = nil
        }
        avPlayer?.pause()
        avPlayer = nil
        fallbackTTS.stop()
        isSpeaking = false
    }
}
