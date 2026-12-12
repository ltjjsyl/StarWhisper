import json
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

from app.config import settings
from app.providers.base import SynthesizeResult, VoiceCloneRequest, VoiceCloneResult
from app.providers.registry import register_voice_adapter
from app.providers.voice.local_http import LocalHTTPVoiceAdapter


def _hdr(device: str = "dev-mw") -> dict[str, str]:
    return {"X-Device-Id": device}


def test_custom_voice_adapter_plug_and_play(client: TestClient, monkeypatch: pytest.MonkeyPatch):
    events: list[tuple[str, object]] = []

    class FakeCloudAdapter:
        name = "fake_cloud"

        def clone_voice(self, req: VoiceCloneRequest) -> VoiceCloneResult:
            events.append(("clone", req.sample_texts))
            return VoiceCloneResult(
                provider_name=self.name,
                provider_voice_id=f"cloud_spk_{req.voice_id}",
            )

        def synthesize(
            self, *, text: str, provider_voice_id: str, style: str = ""
        ) -> SynthesizeResult | None:
            events.append(("synth", provider_voice_id, text[:8]))
            return SynthesizeResult(audio_url=f"/api/v1/media/tts/{provider_voice_id}.wav")

        def delete_voice(self, provider_voice_id: str) -> None:
            events.append(("delete", provider_voice_id))

    register_voice_adapter("fake_cloud", FakeCloudAdapter)
    monkeypatch.setattr(settings, "voice_provider", "fake_cloud")

    client.post("/api/v1/bootstrap", headers=_hdr())
    phrase = client.post("/api/v1/voices/consent-phrase", headers=_hdr()).json()

    r = client.post(
        "/api/v1/voices",
        headers=_hdr(),
        data={
            "role": "爷爷",
            "style": "温柔哄睡",
            "phraseId": phrase["phraseId"],
            "consentAgreed": "true",
            "sampleTexts": json.dumps(["第一句", "第二句", "第三句"]),
        },
        files=[
            ("consentAudio", ("consent.wav", b"RIFF0", "audio/wav")),
            ("samples", ("s1.wav", b"RIFF1", "audio/wav")),
            ("samples", ("s2.wav", b"RIFF2", "audio/wav")),
            ("samples", ("s3.wav", b"RIFF3", "audio/wav")),
        ],
    )
    assert r.status_code == 202
    job = client.get(f"/api/v1/jobs/{r.json()['id']}", headers=_hdr()).json()
    assert job["status"] == "succeeded"
    voice_id = job["resultId"]

    # Verify sample_texts were forwarded to the adapter
    assert events[0] == ("clone", ["第一句", "第二句", "第三句"])

    # Verify VoiceOut exposes providerName
    voices = client.get("/api/v1/voices", headers=_hdr()).json()
    cloned = next(v for v in voices if v["id"] == voice_id)
    assert cloned["providerName"] == "fake_cloud"

    # Verify /synthesize routes through FakeCloudAdapter using persisted provider_voice_id
    synth = client.post(
        f"/api/v1/voices/{voice_id}/synthesize",
        headers=_hdr(),
        json={"text": "宝贝晚安"},
    ).json()
    assert synth["providerName"] == "fake_cloud"
    assert synth["audioUrl"] == f"/api/v1/media/tts/cloud_spk_{voice_id}.wav"

    # Verify story generation also routes TTS through the voice's own provider
    story = client.post(
        "/api/v1/stories/generate",
        headers=_hdr(),
        json={"hero": "小恐龙", "mood": "困困的", "voiceId": voice_id},
    ).json()
    assert story["audioUrl"] == f"/api/v1/media/tts/cloud_spk_{voice_id}.wav"

    # Verify DELETE propagates provider_voice_id cleanup to adapter
    assert client.delete(f"/api/v1/voices/{voice_id}", headers=_hdr()).status_code == 204
    assert ("delete", f"cloud_spk_{voice_id}") in events


def test_local_http_voice_adapter_roundtrip(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    monkeypatch.setattr(settings, "media_dir", str(tmp_path / "media"))
    sample_file = tmp_path / "s1.wav"
    sample_file.write_bytes(b"RIFFsample")

    seen: list[tuple[str, str]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append((request.method, request.url.path))
        if request.url.path == "/v1/voices/clone":
            return httpx.Response(200, json={"providerVoiceId": "local_spk_42"})
        if request.url.path == "/v1/voices/synthesize":
            return httpx.Response(200, content=b"RIFFsynthwav", headers={"content-type": "audio/wav"})
        if request.url.path == "/v1/voices/local_spk_42":
            return httpx.Response(204)
        return httpx.Response(404)

    http_client = httpx.Client(transport=httpx.MockTransport(handler))
    adapter = LocalHTTPVoiceAdapter(base_url="http://local.voice", client=http_client)

    res = adapter.clone_voice(
        VoiceCloneRequest(
            voice_id="v_1",
            role="妈妈",
            style="温柔哄睡",
            sample_paths=[str(sample_file)],
            sample_texts=["晚安"],
        )
    )
    assert res.provider_name == "local_http"
    assert res.provider_voice_id == "local_spk_42"

    synth = adapter.synthesize(text="晚安宝贝", provider_voice_id="local_spk_42")
    assert synth is not None
    assert synth.audio_url is not None and synth.audio_url.startswith("/api/v1/media/tts/")
    rel = synth.audio_url.removeprefix("/api/v1/media/")
    assert (settings.media_path / rel).read_bytes() == b"RIFFsynthwav"

    adapter.delete_voice("local_spk_42")
    assert seen == [
        ("POST", "/v1/voices/clone"),
        ("POST", "/v1/voices/synthesize"),
        ("DELETE", "/v1/voices/local_spk_42"),
    ]
