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

## 二期接入真实 AI Provider

在 `app/providers/real/` 下实现 `app/providers/base.py` 中的 5 个 Protocol，并在 `app/providers/factory.py` 中注册：
- `LLMProvider`：通义千问 / 豆包（须使用已完成生成式 AI 备案的模型）
- `VoiceCloneProvider` & `TTSProvider`：火山引擎声音复刻 / 阿里 CosyVoice
- `ASRProvider`：端侧 `SFSpeechRecognizer` 优先，云端可选讯飞 / 火山 ASR
- `ImageProvider`：通义万相 / 即梦绘本风格化

**上线前合规要求**：完成深度合成算法备案与生成内容标识、配置云端儿童内容安全审核、落实《儿童个人信息保护规则》与声纹单独同意留痕。
