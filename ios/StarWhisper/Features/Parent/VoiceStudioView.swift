import SwiftUI

public struct VoiceStudioView: View {
    @Environment(AppStore.self) private var store

    @State private var showCloneSheet = false
    @State private var voiceToDelete: VoiceProfile?

    public init() {}

    public var body: some View {
        List {
            Section {
                ForEach(store.voices) { voice in
                    HStack(spacing: 12) {
                        Text(voice.emoji)
                            .font(.title2)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(voice.name).font(.subheadline.weight(.bold))
                                Text("· \(voice.style)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text("已授权 · 声纹加密")
                                .font(.caption2)
                                .foregroundStyle(.green)
                        }
                        Spacer()
                        Button("试听") {
                            Task { await store.previewVoice(voice) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button(voice.isDefault ? "默认" : "设为默认") {
                            Task { await store.setDefaultVoice(id: voice.id) }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(voice.isDefault)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            voiceToDelete = voice
                        } label: {
                            Label("销毁声纹", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text("已授权家庭声音库")
            } footer: {
                Text("声纹仅用于家庭内部儿童陪伴，左滑任意声音可一键永久销毁声纹与样本。")
            }

            Section {
                Button {
                    showCloneSheet = true
                } label: {
                    Label("录制并克隆新的家庭声音", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .navigationTitle("声音工坊")
        .sheet(isPresented: $showCloneSheet) {
            VoiceCloneSheet()
        }
        .confirmationDialog(
            "永久销毁声纹？",
            isPresented: Binding(get: { voiceToDelete != nil }, set: { if !$0 { voiceToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("永久销毁", role: .destructive) {
                if let v = voiceToDelete {
                    Task { await store.deleteVoice(id: v.id) }
                }
                voiceToDelete = nil
            }
            Button("取消", role: .cancel) { voiceToDelete = nil }
        } message: {
            Text("将同时删除服务端录音样本与声纹模型，操作不可恢复。")
        }
    }
}

private struct VoiceCloneSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @StateObject private var recorder = VoiceRecorderService()
    @State private var role: VoiceRole = .grandpa
    @State private var style: String = "温柔哄睡"
    @State private var consentPhrase: ConsentPhraseResponse?
    @State private var consentAudio: Data?
    @State private var sampleAudios: [Data] = []
    @State private var agreed = false
    @State private var isSubmitting = false
    @State private var recordingTarget: RecordingTarget?

    private enum RecordingTarget {
        case consent
        case sample
    }

    private let guidedSentences = [
        "“宝贝晚安，月亮已经挂在树梢上啦。”",
        "“不管爸爸妈妈在哪里，声音都会陪着你。”",
        "“闭上眼睛，我们一起坐上星星小船吧。”"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("家庭角色与风格") {
                    Picker("家庭角色", selection: $role) {
                        ForEach(VoiceRole.allCases) { r in
                            Text("\(r.emoji) \(r.rawValue)").tag(r)
                        }
                    }
                    Picker("语音风格", selection: $style) {
                        Text("温柔哄睡").tag("温柔哄睡")
                        Text("活泼绘本").tag("活泼绘本")
                        Text("暖心童谣").tag("暖心童谣")
                    }
                    .pickerStyle(.segmented)
                }

                Section("步骤 1：朗读随机授权口令（防冒用）") {
                    if let cp = consentPhrase {
                        Text(cp.phrase)
                            .font(.subheadline.weight(.medium))
                        Button {
                            toggleRecord(.consent)
                        } label: {
                            Label(
                                recordingTarget == .consent ? "停止录制授权口令" : (consentAudio != nil ? "已录制授权口令 ✓（点击重录）" : "录制授权口令"),
                                systemImage: recordingTarget == .consent ? "stop.circle.fill" : "mic.circle.fill"
                            )
                        }
                    } else {
                        ProgressView("正在获取授权口令…")
                    }
                }

                Section("步骤 2：引导朗读（已录 \(sampleAudios.count)/3 句）") {
                    if sampleAudios.count < 3 {
                        Text(guidedSentences[sampleAudios.count])
                            .font(.subheadline)
                        Button {
                            toggleRecord(.sample)
                        } label: {
                            Label(
                                recordingTarget == .sample ? "停止录制第 \(sampleAudios.count + 1) 句" : "录制第 \(sampleAudios.count + 1) 句",
                                systemImage: recordingTarget == .sample ? "stop.circle.fill" : "mic.fill"
                            )
                        }
                    } else {
                        Label("已完成全部 3 句声纹采集", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }

                Section("声纹授权协议") {
                    Toggle("本人自愿授权声纹仅用于家庭内部儿童陪伴，且随时可永久销毁", isOn: $agreed)
                        .font(.caption)
                }

                Section {
                    Button {
                        submit()
                    } label: {
                        if isSubmitting {
                            HStack {
                                ProgressView()
                                Text("正在合成专属声线…")
                            }
                        } else {
                            Text("✨ 生成专属家庭声音")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(!canSubmit || isSubmitting)
                }
            }
            .navigationTitle("录制新家庭声纹")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .task {
                consentPhrase = await store.requestConsentPhrase()
            }
        }
    }

    private var canSubmit: Bool {
        consentPhrase != nil && consentAudio != nil && sampleAudios.count == 3 && agreed
    }

    private func toggleRecord(_ target: RecordingTarget) {
        if recorder.isRecording {
            let data = recorder.stopRecording() ?? Data("mock_wav_sample".utf8)
            if recordingTarget == .consent {
                consentAudio = data
            } else if recordingTarget == .sample && sampleAudios.count < 3 {
                sampleAudios.append(data)
            }
            recordingTarget = nil
        } else {
            recordingTarget = target
            recorder.startRecording()
        }
    }

    private func submit() {
        guard let cp = consentPhrase, let cAudio = consentAudio else { return }
        isSubmitting = true
        Task {
            let ok = await store.createVoice(
                role: role,
                style: style,
                phraseId: cp.phraseId,
                consentAudio: cAudio,
                sampleAudios: sampleAudios,
                sampleTexts: guidedSentences
            )
            isSubmitting = false
            if ok { dismiss() }
        }
    }
}
