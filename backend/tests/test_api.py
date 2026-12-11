from fastapi.testclient import TestClient


def _hdr(device: str = "dev-1") -> dict[str, str]:
    return {"X-Device-Id": device}


def test_health_and_missing_device_header(client: TestClient):
    r = client.get("/api/v1/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok", "provider": "mock"}

    r2 = client.post("/api/v1/bootstrap")
    assert r2.status_code == 401
    assert r2.json()["error"]["code"] == "missing_device_id"


def test_bootstrap_idempotent_and_family_isolation(client: TestClient):
    r1 = client.post("/api/v1/bootstrap", headers=_hdr("dev-a"), json={"childName": "小星星", "childAge": 5})
    assert r1.status_code == 200
    snap1 = r1.json()
    assert snap1["child"]["name"] == "小星星"
    assert snap1["child"]["age"] == 5
    assert len(snap1["voices"]) == 3
    assert len(snap1["familyStories"]) == 2
    assert snap1["controls"]["dayTheme"] == "moonlit"

    # Idempotent second call
    r2 = client.post("/api/v1/bootstrap", headers=_hdr("dev-a"))
    assert r2.status_code == 200
    assert r2.json()["child"]["id"] == snap1["child"]["id"]

    # Another device is isolated
    r3 = client.post("/api/v1/bootstrap", headers=_hdr("dev-b"))
    assert r3.status_code == 200
    assert r3.json()["child"]["id"] != snap1["child"]["id"]
    assert r3.json()["child"]["name"] == "小橙子"


def test_story_generation_review_and_favorite(client: TestClient):
    snap = client.post("/api/v1/bootstrap", headers=_hdr()).json()
    voice_id = snap["voices"][0]["id"]
    initial_stars = snap["child"]["starsCount"]

    # Normal story generation
    r = client.post(
        "/api/v1/stories/generate",
        headers=_hdr(),
        json={"hero": "小恐龙", "mood": "困困的", "voiceId": voice_id},
    )
    assert r.status_code == 200
    story = r.json()
    assert story["reviewStatus"] == "approved"
    assert "小恐龙" in story["title"]

    # Favorite is idempotent and adds +1 star once
    fav1 = client.post(f"/api/v1/stories/{story['id']}/favorite", headers=_hdr())
    assert fav1.status_code == 200
    assert fav1.json()["child"]["starsCount"] == initial_stars + 1

    fav2 = client.post(f"/api/v1/stories/{story['id']}/favorite", headers=_hdr())
    assert fav2.status_code == 200
    assert fav2.json()["child"]["starsCount"] == initial_stars + 1

    # Enable parent review
    client.put("/api/v1/controls", headers=_hdr(), json={"reviewNewStories": True})
    pending = client.post(
        "/api/v1/stories/generate",
        headers=_hdr(),
        json={"hero": "小兔子", "mood": "开心", "voiceId": voice_id},
    ).json()
    assert pending["reviewStatus"] == "pending"

    listed = client.get("/api/v1/stories?reviewStatus=pending", headers=_hdr()).json()
    assert len(listed) == 1 and listed[0]["id"] == pending["id"]

    approved = client.post(
        f"/api/v1/stories/{pending['id']}/review",
        headers=_hdr(),
        json={"approve": True},
    ).json()
    assert approved["reviewStatus"] == "approved"


def test_chat_canned_and_safety_filter(client: TestClient):
    snap = client.post("/api/v1/bootstrap", headers=_hdr()).json()
    stars0 = snap["child"]["starsCount"]

    r = client.post(
        "/api/v1/chat/turn",
        headers=_hdr(),
        json={"text": "为什么月亮跟着我走？", "context": "chat"},
    )
    assert r.status_code == 200
    data = r.json()
    assert data["safe"] is True
    assert "月亮" in data["reply"]
    assert data["child"]["starsCount"] == stars0 + 1

    # Unsafe input blocked
    r_bad = client.post(
        "/api/v1/chat/turn",
        headers=_hdr(),
        json={"text": "讲一个恐怖的鬼故事", "context": "chat"},
    )
    assert r_bad.status_code == 200
    assert r_bad.json()["safe"] is False
    assert r_bad.json()["mood"] == "安全守护"


