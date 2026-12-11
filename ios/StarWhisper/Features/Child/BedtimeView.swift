import SwiftUI

public struct BedtimeView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var machine = BedtimeStateMachine()
    @State private var remainingSeconds: Int = 30 * 60
    @State private var timerTask: Task<Void, Never>?
    @State private var goodnightLog: [ChatMessage] = [
        ChatMessage(isFromChild: false, text: "今晚的被子暖不暖呀？今天最让你开心的小事是什么呢？")
    ]
    @StateObject private var speechRecognizer = SpeechRecognizerService()

    public init() {}

    public var body: some View {
        let theme = ThemeTokens.tokens(for: .moonlit)
        let voice = store.activeVoice

        ChildCanvas(theme: theme) {
            VStack(spacing: 14) {
                // Header
                HStack {
                    ChildTapButton {
                        cleanup()
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }

                    Spacer()

                    HStack(spacing: 6) {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 8, height: 8)
                        Text("睡前护眼陪伴模式")
                            .font(.subheadline.weight(.bold))
                    }

                    Spacer()

                    Button {
                        Haptics.soft()
                        machine.cycleTimer()
                        remainingSeconds = machine.timerMinutes * 60
                        store.showToast("定时关闭已设为 \(machine.timerMinutes) 分钟")
                    } label: {
                        Text("⏱ \(machine.timerMinutes)分")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }

                // 3-Stage Stepper
                HStack(spacing: 8) {
                    ForEach([BedtimeStage.story, .goodnight, .lullaby], id: \.self) { st in
                        let selected = (st == .lullaby && (machine.stage == .lullaby || machine.stage == .fading || machine.stage == .ended)) || machine.stage == st
                        Button {
                            Haptics.soft()
                            transition(to: st)
                        } label: {
                            Text(st.displayLabel)
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(selected ? theme.accent : Color.clear)
                                )
                                .foregroundStyle(selected ? theme.accentText : theme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.1)))

                // Stage Content
                Group {
                    switch machine.stage {
                    case .story:
                        storyStageView(theme: theme, voice: voice)
                    case .goodnight:
                        goodnightStageView(theme: theme, voice: voice)
                    case .lullaby, .fading, .ended:
                        lullabyStageView(theme: theme)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Voice Switcher Strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.voices) { item in
                            let active = item.id == voice.id
                            Button {
                                Haptics.soft()
                                store.selectVoice(id: item.id)
                            } label: {
                                Text("\(item.emoji) \(item.name)")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 38)
                                    .background(Capsule().fill(active ? theme.accent : Color.white.opacity(0.1)))
                                    .foregroundStyle(active ? theme.accentText : theme.textPrimary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Soundscape Mixer Card
                ChildCard(theme: theme, padding: 14) {
                    VStack(spacing: 12) {
                        HStack {
                            Button {
                                Haptics.soft()
                                togglePlayback()
                            } label: {
                                Image(systemName: store.audioEngine.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.title3)
                                    .foregroundStyle(theme.accentText)
                                    .frame(width: 56, height: 56)
                                    .background(Circle().fill(theme.accent))
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.audioEngine.isPlaying ? "正在播放哄睡声景" : "点击播放真实哄睡音频")
                                    .font(.subheadline.weight(.bold))
                                Text("剩余 \(formattedTime(remainingSeconds)) · 最后 3 分钟线性淡出")
                                    .font(.caption2)
                                    .foregroundStyle(theme.textMuted)
                            }
                            Spacer()
                        }

                        HStack(spacing: 10) {
                            soundToggle("🎵 八音盒", isOn: store.audioEngine.lullabyEnabled, theme: theme) {
                                store.audioEngine.lullabyEnabled.toggle()
                            }
                            soundToggle("🌧️ 轻柔雨声", isOn: store.audioEngine.rainEnabled, theme: theme) {
                                store.audioEngine.rainEnabled.toggle()
                            }
                            soundToggle("🌊 海洋微风", isOn: store.audioEngine.windEnabled, theme: theme) {
                                store.audioEngine.windEnabled.toggle()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .navigationBarHidden(true)
        .onAppear {
            remainingSeconds = machine.timerMinutes * 60
            store.screenDimmer.enterBedtimeDim(enabled: store.controls.eyeProtection)
            store.liveActivity.start(
                childName: store.child.name,
                storyTitle: store.currentBedtimeStoryTitle,
                voiceName: store.activeVoice.name,
                voiceEmoji: store.activeVoice.emoji,
                stageLabel: machine.stage.displayLabel,
                isPlaying: true,
                totalMinutes: machine.timerMinutes
            )
            startStoryReading()
            Task { await store.logBedtimeEvent("开始睡前陪伴：\(store.currentBedtimeStoryTitle)") }
        }
        .onDisappear {
            cleanup()
        }
    }

    @ViewBuilder
    private func storyStageView(theme: ThemeTokens, voice: VoiceProfile) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                Image("moonlit")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 120, height: 120)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(theme.accent.opacity(0.6), lineWidth: 2))
                    .shadow(color: theme.accent.opacity(0.25), radius: 16)

                Text(store.currentBedtimeStoryTitle)
                    .font(.title3.weight(.bold))

                Text("\(voice.emoji) \(voice.name) 正在轻声为你朗读…")
                    .font(.caption)
                    .foregroundStyle(theme.textMuted)

                ChildCard(theme: theme, padding: 14) {
                    Text(store.currentBedtimeStoryBody)
                        .font(.subheadline)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    Haptics.soft()
                    store.speechService.stop()
                    transition(to: .goodnight)
                } label: {
                    Text("听完故事，进入晚安对话 →")
                        .font(.footnote.weight(.bold))
                        .padding(.horizontal, 18)
                        .frame(minHeight: 48)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder
    private func goodnightStageView(theme: ThemeTokens, voice: VoiceProfile) -> some View {
        VStack(spacing: 12) {
            Text("\(voice.emoji) \(voice.name) · 轻声晚安对话")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.textMuted)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(goodnightLog) { msg in
                        HStack {
                            if msg.isFromChild { Spacer(minLength: 40) }
                            Text(msg.text)
                                .font(.subheadline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(msg.isFromChild ? theme.accent : Color.white.opacity(0.12))
                                )
                                .foregroundStyle(msg.isFromChild ? theme.accentText : theme.textPrimary)
                            if !msg.isFromChild { Spacer(minLength: 40) }
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                presetReplyButton("🤗 想要抱抱", isGoodbye: false, theme: theme)
                presetReplyButton("🌟 今天开心", isGoodbye: false, theme: theme)
                presetReplyButton("🌙 晚安啦", isGoodbye: true, theme: theme)
            }

            Button {
                Haptics.soft()
                if speechRecognizer.isListening {
                    let spoken = speechRecognizer.transcript
                    speechRecognizer.stopListening()
                    if !spoken.isEmpty {
                        sendGoodnightReply(spoken, isGoodbye: spoken.contains("晚安"))
                    }
                } else {
                    Task { await speechRecognizer.startListening() }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: speechRecognizer.isListening ? "waveform" : "mic.fill")
                    Text(speechRecognizer.isListening ? "正在倾听…点击发送" : "轻声说一句晚安")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(theme.accentText)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(theme.accent))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func lullabyStageView(theme: ThemeTokens) -> some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle()
                    .fill(theme.accent.opacity(0.22))
                    .frame(width: 150, height: 150)
                    .blur(radius: 14)
                Text("🌙")
                    .font(.system(size: 64))
                    .frame(width: 112, height: 112)
                    .background(
                        Circle().fill(
                            LinearGradient(colors: [theme.primaryCardTop, theme.primaryCardBottom], startPoint: .top, endPoint: .bottom)
                        )
                    )
            }
            Text(machine.stage == .ended ? "晚安好梦，音频已轻柔停止" : (machine.stage == .fading ? "正在轻柔淡出声音…" : "安心入睡 · 哄睡声景陪伴中"))
                .font(.headline.weight(.bold))
            Text("倒计时 \(formattedTime(remainingSeconds)) 后自动停止并交还系统锁屏")
                .font(.caption)
                .foregroundStyle(theme.textMuted)
            Spacer()
        }
    }

    private func presetReplyButton(_ label: String, isGoodbye: Bool, theme: ThemeTokens) -> some View {
        Button {
            Haptics.soft()
            sendGoodnightReply(label, isGoodbye: isGoodbye)
        } label: {
            Text(label)
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(isGoodbye ? theme.accent : Color.white.opacity(0.14))
                )
                .foregroundStyle(isGoodbye ? theme.accentText : theme.textPrimary)
        }
        .buttonStyle(.plain)
    }

    private func soundToggle(_ title: String, isOn: Bool, theme: ThemeTokens, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.soft()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(isOn ? theme.accent.opacity(0.25) : Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(isOn ? theme.accent.opacity(0.6) : Color.clear, lineWidth: 1)
                )
                .foregroundStyle(isOn ? theme.textPrimary : theme.textMuted)
        }
        .buttonStyle(.plain)
    }

    private func startStoryReading() {
        store.audioEngine.masterFade = 1.0
        store.audioEngine.start(title: store.currentBedtimeStoryTitle, voiceName: store.activeVoice.name)
        store.speechService.speak(store.currentBedtimeStoryBody, role: store.activeVoice.role) {
            if machine.stage == .story {
                machine.storyDidFinish()
                updateLiveActivity()
            }
        }
    }

    private func sendGoodnightReply(_ text: String, isGoodbye: Bool) {
        goodnightLog.append(ChatMessage(isFromChild: true, text: text))
        Task {
            if let res = await store.sendChat(text: text, context: "goodnight") {
                goodnightLog.append(ChatMessage(isFromChild: false, text: res.reply))
            }
            machine.recordGoodnightTurn(isGoodbye: isGoodbye)
            if machine.stage == .lullaby {
                startLullabyCountdown()
            }
            updateLiveActivity()
        }
    }

    private func transition(to target: BedtimeStage) {
        machine.jump(to: target)
        if target == .story {
            timerTask?.cancel()
            startStoryReading()
        } else if target == .goodnight {
            store.speechService.stop()
            timerTask?.cancel()
        } else if target == .lullaby {
            store.speechService.stop()
            startLullabyCountdown()
        }
        updateLiveActivity()
    }

    private func startLullabyCountdown() {
        timerTask?.cancel()
        remainingSeconds = machine.timerMinutes * 60
        store.audioEngine.masterFade = 1.0
        if !store.audioEngine.isPlaying {
            store.audioEngine.start(title: store.currentBedtimeStoryTitle, voiceName: store.activeVoice.name)
        }
        timerTask = Task {
            while !Task.isCancelled && remainingSeconds > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if store.audioEngine.isPlaying {
                    remainingSeconds -= 1
                    let vol = machine.tickLullaby(remainingSeconds: remainingSeconds)
                    store.audioEngine.masterFade = vol
                    if machine.stage == .ended {
                        store.audioEngine.stop()
                        store.liveActivity.end()
                        store.screenDimmer.restore()
                        break
                    }
                }
            }
        }
    }

    private func togglePlayback() {
        store.audioEngine.toggle(title: store.currentBedtimeStoryTitle, voiceName: store.activeVoice.name)
        updateLiveActivity()
    }

    private func updateLiveActivity() {
        store.liveActivity.update(
            storyTitle: store.currentBedtimeStoryTitle,
            voiceName: store.activeVoice.name,
            voiceEmoji: store.activeVoice.emoji,
            stageLabel: machine.stage.displayLabel,
            isPlaying: store.audioEngine.isPlaying,
            remainingSeconds: remainingSeconds,
            totalMinutes: machine.timerMinutes
        )
    }

    private func cleanup() {
        timerTask?.cancel()
        speechRecognizer.stopListening()
        store.speechService.stop()
        store.audioEngine.stop()
        store.screenDimmer.restore()
        store.liveActivity.end()
    }

    private func formattedTime(_ sec: Int) -> String {
        let m = max(0, sec) / 60
        let s = max(0, sec) % 60
        return String(format: "%02d:%02d", m, s)
    }
}
