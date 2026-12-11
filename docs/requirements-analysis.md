# 晚安星语 StarWhisper：需求分析与实现方案（v0.1）

**依据材料**：《设计方案与原型.docx》、《可交互原型.html》（6 个儿童端页面、4 个家长端 Tab、锁屏 / 灵动岛、家长锁、3 套主题、Web Audio 声景引擎）
**已确认**：iOS 原生（SwiftUI）+ FastAPI 自建后端 · 单设备双端（家长锁切换）· 面向中国大陆 · 第一期 AI 全部用 Mock，接口预留好

---

## 1. MVP 范围

| 模块 | MVP | 说明 |
|---|---|---|
| 睡前陪伴（三阶段 + 白噪音混音 + 定时渐弱） | ✅ 核心 | 真实音频，不 Mock |
| AI 故事生成（图标 3 步选择） | ✅ | 故事文本由 Mock 生成，朗读暂用本地 TTS 替代 |
| AI 语音对话「聊聊吧」 | ✅ | 语音识别可直接用 Apple 端侧识别（免费），回复走 Mock 对话 |
| 声音工坊（声纹克隆） | ✅ | 授权、录音、管理流程做成真的；「合成」这一步 Mock |
| 家庭故事工坊（照片 + 语音 → 绘本） | ✅ | 照片选取和原声录制做成真的；生成绘本这一步 Mock |
| 家长控制（时长 / 分级 / 审核 / 互动记录） | ✅ | |
| 三套主题 + 到睡前时间自动切换 | ✅ | |
| 锁屏 Live Activities / 灵动岛 | ✅ | |
| 成长宝盒 / 成长记忆 | ❓ **没勾选** | 但其他功能依赖它，见 §6-Q1 |

---

## 2. 整体架构

```mermaid
flowchart LR
  subgraph iOS["iOS App (SwiftUI)"]
    Child["儿童端"] --- Gate["家长锁<br/>算术题 / Face ID"] --- Parent["家长端"]
    Child & Parent --> Store["AppStore (Observable)<br/>+ SwiftData 本地持久化"]
    Store --> Audio["AudioEngine<br/>AVAudioEngine 混音"]
    Store --> LA["Widget Extension<br/>Live Activity / 灵动岛"]
    Store --> API["APIClient"]
  end
  API -->|HTTPS / JSON| BE
  subgraph BE["FastAPI 后端"]
    R["REST 路由"] --> S["领域服务"]
    S --> P["AI Provider 接口层"]
    P --> M["MockProvider（第一期）"]
    P -.-> Real["通义 / 豆包 / 火山复刻 等（二期）"]
    S --> DB[("PostgreSQL / SQLite")]
    S --> OSS[("对象存储：音频 / 图片")]
    S --> Mod["内容安全过滤层"]
  end
```

**关键设计**：
- **AI Provider 抽象层**：后端定义 5 个接口：`LLMProvider`（故事 / 对话）、`ASRProvider`、`TTSProvider`、`VoiceCloneProvider`、`ImageProvider`（绘本插画）。第一期全部接 `Mock*`；二期按配置换成真实服务，业务代码不用动。
- **App 本地优先**：睡前场景经常断网或网络很差，所以声景、已下载的故事音频、家长设置都存在本地（SwiftData），后端只负责同步和生成。
- **双端数据实时联动**：同一台设备共用一个 `AppStore`，天然实时。原型里提到的三条联动（声音 → 儿童端选择器、家庭故事 → 书架、对话 / 收藏 → 互动记录）都靠共享状态实现。

### iOS 工程结构（规划）
```
StarWhisper/
├─ App/            入口、路由、家长锁
├─ DesignSystem/   主题 Token（月光 / 毛绒 / 木作）、组件（ChildCard、VoiceOrb…）
├─ Features/
│  ├─ ChildHome/  Bedtime/  StoryBuilder/  Chat/  FamilyShelf/
│  └─ Parent/  VoiceStudio/  FamilyWorkshop/  Controls/
├─ Core/           AudioEngine、SpeechRecognizer、Haptics、ScreenTimeGuard
├─ Data/           SwiftData 模型、APIClient、Repository
└─ LiveActivity/   Widget Extension（ActivityKit）
```

