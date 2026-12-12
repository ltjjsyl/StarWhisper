# StarWhisper Backend (FastAPI)

晚安星语后端服务，严格实现 [docs/api-contract.md](../docs/api-contract.md)。

## 快速启动

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
uvicorn app.main:app --reload
```

访问 Swagger 文档：`http://localhost:8000/docs`

## 环境变量

见 `.env.example`：
- `DATABASE_URL`：默认 `sqlite:///./starwhisper.db`，生产可切 PostgreSQL
- `MEDIA_DIR`：上传照片与声纹样本存储目录，默认 `./media`
- `AI_PROVIDER`：默认 `mock`
- `MOCK_LATENCY`：异步任务模拟延迟（秒），测试时设为 `0`
- `TIMEZONE`：每日配额统计时区，默认 `Asia/Shanghai`

## 测试与检查

```bash
ruff check .
MOCK_LATENCY=0 pytest -q
```

## 语音克隆中间层与适配器切换

语音克隆 / 合成 / 销毁已统一收敛到 `app/providers/base.py` 的 `VoiceAdapter` 协议与 `app/providers/registry.py` 注册表，业务代码无需改动：

- **内置适配器**：
  - `VOICE_PROVIDER=mock`（默认）：Mock 克隆，合成返回 `null` 由 iOS 端侧 TTS 兜底
  - `VOICE_PROVIDER=dashscope`（别名 `aliyun`）：阿里云百炼（Model Studio）适配（`app/providers/voice/dashscope.py`），支持 **CosyVoice**（`cosyvoice-v3-flash` / `cosyvoice-v3-plus` / `cosyvoice-v3.5-plus`）与 **Qwen-Audio-TTS**（`qwen-audio-3.1-tts-plus` / `flash`）的音色复刻、状态轮询、非流式语音合成、自然语言语气指令与一键删除；自动拼接 3 句 WAV 样本并支持 `enable_aigc_tag` 隐性标识
  - `VOICE_PROVIDER=local_http`：通用自建本地 HTTP 适配器（`app/providers/voice/local_http.py`），通过 `LOCAL_VOICE_BASE_URL` 对接本地部署的 CosyVoice / Fish Speech / GPT-SoVITS 推理网关
- **新增云端或本地适配器**：
  1. 实现 `VoiceAdapter`（`clone_voice` / `synthesize` / `delete_voice`）；
  2. 在 `app/providers/registry.py` 调用 `register_voice_adapter("volcengine", VolcengineVoiceAdapter)`；
  3. 环境变量设置 `VOICE_PROVIDER=volcengine` 即可生效（不影响 `LLM_PROVIDER` 等其他能力）。

**上线前合规要求**：完成深度合成算法备案与生成内容标识、配置云端儿童内容安全审核、落实《儿童个人信息保护规则》与声纹单独同意留痕。
