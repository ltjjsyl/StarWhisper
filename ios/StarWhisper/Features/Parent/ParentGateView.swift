import LocalAuthentication
import SwiftUI

public struct ParentGateView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var question = ParentGateQuestion.random()
    @State private var wrongAttempt = false

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Color.indigo)
                    .padding(.top, 12)

                VStack(spacing: 6) {
                    Text("进入家长端")
                        .font(.title2.weight(.bold))
                    Text("为防止宝宝误触，请完成家长算术验证")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Text(question.prompt)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .padding(.vertical, 8)

                HStack(spacing: 14) {
                    ForEach(question.options, id: \.self) { opt in
                        Button {
                            if opt == question.answer {
                                unlock()
                            } else {
                                wrongAttempt = true
                                question = ParentGateQuestion.random()
                            }
                        } label: {
                            Text("\(opt)")
                                .font(.title3.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)

                if wrongAttempt {
                    Text("答错啦，已刷新题目，请再试一次")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Button {
                    authenticateWithBiometrics()
                } label: {
                    Label("使用 Face ID / 触控 ID 验证", systemImage: "faceid")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .padding(.horizontal)

                Spacer()
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func unlock() {
        Haptics.success()
        store.mode = .parent
        dismiss()
    }

    private func authenticateWithBiometrics() {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "验证家长身份以进入管理中心") { success, _ in
                Task { @MainActor in
                    if success {
                        unlock()
                    }
                }
            }
        } else {
            store.showToast("当前设备未开启 Face ID，请通过算术题验证")
        }
    }
}