### 后端结构（规划）
```
backend/app/
├─ api/v1/        family, voices, stories, chat, family_stories, controls, logs
├─ services/      业务逻辑 + 内容安全过滤
├─ providers/     base.py（接口定义）, mock/（第一期）, real/（二期占位）
├─ models/        SQLAlchemy 模型
└─ tests/         pytest
```

---

## 3. 核心数据模型

```mermaid
erDiagram
  Family ||--o{ Child : has
  Family ||--o{ Voice : owns
  Family ||--|| ParentControls : configures
  Child ||--o{ Story : generates
  Child ||--o{ FamilyStory : shelf
  Child ||--o{ InteractionLog : produces
  Child ||--o{ Favorite : collects
  Voice ||--o{ Story : narrates
  Voice { string role; string style; string status; datetime consentAt; string consentPhrase }
  Story { string hero; string mood; string ageGroup; string title; text body; string reviewStatus; string audioUrl }
  FamilyStory { string photoUrl; string topic; string voiceNoteUrl; text content; string illustrationUrl }
  ParentControls { int dailyLimitMin; time bedtimeStart; time sleepLockTime; string ageGroup; bool eyeProtection; bool filterScary; bool reviewNewStories; string dayTheme }
  InteractionLog { datetime at; string type; string detail; string mood }
```

## 4. API 草案（FastAPI，`/api/v1`）

| 方法 | 路径 | 用途 |
|---|---|---|
| GET/PUT | `/family`, `/children/{id}` | 家庭与孩子资料（昵称、年龄） |
| GET | `/voices` | 声音库列表 |
| POST | `/voices/consent-phrase` | 获取随机授权口令 |
| POST | `/voices` (multipart) | 上传授权口令录音 + 3 句样本 → 异步克隆 |
| DELETE | `/voices/{id}` | 永久删除声纹（硬删除，样本一起删） |
| POST | `/stories/generate` | `{hero, mood, voiceId, ageGroup}` → 故事文本 + 音频地址 |
| POST | `/stories/{id}/review` | 家长审核通过 / 驳回 |
| POST | `/chat/turn` | `{text 或 audio, context}` → 回复文本 + 回复语音 |
| POST | `/family-stories` (multipart) | 照片 + 主题 + 原声 → 绘本 |
| GET/PUT | `/controls` | 家长控制设置 |
| GET/POST | `/logs` | 互动记录（App 端可先缓存，再批量上报） |
| GET | `/soundscapes` | 白噪音 / 八音盒资源清单（支持预下载） |

耗时较长的任务（声音克隆、绘本生成）统一按 `202 + jobId` 异步处理，App 轮询 `/jobs/{id}`。Mock 也会模拟 2–5 秒的延迟，让 Loading 状态在第一期就能做真。

---

## 5. 逐功能实现要点

### 5.1 睡前陪伴（重点）
- **音频引擎**：用 `AVAudioEngine` 多轨混音：人声（故事 / 晚安对话）+ 八音盒 + 雨声 + 海风，每轨单独调音量。白噪音用**预录的高质量可循环音频**，不沿用原型里 Web Audio 实时合成的噪声。
- **后台播放**：`AVAudioSession(.playback)` + Background Modes: audio，锁屏后照样播放；接入 `MPNowPlayingInfoCenter` 和 `MPRemoteCommandCenter`。
- **三阶段状态机**：`story → goodnight → lullaby → fadeOut → ended`。最后 3 分钟音量**线性淡出**。
- **护眼 / 熄屏**：进入时调用 `UIScreen.brightness` 渐暗，并临时 `isIdleTimerDisabled = true`；结束时恢复，交给系统自动锁屏。⚠️ iOS **不允许 App 直接关屏**，方案里写的「自动熄屏」只能做到「屏幕调暗 + 恢复系统自动锁屏」。
- **Live Activity**：ActivityKit 展示故事封面、当前声音、剩余时间和播放 / 暂停（iOS 17+ 才能用 App Intents 按钮）。灵动岛做紧凑态和展开态。

