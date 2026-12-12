import io
import json
import wave
from pathlib import Path

import httpx
import pytest

from app.providers.base import VoiceCloneRequest
from app.providers.registry import get_voice_adapter
from app.providers.voice.dashscope import DashScopeVoiceAdapter, _merge_wav_or_pick_longest


def _make_wav(path: Path, frames: bytes) -> Path:
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(16000)
        wf.writeframes(frames)
    return path


def test_merge_wav_concatenates_three_samples(tmp_path: Path):
    s1 = _make_wav(tmp_path / "s1.wav", b"\x00\x01" * 1600)
    s2 = _make_wav(tmp_path / "s2.wav", b"\x00\x02" * 1600)
    s3 = _make_wav(tmp_path / "s3.wav", b"\x00\x03" * 1600)

    merged, mime = _merge_wav_or_pick_longest([str(s1), str(s2), str(s3)])
    assert mime == "audio/wav"
    with wave.open(io.BytesIO(merged), "rb") as wf:
        assert wf.getnframes() == 1600 * 3


def test_dashscope_adapter_full_lifecycle(tmp_path: Path):
    s1 = _make_wav(tmp_path / "s1.wav", b"\x00\x01" * 800)
    s2 = _make_wav(tmp_path / "s2.wav", b"\x00\x02" * 800)
    s3 = _make_wav(tmp_path / "s3.wav", b"\x00\x03" * 800)

    calls: list[tuple[str, dict]] = []
    poll_count = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal poll_count
        assert request.headers["Authorization"] == "Bearer sk-test-key"
        body = json.loads(request.content.decode("utf-8"))
        calls.append((request.url.path, body))

        if request.url.path == "/api/v1/services/audio/tts/customization":
            action = body["input"]["action"]
            if action == "create_voice":
                assert body["model"] == "voice-enrollment"
                assert body["input"]["target_model"] == "cosyvoice-v3-flash"
                assert body["input"]["audio"].startswith("data:audio/wav;base64,")
                return httpx.Response(
                    200,
                    json={"output": {"voice_id": "cosyvoice-v3-flash-swvoice-abc123"}},
                )
            if action == "query_voice":
                poll_count += 1
                status = "DEPLOYING" if poll_count == 1 else "OK"
                return httpx.Response(200, json={"output": {"status": status}})
            if action == "delete_voice":
                return httpx.Response(200, json={"output": {}})

        if request.url.path == "/api/v1/services/audio/tts/SpeechSynthesizer":
            assert body["model"] == "cosyvoice-v3-flash"
            assert body["input"]["voice"] == "cosyvoice-v3-flash-swvoice-abc123"
            assert body["input"]["enable_aigc_tag"] is True
            return httpx.Response(
                200,
                json={
                    "output": {
                        "audio": {"url": "https://dashscope.oss-cn-beijing.aliyuncs.com/out.mp3"},
                        "finish_reason": "stop",
                    }
                },
            )
        return httpx.Response(404)

    client = httpx.Client(transport=httpx.MockTransport(handler))
    adapter = DashScopeVoiceAdapter(
        api_key="sk-test-key",
        workspace_id="ws123",
        model="cosyvoice-v3-flash",
        poll_interval=0.0,
        client=client,
    )
    assert adapter.base_url == "https://ws123.cn-beijing.maas.aliyuncs.com"

    res = adapter.clone_voice(
        VoiceCloneRequest(
            voice_id="v_mom",
            role="妈妈",
            style="温柔哄睡",
            sample_paths=[str(s1), str(s2), str(s3)],
        )
    )
    assert res.provider_name == "dashscope"
    assert res.provider_voice_id == "cosyvoice-v3-flash-swvoice-abc123"
    assert poll_count == 2

    synth = adapter.synthesize(
        text="小橙子晚安呀",
        provider_voice_id=res.provider_voice_id,
        style="温柔哄睡",
    )
    assert synth is not None
    assert synth.audio_url == "https://dashscope.oss-cn-beijing.aliyuncs.com/out.mp3"
    assert synth.content_type == "audio/mpeg"

    adapter.delete_voice(res.provider_voice_id)
    assert calls[-1][1]["input"]["action"] == "delete_voice"


def test_dashscope_qwen_audio_instruction_and_undeployed_error(tmp_path: Path):
    s1 = _make_wav(tmp_path / "s1.wav", b"\x00\x01" * 400)

    def handler(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content.decode("utf-8"))
        if request.url.path.endswith("/customization"):
            action = body["input"]["action"]
            if action == "create_voice":
                return httpx.Response(200, json={"output": {"voice_id": "qwen-v1"}})
            if action == "query_voice":
                return httpx.Response(200, json={"output": {"status": "UNDEPLOYED"}})
        if request.url.path.endswith("/SpeechSynthesizer"):
            assert "温柔" in body["input"]["instruction"]
            assert "enable_aigc_tag" not in body["input"]
            return httpx.Response(
                200,
                json={"output": {"audio": {"url": "https://example.com/qwen.mp3"}}},
            )
        return httpx.Response(404)

    adapter = DashScopeVoiceAdapter(
        api_key="sk-test",
        model="qwen-audio-3.1-tts-plus",
        poll_interval=0.0,
        client=httpx.Client(transport=httpx.MockTransport(handler)),
    )
    assert adapter.base_url == "https://dashscope.aliyuncs.com"

    with pytest.raises(RuntimeError, match="UNDEPLOYED"):
        adapter.clone_voice(
            VoiceCloneRequest(voice_id="v_1", role="妈妈", style="温柔哄睡", sample_paths=[str(s1)])
        )

    synth = adapter.synthesize(text="晚安", provider_voice_id="qwen-v1", style="温柔哄睡")
    assert synth is not None and synth.audio_url == "https://example.com/qwen.mp3"


def test_dashscope_registered_in_registry():
    assert get_voice_adapter("dashscope").name == "dashscope"
    assert get_voice_adapter("aliyun").name == "dashscope"
