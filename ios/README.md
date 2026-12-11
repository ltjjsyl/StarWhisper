# StarWhisper iOS (SwiftUI)

晚安星语 iOS 原生客户端（最低支持 **iOS 17.0**，Swift 5.9），通过 XcodeGen 生成工程。

## 环境要求与运行

- macOS + Xcode 15.4 / 16+
- 安装 XcodeGen：
  ```bash
  brew install xcodegen
  cd ios
  xcodegen generate
  open StarWhisper.xcodeproj
  ```
- 选择 `StarWhisper` scheme 与 iPhone 模拟器运行，或按 `⌘U` 运行 `StarWhisperTests`。

## 离线 Mock 与对接后端

- App 默认开启 **离线 Mock**，不启动后端即可体验全部儿童端与家长端流程。
- 对接 FastAPI 后端：进入「家长端 → 家长控制 → 开发者设置」，关闭「使用离线 Mock」，填写后端地址（如 `http://localhost:8000`）并点击「重新连接后端」。

## 架构概览

- `App/`：`StarWhisperApp` 入口、`RootView`（儿童/家长双端路由 + 家长锁 + Toast）
- `DesignSystem/`：三套主题 Token（月光绘本 / 毛绒云朵 / 自然木作）与儿童大热区组件（最小 56×56pt、圆体、轻柔触感）
- `Core/`：
  - `AudioEngine`：`AVAudioEngine` 四轨混音（八音盒 + 雨声 + 海风 + 线性淡出），支持后台播放与锁屏播控
  - `SpeechService`：第一期使用端侧 `AVSpeechSynthesizer`（zh-CN）按角色音高/语速模拟克隆声音
  - `SpeechRecognizer`：端侧 `SFSpeechRecognizer`（`requiresOnDeviceRecognition`），保护儿童语音隐私
  - `BedtimeStateMachine` & `ThemeScheduler`：纯逻辑状态机与主题调度（含单元测试）
  - `LiveActivityManager`：ActivityKit 锁屏卡片与灵动岛同步
- `Data/`：`Models`、`APIClient`、`MockService`、`AppStore`（`@Observable` 双端共享状态）
- `Features/Child/`：零键盘原则（无任何 `TextField`）
- `Features/Parent/`：家长锁（随机乘法题 + Face ID）、声音工坊（含随机授权口令）、家庭故事工坊、成长记忆、家长控制
- `StarWhisperLiveActivity/`：锁屏与灵动岛 Widget Extension

## 第一期已知限制

1. iOS 不允许 App 直接关闭屏幕，睡前结束时采用「调暗亮度 + 交还系统自动锁屏」。
2. 白噪音与八音盒当前由 `AVAudioSourceNode` 实时合成占位，后续可直接替换为高质量循环音频文件。
3. 克隆声线试听与故事朗读当前用系统 TTS 模拟，二期接入真实声纹复刻 API。
