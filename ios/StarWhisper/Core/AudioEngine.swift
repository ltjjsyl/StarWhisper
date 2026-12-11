import AVFoundation
import Foundation
import MediaPlayer
import Observation

@Observable
@MainActor
public final class SleepAudioEngine {
    public private(set) var isPlaying: Bool = false
    public var lullabyEnabled: Bool = true { didSet { updateMixerVolumes() } }
    public var rainEnabled: Bool = true { didSet { updateMixerVolumes() } }
    public var windEnabled: Bool = false { didSet { updateMixerVolumes() } }
    public var lullabyVolume: Float = 0.65 { didSet { updateMixerVolumes() } }
    public var rainVolume: Float = 0.40 { didSet { updateMixerVolumes() } }
    public var windVolume: Float = 0.30 { didSet { updateMixerVolumes() } }
    public var masterFade: Float = 1.0 { didSet { updateMixerVolumes() } }

    private let engine = AVAudioEngine()
    private let lullabyMixer = AVAudioMixerNode()
    private let rainMixer = AVAudioMixerNode()
    private let windMixer = AVAudioMixerNode()
    private var isConfigured = false

    // Shared audio-render state (accessed on audio render thread)
    private final class RenderState: @unchecked Sendable {
        var rainFilter: Float = 0
        var windFilter: Float = 0
        var sampleIndex: UInt64 = 0
        var notePhase: Double = 0
        var noteTime: Double = 0
        var noteIndex: Int = 0
        let melody: [Double] = [
            523.25, 659.25, 783.99, 659.25, 587.33, 659.25,
            523.25, 392.00, 440.00, 523.25, 587.33, 523.25
        ]
    }
    private let renderState = RenderState()

    public init() {
        setupRemoteCommands()
    }

    private func configureIfNeeded() {
        guard !isConfigured else { return }
        let sampleRate = 44100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }

        let state = renderState
        let rainNode = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let white = Float.random(in: -1...1)
                state.rainFilter = state.rainFilter * 0.88 + white * 0.12
                let sample = state.rainFilter * 0.35
                for buf in abl {
                    if let ptr = buf.mData?.assumingMemoryBound(to: Float.self) {
                        ptr[frame] = sample
                    }
                }
            }
            return noErr
        }

        let windNode = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let white = Float.random(in: -1...1)
                state.windFilter = state.windFilter * 0.96 + white * 0.04
                let sample = state.windFilter * 0.45
                for buf in abl {
                    if let ptr = buf.mData?.assumingMemoryBound(to: Float.self) {
                        ptr[frame] = sample
                    }
                }
            }
            return noErr
        }

        let lullabyNode = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let dt = 1.0 / sampleRate
            let noteDuration = 1.15
            for frame in 0..<Int(frameCount) {
                let freq = state.melody[state.noteIndex % state.melody.count]
                let env = exp(-state.noteTime * 3.2) * min(1.0, state.noteTime * 40.0)
                let sample = Float(sin(2.0 * .pi * state.notePhase) * env * 0.25)
                state.notePhase += freq * dt
                state.noteTime += dt
                if state.noteTime >= noteDuration {
                    state.noteTime = 0
                    state.notePhase = 0
                    state.noteIndex = (state.noteIndex + 1) % state.melody.count
                }
                for buf in abl {
                    if let ptr = buf.mData?.assumingMemoryBound(to: Float.self) {
                        ptr[frame] = sample
                    }
                }
            }
            return noErr
        }

        engine.attach(rainNode)
        engine.attach(windNode)
        engine.attach(lullabyNode)
        engine.attach(rainMixer)
        engine.attach(windMixer)
        engine.attach(lullabyMixer)

        engine.connect(rainNode, to: rainMixer, format: format)
        engine.connect(windNode, to: windMixer, format: format)
        engine.connect(lullabyNode, to: lullabyMixer, format: format)

        engine.connect(rainMixer, to: engine.mainMixerNode, format: format)
        engine.connect(windMixer, to: engine.mainMixerNode, format: format)
        engine.connect(lullabyMixer, to: engine.mainMixerNode, format: format)

        updateMixerVolumes()
        isConfigured = true
    }

    public func start(title: String = "晚安星语 · 睡前哄睡", voiceName: String = "妈妈的声音") {
        configureIfNeeded()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if !engine.isRunning {
                try engine.start()
            }
            isPlaying = true
            updateMixerVolumes()
            updateNowPlaying(title: title, artist: voiceName, isPlaying: true)
        } catch {
            isPlaying = false
        }
    }

    public func stop() {
        if engine.isRunning {
            engine.pause()
        }
        isPlaying = false
        updateNowPlaying(title: "晚安星语 · 睡前哄睡", artist: "已暂停", isPlaying: false)
    }

    public func toggle(title: String = "晚安星语 · 睡前哄睡", voiceName: String = "妈妈的声音") {
        if isPlaying {
            stop()
        } else {
            start(title: title, voiceName: voiceName)
        }
    }

    private func updateMixerVolumes() {
        let m = max(0, min(1, masterFade))
        lullabyMixer.outputVolume = (lullabyEnabled ? lullabyVolume : 0) * m
        rainMixer.outputVolume = (rainEnabled ? rainVolume : 0) * m
        windMixer.outputVolume = (windEnabled ? windVolume : 0) * m
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.start() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.stop() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }
    }

    private func updateNowPlaying(title: String, artist: String, isPlaying: Bool) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
    }
}
