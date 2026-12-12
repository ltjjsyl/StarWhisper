import uuid
from pathlib import Path

import httpx

from app.config import settings
from app.providers.base import SynthesizeResult, VoiceCloneRequest, VoiceCloneResult


class LocalHTTPVoiceAdapter:
    """Generic HTTP adapter for self-hosted local voice cloning & TTS engines
    (e.g. CosyVoice, Fish Speech, GPT-SoVITS wrapped behind a thin HTTP server).

    Expected local service contract:
      POST {base_url}/v1/voices/clone
        multipart: voice_id, role, style, sample_texts (repeated), samples (repeated files)
        -> 200 JSON {"providerVoiceId": "..."}
      POST {base_url}/v1/voices/synthesize
        JSON {"text": "...", "providerVoiceId": "...", "style": "..."}
        -> 200 audio/wav (or audio/mpeg) binary body
      DELETE {base_url}/v1/voices/{provider_voice_id}
        -> 200/204
    """

    name = "local_http"

    def __init__(
        self,
        base_url: str | None = None,
        timeout: float | None = None,
        client: httpx.Client | None = None,
    ) -> None:
        self.base_url = (base_url or settings.local_voice_base_url).rstrip("/")
        self.timeout = timeout if timeout is not None else settings.local_voice_timeout
        self._client = client

    def _get_client(self) -> httpx.Client:
        if self._client is not None:
            return self._client
        return httpx.Client(timeout=self.timeout)

    def clone_voice(self, req: VoiceCloneRequest) -> VoiceCloneResult:
        files: list[tuple[str, tuple[str, bytes, str]]] = []
        for idx, path_str in enumerate(req.sample_paths, start=1):
            p = Path(path_str)
            files.append(("samples", (p.name or f"sample_{idx}.wav", p.read_bytes(), "audio/wav")))

        data: dict[str, str | list[str]] = {
            "voice_id": req.voice_id,
            "role": req.role,
            "style": req.style,
        }
        if req.sample_texts:
            data["sample_texts"] = req.sample_texts

        client = self._get_client()
        should_close = self._client is None
        try:
            resp = client.post(f"{self.base_url}/v1/voices/clone", data=data, files=files)
            resp.raise_for_status()
            payload = resp.json()
            pv_id = payload.get("providerVoiceId") or payload.get("provider_voice_id") or req.voice_id
            return VoiceCloneResult(
                provider_name=self.name,
                provider_voice_id=str(pv_id),
                metadata={"endpoint": self.base_url},
            )
        finally:
            if should_close:
                client.close()

    def synthesize(
        self,
        *,
        text: str,
        provider_voice_id: str,
        style: str = "",
    ) -> SynthesizeResult | None:
        client = self._get_client()
        should_close = self._client is None
        try:
            resp = client.post(
                f"{self.base_url}/v1/voices/synthesize",
                json={"text": text, "providerVoiceId": provider_voice_id, "style": style},
            )
            resp.raise_for_status()
            content_type = resp.headers.get("content-type", "audio/wav").split(";")[0].strip()
            ext = ".mp3" if "mpeg" in content_type or "mp3" in content_type else ".wav"
            tts_dir = settings.media_path / "tts"
            tts_dir.mkdir(parents=True, exist_ok=True)
            filename = f"{uuid.uuid4().hex[:12]}{ext}"
            (tts_dir / filename).write_bytes(resp.content)
            return SynthesizeResult(
                audio_url=f"/api/v1/media/tts/{filename}",
                content_type=content_type,
            )
        finally:
            if should_close:
                client.close()

    def delete_voice(self, provider_voice_id: str) -> None:
        client = self._get_client()
        should_close = self._client is None
        try:
            resp = client.delete(f"{self.base_url}/v1/voices/{provider_voice_id}")
            if resp.status_code not in (200, 204, 404):
                resp.raise_for_status()
        finally:
            if should_close:
                client.close()
