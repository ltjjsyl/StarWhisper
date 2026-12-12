# StarWhisper API Contract v1

Base URL: `{host}/api/v1` · JSON · UTF-8 · field names **camelCase** · timestamps ISO-8601 UTC strings · ids are strings (`prefix_<uuid4hex12>`).

## Auth (MVP)
Anonymous device identity. Every request carries header `X-Device-Id: <uuid>`.
First call `POST /bootstrap` creates (idempotently) a Family + one Child + default ParentControls + 3 seeded demo voices (妈妈/爸爸/奶奶) + 2 seeded family stories, and returns the full snapshot. All other endpoints scope to the family of that device. Missing header → `401 {"error":{"code":"missing_device_id","message":"..."}}`.

## Error shape
`{"error": {"code": "snake_case", "message": "人类可读中文"}}` with proper HTTP status (400/401/403/404/409/422/429).

## Enums
- `ageGroup`: `"2-4" | "4-6" | "6-8"`
- `theme`: `"moonlit" | "plush" | "nordic"`
- `voiceRole`: `"妈妈"|"爸爸"|"爷爷"|"奶奶"|"外公"|"外婆"|"其他"`
- `voiceStatus`: `"processing" | "ready" | "failed"`
- `reviewStatus`: `"approved" | "pending" | "rejected"`
- `jobStatus`: `"queued" | "running" | "succeeded" | "failed"`
- `logType`: `"bedtime" | "story" | "chat" | "familyStory" | "voice" | "control"`
- `hero`: `"小恐龙"|"小兔子"|"宇航员"|"小猫咪"`
- `mood`: `"开心"|"想抱抱"|"好奇"|"困困的"`

## Models
```jsonc
Child        { "id", "name": "小橙子", "age": 4, "starsCount": 18 }
Voice        { "id", "name": "妈妈的声音", "role": "妈妈", "style": "温柔哄睡", "emoji": "👩",
               "status": "ready", "isDefault": true, "createdAt", "consentAt", "sampleText" }
Story        { "id", "title", "body", "hero", "mood", "voiceId", "ageGroup",
               "reviewStatus", "audioUrl": null, "createdAt", "isFavorite": false }
FamilyStory  { "id", "title", "summary", "content", "voiceId", "photoUrl", "illustrationUrl",
               "voiceNoteUrl": null, "createdAt" }
Controls     { "dailyLimitMin": 45, "usedTodayMin": 0, "bedtimeStart": "20:30", "sleepLockTime": "21:30",
               "ageGroup": "4-6", "eyeProtection": true, "filterScary": true,
               "reviewNewStories": false, "dayTheme": "moonlit" }
Favorite     { "id", "kind": "story"|"familyStory", "refId", "title", "voiceName", "createdAt" }
InteractionLog { "id", "at", "type", "detail", "mood" }
Job          { "id", "kind": "voiceClone"|"familyStory", "status", "resultId": null, "error": null }
Snapshot     { "child": Child, "voices": [Voice], "controls": Controls, "familyStories": [FamilyStory],
               "favorites": [Favorite], "logs": [InteractionLog] (latest 50) }
```

## Endpoints
| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/health` | – (no device header needed) | `{"status":"ok","provider":"mock"}` |
| POST | `/bootstrap` | `{ "childName"?: str, "childAge"?: int }` | `Snapshot` |
| PATCH | `/child` | `{ name?, age? }` | `Child` |
| GET | `/voices` | – | `[Voice]` |
| POST | `/voices/consent-phrase` | – | `{ "phraseId", "phrase": "我是妈妈，我自愿授权…（含4位随机数字）", "expiresAt" }` (10 min TTL) |
| POST | `/voices` | multipart: `role`, `style`, `phraseId`, `consentAgreed=true`, optional `sampleTexts` (JSON string[]), files `consentAudio`, `samples` ×3 (wav/m4a, each ≤5MB, ≥1s) | `202 Job` |
| POST | `/voices/{id}/synthesize` | `{ "text": str, "style"?: str }` | `{ "audioUrl": str \| null, "providerName": str }` |
| PATCH | `/voices/{id}` | `{ isDefault: true }` | `Voice` (unsets others) |
| DELETE | `/voices/{id}` | – | `204`; hard-deletes samples; cannot delete last ready voice → 409 |
| GET | `/jobs/{id}` | – | `Job` |
| POST | `/stories/generate` | `{ hero, mood, voiceId }` (ageGroup & filters taken from Controls) | `Story`; `reviewStatus="pending"` if `reviewNewStories`; `429 daily_limit_reached` if quota exhausted |
| GET | `/stories?reviewStatus=` | – | `[Story]` |
| POST | `/stories/{id}/review` | `{ "approve": bool }` | `Story` |
| POST | `/stories/{id}/favorite` | – | `{ favorite: Favorite, child: Child }` (+1 star, idempotent) |
| POST | `/chat/turn` | `{ "text": str, "context": "chat"|"goodnight" }` | `{ "reply": str, "mood": str, "safe": bool, "child": Child }` (+1 star per turn in `chat`) |
| GET | `/family-stories` | – | `[FamilyStory]` |
| POST | `/family-stories` | multipart: `topic`, `voiceId`, file `photo` (jpg/png ≤10MB), optional file `voiceNote` | `202 Job` |
| POST | `/family-stories/{id}/favorite` | – | `{ favorite, child }` |
| GET | `/favorites` | – | `[Favorite]` |
| GET | `/controls` | – | `Controls` |
| PUT | `/controls` | partial `Controls` (no usedTodayMin) | `Controls` |
| POST | `/usage` | `{ "minutes": int, "feature": "story"|"chat"|"familyStory" }` | `Controls` (bedtime is never counted) |
| GET | `/logs?type=&limit=` | – | `[InteractionLog]` |
| POST | `/logs` | `{ type, detail, mood }` | `InteractionLog` |
| GET | `/media/{path}` | – | static file (uploaded photos / generated assets) |

## Business rules
1. **Daily quota** applies to story/chat/familyStory only; bedtime companion is never limited (requirement Q5).
2. **Content safety**: all text in (chat input, family topic) and out (story, replies) passes `SafetyFilter`. When `filterScary` is on, scary/violent keywords are blocked; blocked input yields a gentle redirect reply with `safe=false`, and the event is logged.
3. **Voice consent**: `phraseId` must exist, be unexpired, unused, and belong to the family; `consentAgreed` must be true; exactly 3 samples.
4. Every story generation, chat turn, family story, voice clone/delete, controls change writes an InteractionLog.
5. Mock providers sleep 0.5–3 s to simulate latency (configurable `MOCK_LATENCY=0` for tests).
