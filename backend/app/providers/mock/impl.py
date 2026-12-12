import random
import time

from app.config import settings
from app.providers.base import (
    ChatReply,
    GeneratedFamilyStory,
    GeneratedStory,
    SynthesizeResult,
    VoiceCloneRequest,
    VoiceCloneResult,
)

CANNED_CHAT_ANSWERS: dict[str, tuple[str, str]] = {
    "为什么月亮跟着我走？": (
        "因为月亮离我们超级超级远呀！就像你在远处看一座大山，不管你走到哪里，月亮都会温柔地看着{child}回家哦。",
        "好奇探索",
    ),
    "我今天交了新朋友！": (
        "哇太棒啦！能和新朋友一起玩真开心，明天你还可以把今天听的小恐龙故事分享给新朋友听呢！",
        "开心愉悦",
    ),
    "我晚上有点怕黑…": (
        "没关系呀，黑夜只是天空盖上了深蓝色的小被子。打开{role}的声音和月亮灯，小星熊会一直守在床边陪你的。",
        "情绪安抚",
    ),
    "小恐龙怎么睡觉呀？": (
        "小恐龙会找一块软软的蕨类草垫，把长尾巴卷成一个圈，听着树叶沙沙的雨声呼噜呼噜睡着啦！",
        "好奇探索",
    ),
}

TITLE_THEMES = [
    "星星糖果",
    "月亮小船",
    "云朵秋千",
    "萤火虫灯笼",
    "会唱歌的晚风",
    "彩虹被子",
]

OPENINGS = [
    "在一个暖融融的傍晚，一只{mood}的{hero}坐在云朵秋千上，望着慢慢亮起来的星空。",
    "月亮刚刚挂上树梢，一只{mood}的{hero}背着小小的星光口袋，轻轻走进了柔软的夜色里。",
    "晚风吹过安静的草地，{mood}的{hero}抬头数着天上的小星星，忽然听见了一声温柔的呼唤。",
]

MIDDLES_SHORT = [
    "这时，{role}温柔的声音从星星里飘出来：「{child}，你看，{hero}找到了一颗会发光的晚安糖果呢！」",
    "{role}轻轻在云朵后面说：「别着急呀{child}，我们和{hero}一起深呼吸，把暖暖的星光抱进怀里。」",
]

MIDDLES_MEDIUM = [
    "它沿着银色的月光小路走了三步，遇见了一只会提灯笼的萤火虫。萤火虫告诉它，每当{child}闭上眼睛听{role}讲故事时，天上就会多亮起一颗守护星。",
    "云朵轻轻晃呀晃，像一艘漂在夜空里的柔软小船。{role}的声音像暖暖的月光一样传过来：「{child}，今天你已经很棒啦，和{hero}一起乘着小船去梦乡看看吧。」",
]

MIDDLES_LONG = [
    "走着走着，{hero}发现每一颗星星里都藏着一个关于勇气的秘密：有的星星装着白天的笑声，有的星星装着爸爸妈妈的拥抱。它把最亮的那一颗放进{child}的枕头边，让温柔的光整晚陪着你。",
    "远处传来八音盒叮叮咚咚的旋律，像细细的雨点落在绿叶上。{hero}学会了把所有的小问题都折成纸飞机，轻轻放飞到月亮邮局，等明天醒来就能收到星空的回信。",
]

ENDINGS = [
    "于是{child}和{hero}一起盖好星星被子，听着{role}的声音，慢慢进入了甜甜的梦乡。晚安呀。",
    "月亮弯弯地笑起来，{hero}打了一个小小的哈欠，在{role}轻柔的晚安声里安心闭上了眼睛。",
]


