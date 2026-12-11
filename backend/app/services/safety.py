from dataclasses import dataclass

SCARY_KEYWORDS = (
    "恐怖",
    "鬼",
    "杀",
    "血",
    "死",
    "怪兽吃人",
    "暴力",
    "打架",
    "恶魔",
    "僵尸",
    "流血",
    "可怕的怪物",
)


@dataclass(frozen=True)
class SafetyResult:
    safe: bool
    matched: str | None = None
    redirect_reply: str | None = None


class SafetyFilter:
    """Rule-based child content safety filter (Phase 1).

    In Phase 2, pair with a certified cloud moderation API before returning LLM outputs.
    """

    def check(self, text: str, *, enabled: bool = True) -> SafetyResult:
        if not enabled:
            return SafetyResult(safe=True)
        lowered = text.lower()
        for kw in SCARY_KEYWORDS:
            if kw in lowered:
                return SafetyResult(
                    safe=False,
                    matched=kw,
                    redirect_reply="这个话题有点太刺激啦，夜晚我们聊点暖暖的星星、云朵或小动物的故事好不好？",
                )
        return SafetyResult(safe=True)


safety_filter = SafetyFilter()
