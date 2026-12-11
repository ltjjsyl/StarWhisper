import PhotosUI
import SwiftUI

public struct FamilyWorkshopView: View {
    @Environment(AppStore.self) private var store
    @StateObject private var recorder = VoiceRecorderService()

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoData: Data?
    @State private var topic: String = ""
    @State private var includeVoiceNote = true
    @State private var voiceNoteData: Data?
    @State private var isCreating = false

    public init() {}

    public var body: some View {
        Form {
            Section("创作家庭专属故事") {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    HStack {
                        Image(systemName: "photo.badge.plus")
                        Text(selectedPhotoData == nil ? "1. 选择一张家庭回忆照片" : "已选择家庭照片 ✓（点击更换）")
                    }
                }
                .onChange(of: selectedPhotoItem) { _, newItem in
                    Task {
                        selectedPhotoData = try? await newItem?.loadTransferable(type: Data.self)
                    }
                }

                TextField("2. 故事主题（如：周末第一次去海边捡贝壳）", text: $topic)

                Toggle("附带父母原声开场白", isOn: $includeVoiceNote)

                if includeVoiceNote {
                    Button {
                        if recorder.isRecording {
                            voiceNoteData = recorder.stopRecording()
                        } else {
                            recorder.startRecording()
                        }
                    } label: {
                        Label(
                            recorder.isRecording ? "停止录制原声开场白" : (voiceNoteData == nil ? "录制 8 秒父母原声开场白" : "已录制原声开场白 ✓"),
                            systemImage: recorder.isRecording ? "stop.circle.fill" : "mic.fill"
                        )
                    }
                }

                Button {
                    submit()
                } label: {
                    if isCreating {
                        HStack {
                            ProgressView()
                            Text("正在编织专属绘本…")
                        }
                    } else {
                        Text("✨ AI 生成并同步到儿童端书架")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(isCreating)
            }

            Section("已生成家庭故事（\(store.familyStories.count) 本）") {
                ForEach(store.familyStories) { story in
                    HStack(spacing: 12) {
                        Image(story.localAssetName ?? "zoo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(story.title)
                                .font(.subheadline.weight(.semibold))
                            Text("已同步儿童端")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("家庭故事工坊")
    }

    private func submit() {
        isCreating = true
        let photo = selectedPhotoData ?? Data("placeholder_jpg".utf8)
        let note = includeVoiceNote ? voiceNoteData : nil
        Task {
            let ok = await store.createFamilyStory(topic: topic, photoData: photo, voiceNoteData: note)
            isCreating = false
            if ok {
                topic = ""
                selectedPhotoData = nil
                selectedPhotoItem = nil
                voiceNoteData = nil
            }
        }
    }
}
