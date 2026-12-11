import AVFoundation
import Foundation

@MainActor
public final class VoiceRecorderService: ObservableObject {
    @Published public private(set) var isRecording: Bool = false
    @Published public private(set) var lastDuration: TimeInterval = 0
    @Published public private(set) var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var currentURL: URL?

    public func startRecording() {
        errorMessage = nil
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("sw_rec_\(UUID().uuidString).wav")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatLinearPCM),
                AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false
            ]
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.isMeteringEnabled = true
            rec.record()
            recorder = rec
            currentURL = url
            isRecording = true
        } catch {
            errorMessage = "录音启动失败：\(error.localizedDescription)"
            isRecording = false
        }
    }

    public func stopRecording() -> Data? {
        guard let rec = recorder else { return nil }
        lastDuration = rec.currentTime
        rec.stop()
        recorder = nil
        isRecording = false
        guard let url = currentURL, let data = try? Data(contentsOf: url) else {
            return nil
        }
        return data
    }
}
