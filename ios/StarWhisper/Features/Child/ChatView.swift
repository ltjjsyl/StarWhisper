import SwiftUI

public struct ChatView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @StateObject private var recognizer = SpeechRecognizerService()
    @State private var enteredAt = Date()

    private let quickPrompts = [
        "为什么月亮跟着我走？",
        "我今天交了新朋友！",
        "我晚上有点怕黑…",
        "小恐龙怎么睡觉呀？"
    ]

    public init() {}

    public var body: some View {
        let theme = store.theme

        ChildCanvas(theme: theme) {
            VStack(spacing: 14) {
                HStack {
                    ChildTapButton { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(theme.cardBackground))
                    }
                    Spacer()
                    Text("🎙️ 和\(theme.mascotName)聊聊")
                        .font(.headline.weight(.bold))
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }

                // Messages
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 12) {
                            ForEach(store.chatMessages) { msg in
                                HStack(alignment: .bottom, spacing: 8) {
                                    if !msg.isFromChild {
                                        Image(theme.mascotAsset)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 32, height: 32)
                                            .clipShape(Circle())
                                    } else {
                                        Spacer(minLength: 40)
                                    }

                                    Text(msg.text)
                                        .font(.subheadline)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .fill(msg.isFromChild ? theme.accent : theme.cardBackground)
                                        )
                                        .foregroundStyle(msg.isFromChild ? theme.accentText : theme.textPrimary)

                                    if !msg.isFromChild {
                                        Spacer(minLength: 40)
                                    }
                                }
                                .id(msg.id)
                            }
                        }
                    }
                    .onChange(of: store.chatMessages.count) { _, _ in
                        if let last = store.chatMessages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                // Quick prompt bubbles (zero typing)
                VStack(spacing: 8) {
                    Text("点一下气泡或下方大圆球说话")
                        .font(.caption2)
                        .foregroundStyle(theme.textMuted)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(quickPrompts, id: \.self) { prompt in
                            Button {
                                Haptics.soft()
                                Task { _ = await store.sendChat(text: prompt, context: "chat") }
                            } label: {
                                Text("“\(prompt)”")
                                    .font(.caption.weight(.medium))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 10)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.cardBackground))
                                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(theme.cardBorder, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Giant Breathing Voice Orb (on-device SFSpeechRecognizer)
                VStack(spacing: 6) {
                    Button {
                        Haptics.soft()
                        if recognizer.isListening {
                            let spoken = recognizer.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                            recognizer.stopListening()
                            let toSend = spoken.isEmpty ? "今天星星为什么一闪一闪的？" : spoken
                            Task { _ = await store.sendChat(text: toSend, context: "chat") }
                        } else {
                            Task { await recognizer.startListening() }
                        }
                    } label: {
                        ZStack {
                            if recognizer.isListening {
                                Circle()
                                    .stroke(theme.accent.opacity(0.45), lineWidth: 6)
                                    .frame(width: 98, height: 98)
                            }
                            Circle()
                                .fill(theme.accent)
                                .frame(width: 82, height: 82)
                                .shadow(color: theme.accent.opacity(0.4), radius: 14)
                            Image(systemName: recognizer.isListening ? "waveform" : "mic.fill")
                                .font(.title)
                                .foregroundStyle(theme.accentText)
                        }
                    }
                    .buttonStyle(.plain)

                    Text(recognizer.isListening ? (recognizer.transcript.isEmpty ? "正在倾听\(store.child.name)说话…" : recognizer.transcript) : "点一下大圆球说话")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(theme.textMuted)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .navigationBarHidden(true)
        .onAppear { enteredAt = Date() }
        .onDisappear {
            recognizer.stopListening()
            store.speechService.stop()
            let mins = max(0, Int(Date().timeIntervalSince(enteredAt) / 60))
            if mins > 0 {
                Task { await store.recordUsage(minutes: mins, feature: "chat") }
            }
        }
    }
}
