import base64
import io
import mimetypes
import re
import time
import wave
from pathlib import Path

import httpx

from app.config import settings
from app.providers.base import SynthesizeResult, VoiceCloneRequest, VoiceCloneResult

STYLE_INSTRUCTIONS: dict[str, str] = {
    "温柔哄睡": "请用温柔、缓慢、轻声细语的睡前哄睡语气朗读，语调柔和安抚。",
    "活泼绘本": "请用亲切、生动、富有童趣的绘本讲故事语气朗读。",
    "暖心童谣": "请用温暖慈爱、舒缓有节奏感的语气朗读。",
    "幽默冒险": "请用轻松愉快、带一点好奇与幽默感的讲故事语气朗读。",
}

AIGC_TAG_MODELS = ("cosyvoice-v3-flash", "cosyvoice-v3-plus", "cosyvoice-v2")
INSTRUCTION_SUPPORTED_PREFIXES = ("qwen-audio-3.", "cosyvoice-v3.5-")


def _sanitize_prefix(prefix: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9]", "", prefix or "")
    return (cleaned or "swvoice")[:10]


def _merge_wav_or_pick_longest(sample_paths: list[str]) -> tuple[bytes, str]:
    """Concatenate compatible PCM WAV samples so 3 short sentences satisfy DashScope's >=5s guideline.

    Falls back to the largest sample file if inputs are non-WAV or have mismatched audio params.
    """
    existing = [Path(p) for p in sample_paths if Path(p).is_file()]
    if not existing:
        raise ValueError("未找到可用的录音样本文件。")

    if len(existing) > 1 and all(p.suffix.lower() == ".wav" for p in existing):
        try:
            frames: list[bytes] = []
            params = None
            for p in existing:
                with wave.open(str(p), "rb") as wf:
                    cur = (wf.getnchannels(), wf.getsampwidth(), wf.getframerate())
                    if params is None:
                        params = cur
                    elif cur != params:
                        raise ValueError("mismatched wav params")
                    frames.append(wf.readframes(wf.getnframes()))
            if params is not None and frames:
                buf = io.BytesIO()
                with wave.open(buf, "wb") as out:
                    out.setnchannels(params[0])
                    out.setsampwidth(params[1])
                    out.setframerate(params[2])
                    out.writeframes(b"".join(frames))
                return buf.getvalue(), "audio/wav"
        except Exception:
            pass

    best = max(existing, key=lambda p: p.stat().st_size)
    mime, _ = mimetypes.guess_type(best.name)
    return best.read_bytes(), mime or "audio/wav"


