import SwiftUI

public struct ParentControlsView: View {
    @Environment(AppStore.self) private var store

    public init() {}

    public var body: some View {
        @Bindable var bindableStore = store
        let controls = store.controls

        Form {
            Section("每日使用时长限制") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("每日配额")
                        Spacer()
                        Text("\(controls.dailyLimitMin) 分钟/天")
                            .font(.subheadline.weight(.bold))
                    }
                    Slider(
                        value: Binding(
                            get: { Double(controls.dailyLimitMin) },
                            set: { val in
                                var next = controls
                                next.dailyLimitMin = Int(val)
                                Task { await store.saveControls(next) }
                            }
                        ),
                        in: 15...90,
                        step: 5
                    )
                    ProgressView(value: Double(min(controls.usedTodayMin, controls.dailyLimitMin)), total: Double(max(1, controls.dailyLimitMin)))
                    HStack {
                        Text("今日已用 \(controls.usedTodayMin) 分钟")
                        Spacer()
                        Text("睡前哄睡不计入时长")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }

            Section("白天主题皮肤与睡前护眼") {
                Picker("白天主题", selection: Binding(
                    get: { controls.dayTheme },
                    set: { theme in
                        var next = controls
                        next.dayTheme = theme
                        Task { await store.saveControls(next) }
                    }
                )) {
                    ForEach(AppThemeId.allCases) { t in
                        Text(t.shortLabel).tag(t)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("到达睡前时间自动切换月光护眼模式", isOn: Binding(
                    get: { controls.eyeProtection },
                    set: { v in
                        var next = controls
                        next.eyeProtection = v
                        Task { await store.saveControls(next) }
                    }
                ))

                HStack {
                    Text("睡前模式开始时间")
                    Spacer()
                    Text(controls.bedtimeStart).foregroundStyle(.secondary)
                }
                HStack {
                    Text("休眠锁定时间")
                    Spacer()
                    Text(controls.sleepLockTime).foregroundStyle(.secondary)
                }
            }

            Section("适龄分级与内容审核") {
                Picker("适龄分级", selection: Binding(
                    get: { controls.ageGroup },
                    set: { age in
                        var next = controls
                        next.ageGroup = age
                        Task { await store.saveControls(next) }
                    }
                )) {
                    ForEach(AgeGroup.allCases) { g in
                        Text(g.displayName).tag(g)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("屏蔽恐怖 / 激烈情节", isOn: Binding(
                    get: { controls.filterScary },
                    set: { v in
                        var next = controls
                        next.filterScary = v
                        Task { await store.saveControls(next) }
                    }
                ))

                Toggle("新生成故事先经家长审核", isOn: Binding(
                    get: { controls.reviewNewStories },
                    set: { v in
                        var next = controls
                        next.reviewNewStories = v
                        Task { await store.saveControls(next) }
                    }
                ))
            }

            Section("今日互动记录审计") {
                ForEach(store.logs.prefix(15)) { log in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(log.type).font(.caption.weight(.bold))
                            Spacer()
                            Text(log.mood).font(.caption2).foregroundStyle(.secondary)
                        }
                        Text(log.detail).font(.caption)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("开发者设置") {
                Toggle("使用离线 Mock（无需后端）", isOn: $bindableStore.useOfflineMock)
                if !store.useOfflineMock {
                    TextField("后端服务器地址", text: $bindableStore.serverURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("重新连接后端") {
                        Task { await store.bootstrap() }
                    }
                }
            }
        }
        .navigationTitle("家长控制")
    }
}