### 5.2 AI 故事生成
- 3 步图标选择（主角 4 个 × 心情 4 个 × 讲述声音），儿童端全程不弹键盘。
- Mock：按「主角 × 心情 × 年龄段」用模板拼出故事，固定种子 + 随机组合，保证「再变一个」每次结果不同。
- 打开「新故事需家长审核」时，故事进入 `pending` 状态，儿童端显示「等爸爸妈妈看一下哦」。

### 5.3 聊聊吧
- 语音识别：第一期就用 `SFSpeechRecognizer`（zh-CN，`requiresOnDeviceRecognition = true`），不上传孩子语音，隐私更好，也免费。
- 回复：Mock 对话按关键词路由（怕黑 → 安抚、为什么 → 科普、新朋友 → 鼓励），再用 `AVSpeechSynthesizer` 读出来。保留原型里的「快捷气泡」，给还说不清楚话的低龄孩子用。
- 每轮对话都写入 InteractionLog，并打上情绪标签。

### 5.4 声音工坊
- 流程：选家庭角色 / 风格 → **朗读随机授权口令**（方案要求，原型里没有）→ 录 3 句引导语 → 勾选授权 → 提交。
- 录音：`AVAudioRecorder`，16kHz / 单声道 / WAV；每句做时长和音量检查（太短、太吵就提示重录）。
- Mock：克隆完成后，「试听」用系统 TTS 加上不同音高参数来模拟不同声线。
- 一键销毁：删除服务端样本和模型，删除本地缓存，并记录审计日志。

### 5.5 家庭故事工坊
- `PhotosPicker` 选照片，主题文字输入（家长端可以用键盘），可附 8 秒左右的父母原声开场。
- Mock：返回模板故事；插画先直接用原照片加滤镜 / 边框做成「绘本感」封面。
- 生成后立刻出现在儿童端书架；播放时先放父母原声，再接故事朗读。

### 5.6 家长控制
- **家长锁**：算术题每次随机出（原型里固定是 3×4），可选 Face ID（`LAContext`）。
- **每日时长**：前台计时，按时长计入配额，接近上限时温和提醒，超限后儿童端显示「今天的星星要睡觉啦」。
- **睡前时间（如 20:30）**：自动切到月光主题并强制护眼；**休眠锁定时间（如 21:30）**：只能继续当前哄睡，其他入口锁住。
- **分级**：2-4 / 4-6 / 6-8 岁作为参数传给故事和对话生成；屏蔽恐怖内容在后端做「关键词 + 规则」过滤（Mock 阶段也会实现）。
- **互动记录**：按时间倒序，支持按类型筛选。

### 5.7 三套主题
- 用 `Theme` 协议 + 3 套 Token（颜色、圆角 26/30/22pt、字体 SF Pro Rounded、吉祥物图）。
- 规则：白天用家长选的主题（毛绒 / 木作 / 月光），到 `bedtimeStart` 自动**渐变**成月光。原型的家长端**没有主题选择入口**，需要补上（放进家长控制页）。

### 5.8 iOS 交互规范落地
- 儿童端按钮最小 56×56pt、间距 ≥ 14pt，做成组件默认值；所有点击配轻柔触感（`UIImpactFeedbackGenerator(.soft)`）。
- 「零键盘」靠架构保证：儿童端模块里不允许出现 `TextField`。

---

## 6. 原型 / 方案中发现的歧义和缺口（需要你拍板）