class MockLLMProvider:
    def generate_story(
        self,
        *,
        hero: str,
        mood: str,
        age_group: str,
        child_name: str,
        voice_role: str,
        seed: int | None = None,
    ) -> GeneratedStory:
        rng = random.Random(seed)
        theme = rng.choice(TITLE_THEMES)
        title = f"《{mood}的{hero}与{theme}》"

        parts = [rng.choice(OPENINGS), rng.choice(MIDDLES_SHORT)]
        if age_group in ("4-6", "6-8"):
            parts.append(rng.choice(MIDDLES_MEDIUM))
        if age_group == "6-8":
            parts.append(rng.choice(MIDDLES_LONG))
        parts.append(rng.choice(ENDINGS))

        body = "".join(
            p.format(hero=hero, mood=mood, child=child_name, role=voice_role) for p in parts
        )
        return GeneratedStory(title=title, body=body)

    def chat_reply(
        self,
        *,
        text: str,
        context: str,
        child_name: str,
        voice_role: str,
    ) -> ChatReply:
        cleaned = text.strip()
        if cleaned in CANNED_CHAT_ANSWERS:
            tmpl, mood = CANNED_CHAT_ANSWERS[cleaned]
            return ChatReply(reply=tmpl.format(child=child_name, role=voice_role), mood=mood)

        if context == "goodnight":
            if any(k in cleaned for k in ("抱抱", "怕", "黑")):
                return ChatReply(
                    reply=f"给{child_name}一个大大的云朵抱抱～{voice_role}的声音就像小夜灯一样一直陪在枕头边哦。",
                    mood="情绪安抚",
                )
            if any(k in cleaned for k in ("晚安", "睡", "困")):
                return ChatReply(
                    reply=f"晚安呀{child_name}，闭上眼睛，我们听着轻轻的八音盒和雨声，一起去梦里玩吧。",
                    mood="情绪平稳",
                )
            return ChatReply(
                reply=f"听起来今天真美好呀！把这份开心收进星星罐子里，{child_name}现在盖好被子，准备和月亮说晚安吧。",
                mood="开心愉悦",
            )

        if any(k in cleaned for k in ("怕黑", "害怕", "不敢", "做噩梦")):
            return ChatReply(
                reply=f"别怕呀{child_name}，黑夜只是天空盖上了软软的深蓝色被子。有{voice_role}的声音和小星熊陪着你，房间里可安全啦。",
                mood="情绪安抚",
            )
        if any(k in cleaned for k in ("为什么", "怎么", "什么")):
            return ChatReply(
                reply=f"{child_name}这个问题真棒！大自然里藏着好多奇妙的小秘密，等明天白天我们还可以和爸爸妈妈一起观察，今晚先把它变成星星故事吧。",
                mood="好奇探索",
            )
        if any(k in cleaned for k in ("朋友", "开心", "高兴", "棒")):
            return ChatReply(
                reply=f"哇，真为{child_name}开心！把今天亮晶晶的好心情存进成长宝盒里，小星熊给你点亮一颗小星星！",
                mood="开心愉悦",
            )
        return ChatReply(
            reply=f"{child_name}说得真有趣！小星熊听得很认真哦，你想不想把这个想法变成今晚的睡前故事呀？",
            mood="积极互动",
        )

    def generate_family_story(
        self,
        *,
        topic: str,
        child_name: str,
        voice_role: str,
    ) -> GeneratedFamilyStory:
        clean_topic = topic.strip() or "秋日公园捡落叶的午后"
        title = clean_topic if len(clean_topic) <= 24 else clean_topic[:24]
        summary = f"{voice_role}和{child_name}一起珍藏的家庭回忆：{title}。"
        content = (
            f"那天阳光暖暖的，{voice_role}牵着{child_name}的小手，一起经历了「{title}」的奇妙时刻。"
            f"风轻轻吹过，{child_name}笑得像一颗闪亮的小星星。"
            f"我们把这张珍贵的照片和{voice_role}的声音封存在晚安星语的绘本里，"
            f"以后每一个安静的夜晚，只要翻开这一页，温暖的回忆就会再次亮起来。"
        )
        return GeneratedFamilyStory(title=title, summary=summary, content=content)


class MockASRProvider:
    def transcribe(self, audio_bytes: bytes, language: str = "zh-CN") -> str:
        return "今天星星为什么一闪一闪的？"


class MockVoiceAdapter:
    name = "mock"

    def clone_voice(self, req: VoiceCloneRequest) -> VoiceCloneResult:
        if settings.mock_latency > 0:
            time.sleep(settings.mock_latency)
        return VoiceCloneResult(
            provider_name=self.name,
            provider_voice_id=f"mock_{req.voice_id}",
            metadata={"role": req.role, "style": req.style},
        )

    def synthesize(
        self,
        *,
        text: str,
        provider_voice_id: str,
        style: str = "",
    ) -> SynthesizeResult | None:
        # Phase 1 mock: return None so iOS falls back to on-device AVSpeechSynthesizer.
        return None

    def delete_voice(self, provider_voice_id: str) -> None:
        return None


class MockImageProvider:
    def stylize_illustration(self, photo_url: str, topic: str) -> str:
        if settings.mock_latency > 0:
            time.sleep(settings.mock_latency)
        return photo_url
