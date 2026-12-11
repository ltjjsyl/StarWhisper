# 晚安星语 · StarWhisper

> 「熟悉的声音是最好的安全感」—— 面向 2–8 岁儿童的 iOS 原生 AI 家庭语音陪伴 App。

单设备双端：**儿童端**（默认启动，零键盘、超大热区）+ **家长端**（算术题 / Face ID 家长锁）。

## 仓库结构

| 目录 | 内容 |
|---|---|
| [`ios/`](ios/) | SwiftUI App（iOS 17+）+ Live Activity / 灵动岛 Widget Extension，XcodeGen 生成工程 |
| [`backend/`](backend/) | FastAPI 后端，AI 能力通过 Provider 抽象层接入，第一期为 Mock |
| [`docs/`](docs/) | [需求分析与实现方案](docs/requirements-analysis.md)、[API 契约](docs/api-contract.md)、原型参考资料 |

## 快速开始

```bash
# 后端
cd backend && python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
uvicorn app.main:app --reload     # http://localhost:8000/docs

# iOS（需要 macOS + Xcode 15+）
brew install xcodegen
cd ios && xcodegen generate && open StarWhisper.xcodeproj
```

App 默认使用**离线 Mock**（不依赖后端即可完整体验）；在家长端「家长控制 → 开发者设置」关闭离线 Mock 并填写服务器地址即可对接后端。

## MVP 功能

- 🌙 睡前陪伴三阶段（听故事 → 晚安对话 → 哄睡渐弱），八音盒 / 雨声 / 海风混音，定时线性淡出，锁屏 Live Activity
- ✨ AI 故事生成（主角 × 心情 × 讲述声音，纯图标选择）
- 🎙️ 聊聊吧（端侧语音识别 + Mock 对话 + 内容安全过滤）
- 👩‍👧 声音工坊（随机授权口令 + 3 句引导朗读 + 一键销毁）
- 📸 家庭故事工坊（照片 + 原声开场 → 专属绘本）
- ⭐ 成长宝盒（精简版：收藏 + 星星）
- 🛡️ 家长控制（每日时长、睡前时间、适龄分级、审核、互动记录）
- 🎨 三套主题（月光绘本 / 毛绒云朵 / 自然木作），到睡前时间自动切换为月光护眼

## CI

`.github/workflows/ci.yml`：后端 ruff + pytest（Ubuntu）；iOS XcodeGen + xcodebuild test（macOS Runner）。

## 二期

接入真实 AI 服务（大模型 / ASR / TTS / 声音复刻 / 文生图）前，需完成算法备案、深度合成标识、儿童个人信息保护规则等合规事项，详见 [需求分析 §7](docs/requirements-analysis.md)。