class DashScopeVoiceAdapter:
    """Alibaba Cloud Model Studio (百炼 / DashScope) VoiceAdapter.

    Supports both Qwen-Audio-TTS (e.g. qwen-audio-3.1-tts-plus / flash) and
    CosyVoice (e.g. cosyvoice-v3-flash / cosyvoice-v3-plus / cosyvoice-v3.5-plus)
    via the official HTTP APIs:
      - Voice enrollment: POST /api/v1/services/audio/tts/customization
      - Speech synthesis: POST /api/v1/services/audio/tts/SpeechSynthesizer
    """

    name = "dashscope"

    def __init__(
        self,
        *,
        api_key: str | None = None,
        workspace_id: str | None = None,
        region: str | None = None,
        base_url: str | None = None,
        model: str | None = None,
        prefix: str | None = None,
        audio_format: str | None = None,
        sample_rate: int | None = None,
        enable_aigc_tag: bool | None = None,
        poll_interval: float | None = None,
        poll_timeout: float | None = None,
        timeout: float | None = None,
        client: httpx.Client | None = None,
    ) -> None:
        self.api_key = api_key if api_key is not None else settings.dashscope_api_key
        self.workspace_id = workspace_id if workspace_id is not None else settings.dashscope_workspace_id
        self.region = region or settings.dashscope_region
        self._explicit_base_url = base_url if base_url is not None else settings.dashscope_base_url
        self.model = model or settings.dashscope_voice_model
        self.prefix = _sanitize_prefix(prefix or settings.dashscope_voice_prefix)
        self.audio_format = audio_format or settings.dashscope_audio_format
        self.sample_rate = sample_rate or settings.dashscope_sample_rate
        self.enable_aigc_tag = (
            enable_aigc_tag if enable_aigc_tag is not None else settings.dashscope_enable_aigc_tag
        )
        self.poll_interval = poll_interval if poll_interval is not None else settings.dashscope_poll_interval
        self.poll_timeout = poll_timeout if poll_timeout is not None else settings.dashscope_poll_timeout
        self.timeout = timeout if timeout is not None else settings.dashscope_timeout
        self._client = client

    @property
    def base_url(self) -> str:
        if self._explicit_base_url:
            return self._explicit_base_url.rstrip("/")
        if self.workspace_id:
            return f"https://{self.workspace_id}.{self.region}.maas.aliyuncs.com"
        if self.region == "ap-southeast-1":
            return "https://dashscope-intl.aliyuncs.com"
        return "https://dashscope.aliyuncs.com"

    def _headers(self) -> dict[str, str]:
        if not self.api_key:
            raise RuntimeError("未配置 DASHSCOPE_API_KEY，无法调用阿里云百炼语音服务。")
        return {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }

    def _get_client(self) -> httpx.Client:
        if self._client is not None:
            return self._client
        return httpx.Client(timeout=self.timeout)

    def _customization_url(self) -> str:
        return f"{self.base_url}/api/v1/services/audio/tts/customization"

    def _synthesizer_url(self) -> str:
        return f"{self.base_url}/api/v1/services/audio/tts/SpeechSynthesizer"

    def clone_voice(self, req: VoiceCloneRequest) -> VoiceCloneResult:
        audio_bytes, mime = _merge_wav_or_pick_longest(req.sample_paths)
        data_uri = f"data:{mime};base64,{base64.b64encode(audio_bytes).decode('ascii')}"

        payload = {
            "model": "voice-enrollment",
            "input": {
                "action": "create_voice",
                "target_model": self.model,
                "prefix": self.prefix,
                "audio": data_uri,
                "language_hints": ["zh"],
            },
        }

        client = self._get_client()
        should_close = self._client is None
        try:
            resp = client.post(self._customization_url(), headers=self._headers(), json=payload)
            resp.raise_for_status()
            body = resp.json()
            provider_voice_id = (body.get("output") or {}).get("voice_id")
            if not provider_voice_id:
                raise RuntimeError(f"百炼创建音色未返回 voice_id：{body}")

            self._wait_until_ready(client, provider_voice_id)
            return VoiceCloneResult(
                provider_name=self.name,
                provider_voice_id=provider_voice_id,
                metadata={"target_model": self.model},
            )
        finally:
            if should_close:
                client.close()

    def _wait_until_ready(self, client: httpx.Client, provider_voice_id: str) -> None:
        deadline = time.monotonic() + self.poll_timeout
        while True:
            resp = client.post(
                self._customization_url(),
                headers=self._headers(),
                json={
                    "model": "voice-enrollment",
                    "input": {"action": "query_voice", "voice_id": provider_voice_id},
                },
            )
            resp.raise_for_status()
            status = ((resp.json().get("output") or {}).get("status") or "").upper()
            if status == "OK":
                return
            if status == "UNDEPLOYED":
                raise RuntimeError("百炼音色复刻审核未通过（status=UNDEPLOYED），请更换清晰人声重试。")
            if time.monotonic() >= deadline:
                raise TimeoutError(f"百炼音色复刻等待超时（当前状态：{status or 'UNKNOWN'}）。")
            if self.poll_interval > 0:
                time.sleep(self.poll_interval)

    def synthesize(
        self,
        *,
        text: str,
        provider_voice_id: str,
        style: str = "",
    ) -> SynthesizeResult | None:
        input_obj: dict[str, object] = {
            "text": text,
            "voice": provider_voice_id,
            "format": self.audio_format,
            "sample_rate": self.sample_rate,
            "language_hints": ["zh"],
        }
        if self.enable_aigc_tag and self.model in AIGC_TAG_MODELS:
            input_obj["enable_aigc_tag"] = True
        if style and self.model.startswith(INSTRUCTION_SUPPORTED_PREFIXES):
            instr = STYLE_INSTRUCTIONS.get(style)
            if instr:
                input_obj["instruction"] = instr

        client = self._get_client()
        should_close = self._client is None
        try:
            resp = client.post(
                self._synthesizer_url(),
                headers=self._headers(),
                json={"model": self.model, "input": input_obj},
            )
            resp.raise_for_status()
            audio = ((resp.json().get("output") or {}).get("audio")) or {}
            audio_url = audio.get("url")
            if not audio_url:
                return None
            content_type = "audio/mpeg" if self.audio_format == "mp3" else f"audio/{self.audio_format}"
            return SynthesizeResult(audio_url=audio_url, content_type=content_type)
        finally:
            if should_close:
                client.close()

    def delete_voice(self, provider_voice_id: str) -> None:
        client = self._get_client()
        should_close = self._client is None
        try:
            resp = client.post(
                self._customization_url(),
                headers=self._headers(),
                json={
                    "model": "voice-enrollment",
                    "input": {"action": "delete_voice", "voice_id": provider_voice_id},
                },
            )
            if resp.status_code not in (200, 204, 404):
                resp.raise_for_status()
        finally:
            if should_close:
                client.close()