def test_voice_clone_flow_and_validations(client: TestClient):
    client.post("/api/v1/bootstrap", headers=_hdr()).json()
    phrase = client.post("/api/v1/voices/consent-phrase", headers=_hdr()).json()
    assert "phraseId" in phrase

    # Only 2 samples -> 400
    r_bad = client.post(
        "/api/v1/voices",
        headers=_hdr(),
        data={"role": "爷爷", "style": "温柔哄睡", "phraseId": phrase["phraseId"], "consentAgreed": "true"},
        files=[
            ("consentAudio", ("consent.wav", b"RIFFfakeaudio", "audio/wav")),
            ("samples", ("s1.wav", b"RIFF1", "audio/wav")),
            ("samples", ("s2.wav", b"RIFF2", "audio/wav")),
        ],
    )
    assert r_bad.status_code == 400
    assert r_bad.json()["error"]["code"] == "invalid_sample_count"

    # Valid 3 samples -> 202 + job succeeds
    r_ok = client.post(
        "/api/v1/voices",
        headers=_hdr(),
        data={"role": "爷爷", "style": "温柔哄睡", "phraseId": phrase["phraseId"], "consentAgreed": "true"},
        files=[
            ("consentAudio", ("consent.wav", b"RIFFfakeaudio", "audio/wav")),
            ("samples", ("s1.wav", b"RIFF1", "audio/wav")),
            ("samples", ("s2.wav", b"RIFF2", "audio/wav")),
            ("samples", ("s3.wav", b"RIFF3", "audio/wav")),
        ],
    )
    assert r_ok.status_code == 202
    job = r_ok.json()
    job_status = client.get(f"/api/v1/jobs/{job['id']}", headers=_hdr()).json()
    assert job_status["status"] == "succeeded"
    new_voice_id = job_status["resultId"]

    # Reusing the same consent phrase fails
    r_reuse = client.post(
        "/api/v1/voices",
        headers=_hdr(),
        data={"role": "外婆", "style": "温柔哄睡", "phraseId": phrase["phraseId"], "consentAgreed": "true"},
        files=[
            ("consentAudio", ("consent.wav", b"RIFFfakeaudio", "audio/wav")),
            ("samples", ("s1.wav", b"RIFF1", "audio/wav")),
            ("samples", ("s2.wav", b"RIFF2", "audio/wav")),
            ("samples", ("s3.wav", b"RIFF3", "audio/wav")),
        ],
    )
    assert r_reuse.status_code == 400
    assert r_reuse.json()["error"]["code"] == "consent_phrase_used"

    # Set default & delete
    patched = client.patch(f"/api/v1/voices/{new_voice_id}", headers=_hdr(), json={"isDefault": True}).json()
    assert patched["isDefault"] is True

    # Delete down to 1 voice, then deleting last returns 409
    all_ids = [v["id"] for v in client.get("/api/v1/voices", headers=_hdr()).json()]
    assert len(all_ids) == 4
    for vid in all_ids[:-1]:
        assert client.delete(f"/api/v1/voices/{vid}", headers=_hdr()).status_code == 204
    assert client.delete(f"/api/v1/voices/{all_ids[-1]}", headers=_hdr()).status_code == 409


def test_family_story_upload_and_media(client: TestClient):
    snap = client.post("/api/v1/bootstrap", headers=_hdr()).json()
    voice_id = snap["voices"][0]["id"]

    r = client.post(
        "/api/v1/family-stories",
        headers=_hdr(),
        data={"topic": "周末第一次去海边捡贝壳", "voiceId": voice_id},
        files=[
            ("photo", ("beach.jpg", b"\xff\xd8\xff\xe0fakejpg", "image/jpeg")),
            ("voiceNote", ("intro.m4a", b"fakem4a", "audio/mp4")),
        ],
    )
    assert r.status_code == 202
    job = client.get(f"/api/v1/jobs/{r.json()['id']}", headers=_hdr()).json()
    assert job["status"] == "succeeded"

    stories = client.get("/api/v1/family-stories", headers=_hdr()).json()
    created = next(s for s in stories if s["id"] == job["resultId"])
    assert created["title"] == "周末第一次去海边捡贝壳"
    assert created["voiceNoteUrl"] is not None

    # Media endpoint serves both uploaded and seed assets
    assert client.get(created["photoUrl"]).status_code == 200
    assert client.get("/api/v1/media/seed/zoo.jpg").status_code == 200


def test_quota_enforcement_and_bedtime_exemption(client: TestClient):
    snap = client.post("/api/v1/bootstrap", headers=_hdr()).json()
    voice_id = snap["voices"][0]["id"]

    # Set daily limit to 15 min and report 15 min used
    client.put("/api/v1/controls", headers=_hdr(), json={"dailyLimitMin": 15})
    ctl = client.post("/api/v1/usage", headers=_hdr(), json={"minutes": 15, "feature": "story"}).json()
    assert ctl["usedTodayMin"] == 15

    # Story & chat blocked with 429
    r_story = client.post(
        "/api/v1/stories/generate",
        headers=_hdr(),
        json={"hero": "小猫咪", "mood": "好奇", "voiceId": voice_id},
    )
    assert r_story.status_code == 429
    assert r_story.json()["error"]["code"] == "daily_limit_reached"

    r_chat = client.post(
        "/api/v1/chat/turn",
        headers=_hdr(),
        json={"text": "你好", "context": "chat"},
    )
    assert r_chat.status_code == 429

    # Bedtime goodnight chat is STILL allowed!
    r_gn = client.post(
        "/api/v1/chat/turn",
        headers=_hdr(),
        json={"text": "想要抱抱", "context": "goodnight"},
    )
    assert r_gn.status_code == 200
    assert r_gn.json()["safe"] is True


def test_logs_and_controls_update(client: TestClient):
    client.post("/api/v1/bootstrap", headers=_hdr())
    ctl = client.put(
        "/api/v1/controls",
        headers=_hdr(),
        json={"dayTheme": "nordic", "ageGroup": "6-8", "bedtimeStart": "20:00"},
    ).json()
    assert ctl["dayTheme"] == "nordic"
    assert ctl["ageGroup"] == "6-8"

    r_log = client.post(
        "/api/v1/logs",
        headers=_hdr(),
        json={"type": "bedtime", "detail": "完成睡前三阶段陪伴", "mood": "情绪平稳"},
    )
    assert r_log.status_code == 200

    bedtime_logs = client.get("/api/v1/logs?type=bedtime", headers=_hdr()).json()
    assert len(bedtime_logs) >= 2
    assert all(item["type"] == "bedtime" for item in bedtime_logs)