| # | 问题 | 我的建议 |
|---|---|---|
| Q1 | **成长宝盒没进 MVP**，但首页有它的入口卡片，故事页有「收藏到成长宝盒 +1 星星」，家长端有「成长记忆」Tab | 做一个**精简版**：收藏 + 星星计数 + 收藏列表；周报和时间轴放二期 |
| Q2 | 三阶段时长写死（0–10 / 10–13 / 13–25 min），但原型又能切换「定时 N 分钟」 | 定时只控制**阶段三的时长**；阶段一、二跟着内容实际长度走，自动推进，也允许手动跳过 |
| Q3 | 晚安对话：方案写「轻声对话」，原型是 3 个预设按钮 | 语音和预设按钮都支持，固定 2–3 轮后自动进入哄睡 |
| Q4 | 「自动熄屏」iOS 做不到 | 改成「调暗 + 交还系统自动锁屏」（见 5.1） |
| Q5 | 每日时长：睡前陪伴算不算进配额？超限后还能哄睡吗？ | 睡前陪伴**不计入、也不受限**；限制只作用于故事和聊天 |
| Q6 | 账号体系：自建后端就需要登录，原型里没有 | 第一期用「设备匿名 ID + 本地家庭档案」，二期加手机号登录（国内要求实名） |
| Q7 | 只支持一个孩子（小橙子 4 岁）还是多孩？ | 数据模型按多孩设计，UI 先只做单孩 |
| Q8 | 最低 iOS 版本 | **iOS 17**（SwiftData、`@Observable`、Live Activity 交互按钮都要求 17） |
| Q9 | 美术资源：目前只有 3 张吉祥物图，缺图标、故事封面、绘本插画、白噪音和八音盒音频 | 我先用占位图和开源可商用音频（如 CC0）顶上，需要你们后续替换 |

---

## 7. 中国大陆合规要点（二期接入真实 AI 前必须完成）
- **声纹和儿童信息属于敏感个人信息**（《个人信息保护法》第 28、31 条）：需要单独同意、监护人同意，并有专门的《儿童个人信息保护规则》。
- **深度合成**（声音克隆）：按《互联网信息服务深度合成管理规定》做**算法备案**，合成内容要加标识；方案里「妈妈留在星星里的声音礼物」的定位正好符合「不欺骗」原则。
- **生成式 AI**：只能用**已备案**的大模型服务；内容安全要多层过滤（方案里已有规划）。
- **《未成年人网络保护条例》**：需要防沉迷时长管理（和家长控制对应）、未成年人模式。
- 数据存储在境内，录音样本删除可审计。

---

## 8. 环境约束 ⚠️
当前云端环境是 **Linux，没有 Xcode**：
- **FastAPI 后端**：可以在这里完整开发、测试、运行。
- **iOS 工程**：Swift 代码和 Xcode 工程可以在这里写，但**没法编译、运行或预览**。验证需要你本地的 Mac，或者在仓库里配 **GitHub Actions macOS Runner** 做 CI 编译（我可以顺手配好）。

---

## 9. 里程碑建议

```mermaid
flowchart LR
  M0["M0 骨架<br/>仓库结构 / CI / 主题 Token / 后端 Mock 层"] --> M1["M1 睡前陪伴<br/>音频引擎 / 三阶段 / Live Activity"]
  M1 --> M2["M2 AI 故事 + 聊聊吧"]
  M2 --> M3["M3 家长端<br/>家长锁 / 声音工坊 / 家庭工坊 / 控制"]
  M3 --> M4["M4 打磨<br/>主题自动切换 / 时长守护 / 联调测试"]
```

---

## 10. 还需要你确认
1. §6 里 Q1–Q9 的建议，有没有要改的？（特别是 **Q1 成长宝盒** 和 **Q5 时长规则**）
2. 你本地有没有 Mac 和 Xcode 来跑 iOS？需不需要我配 GitHub Actions 的 macOS 编译 CI？
3. Mock 放在哪里：放**后端**（App 一直走真实接口，后面最好切换）还是放**App 本地**（不启动后端也能跑）？我建议**两者都做**：App 有离线 Mock 开关，后端有 Mock Provider。
4. 仓库组织：建议 monorepo，`ios/` + `backend/` + `docs/`，可以吗？
