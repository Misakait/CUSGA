"""将人工编排的五行牌谱转换为 Godot 原生的技能、卡面和共享状态。默认只校验。"""

import argparse
import csv
import json
import re
from dataclasses import dataclass
from pathlib import Path

# 工具位于 .gdignore 下，运行时只加载 .tres，不解析中文表格。
ROOT = Path(__file__).resolve().parents[1]
# 生产地图顺序与战斗元素枚举是两套独立配置。
BIOMES = dict(zip("木土水火金", ("wood", "earth", "water", "fire", "gold")))
# 地图名和五行名中的金不同，卡面与图标使用 metal。
SCHOOLS = {**BIOMES, "金": "metal"}
# 战斗编号由元素矩阵定义，不能按地图顺序推算。
ELEMENTS = {"木": 1, "土": 4, "水": 3, "火": 5, "金": 2}
# 目标编号与 SkillTargetingType 对齐。散射每段重选，随机单体只选一次。
AIMS = {"自": (0, "自身"), "单": (1, "单体"), "群": (2, "全体"), "随": (5, "随机单体"),
        "散": (5, "逐段随机"), "溅": (6, "扩散")}
# 每档 20 张，指定位次固定星级。序号是存档身份的一部分，不因改名改变。
STARS = [3] * 12 + [4] * 6 + [5] * 2
# 直接效果对应 player_resource_effect.gd 的枚举和玩家能看见的文字。
VITALS = {"愈": (0, "回复{}生命"), "能": (1, "返还{}能量"), "抽": (2, "抽{}张牌"),
          "伤": (3, "失去{}生命（至少留1）")}
# 生命百分比、能量点、人数按效果执行到此处的实际值判断。
CHECKS = {"残": (2, 50, "自身生命≤50%"), "斩": (3, 50, "目标存活且生命≤50%"),
          "盛": (4, 80, "目标生命≥80%"), "败": (5, 0, "击败主目标"),
          "竭": (6, 30, "剩余能量≤30"), "余": (7, 50, "剩余能量≥50"),
          "孤": (8, 1, "仅剩1名敌人"), "众": (9, 2, "至少2名敌人存活")}
# 状态键、中文名称、实际效果、所属元素。相同状态只定义一次，重施不会因来源不同而漂移。
STATES = {
    "缚": ("bind", "缠藤", "双攻−25，2回合", "木"),
    "裂": ("split", "裂甲", "物防−60，2回合", "金"),
    "湿": ("soak", "浸透", "法抗−60，2回合", "水"),
    "寒": ("chill", "寒意", "速度−20，2回合", "水"),
    "毒": ("spore", "孢毒", "每层每回合10木法伤，每2回合减1层，最多4层", "木"),
    "燃": ("ember", "灼烧", "每层每回合16火法伤，每回合减1层，最多4层", "火"),
    "破": ("expose", "破绽", "受到物伤+50%，1回合", "金"),
    "迅": ("rush", "急流", "速度+20，2回合", "水"),
    "固": ("wall", "石肤", "双防+55，2回合", "土"),
    "武": ("might", "武势", "物攻+60，2回合", "金"),
    "灵": ("focus", "灵息", "法强+60，2回合", "水"),
    "暴": ("crit", "会心", "暴击率+25个百分点，2回合", "火"),
    "汲": ("drain", "汲取", "本回合吸血率+15个百分点", "木"),
    "锋": ("edge", "蓄锋", "2回合内下次攻击每段威力+8", "金"),
    "连": ("echo", "复弦", "2回合内下次多段攻击+1段", "金"),
}
# 状态施给施法者时不随群体目标数量重复。敌方效果默认针对主目标，群攻对全体。
SELF = "迅固武灵暴汲锋连"
# AttributeComponent 的属性编号和加数，率类以 0～1 表达。
MODIFIERS = {"缚": {0: -25, 2: -25}, "裂": {1: -60}, "湿": {3: -60}, "寒": {4: -20},
             "迅": {4: 20}, "固": {1: 55, 3: 55}, "武": {0: 60}, "灵": {2: 60},
             "暴": {11: .25}, "汲": {14: .15}}
# 短标签供卡面显示，详细时序与数值始终留在悬停说明。
LABELS = {"物": "物攻", "法": "法术", "盾": "护盾", "愈": "治疗", "能": "返能",
          "抽": "抽牌", "伤": "献血", **{k: v[1] for k, v in STATES.items()}}
# 选牌与战斗共用两行标签。常规攻击不需要额外写出“单体”。
TARGET_PREFIX = {"群": "全体", "随": "随机", "散": "散射", "溅": "扩散"}
# 区分施法者与目标残血，具体阈值由完整说明展示。
TRIGGER_LABELS = {"残": "残血", "斩": "敌半血", "盛": "敌高血", "败": "击败", "竭": "低能量",
                  "余": "高能量", "孤": "单挑", "众": "多敌", "盾": "有盾"}
# 条件前缀占用两个汉字，后半只用一个字的动作加点数。
SHORT_ACTIONS = {"愈": "愈", "能": "返", "抽": "抽", "盾": "盾", "物": "+", "法": "+"}
# 牌谱只接受有限的动作语法，不执行任意表达式。
ACTION = re.compile(r"(?:(.)([?!]))?(.)([1-9]\d*)?(?:x([2-9]))?")


@dataclass(frozen=True)
class Card:
    """一张独立设计的技能牌，静态配置不持有战斗实例。"""

    # 元素中文单字，与地图所在阶段无关。
    school: str
    # 产出地图中文单字，决定所在资源目录。
    biome: str
    # 当前地图当前属性中的固定编号，取值 1～20。
    slot: int
    # 中文显示名，全池唯一。
    name: str
    # 实付能量，当前基础角色可支付。
    cost: int
    # 目标语义，取 AIMS 中的一个键。
    aim: str
    # 依次执行的效果列表，空格分隔。
    sequence: str

    @property
    def slug(self):
        """生成与卡名无关的固定英文标识，作为路径和物品编号。"""
        return f"wx_{SCHOOLS[self.school]}_{BIOMES[self.biome]}_{self.slot:02}"

    @property
    def stars(self):
        """返回当前槽位的星级。"""
        return STARS[self.slot - 1]

    @property
    def folder(self):
        """地图和属性分层，与运行时目录查询协议一致。"""
        return f"biomes/{BIOMES[self.biome]}/{SCHOOLS[self.school]}"

    def actions(self):
        """拆解条件、消耗标志、动作类型、数值与段数，遇到不合法的牌谱直接指出卡名。"""
        for token in self.sequence.split():
            # 完整匹配确保拼错的数值或多余的效果不会被静默忽略。
            match = ACTION.fullmatch(token)
            if not match:
                raise ValueError(f"{self.name} 的效果格式异常 {token}")
            # 字段均来自一个动作，空条件代表必定执行。
            condition, operator, key, value, hits = match.groups()
            if (key not in LABELS or bool(value) != (key not in STATES)
                    or (hits and key not in "物法") or (operator == "!" and condition in CHECKS)
                    or (condition and condition not in CHECKS and condition not in STATES and condition != "盾")):
                raise ValueError(f"{self.name} 的效果未定义 {token}")
            yield condition, operator == "!", key, int(value or 0), int(hits or 1)


def load_cards():
    """读取全部手工卡表，同时检查身份、能量循环、选区与条件是否能在战斗中实现。"""
    # 只读五个受管文件，不接受来自表格的任意路径。
    cards = []
    for school, filename in SCHOOLS.items():
        with (ROOT / "card_table" / "biomes" / f"{filename}.csv").open(encoding="utf-8-sig") as stream:
            for row in csv.DictReader(stream):
                # 先统一类型，后续文案、文档、卡牌和战斗技能均从同一行生成。
                card = Card(school, row["地图"], int(row["编号"]), row["卡名"], int(row["能耗"]),
                            row["目标"], row["效果"])
                if card.biome not in BIOMES or not 1 <= card.slot <= len(STARS) or card.aim not in AIMS:
                    raise ValueError(f"无效地图、位次或目标 {row}")
                # 返能即使全部触发也必须有正的净费用，避免空转抽牌。
                actions = list(card.actions())
                if not any(not cond for cond, *_ in actions) or not sum(v for _, _, k, v, _ in actions if k == "能") < card.cost <= 100:
                    raise ValueError(f"费用或返能异常 {card.name}")
                # 带伤害的技能会在结束时消耗蓄锋，禁止攻击结束前白白施加。
                has_damage = any(k in "物法" for _, _, k, _, _ in actions)
                if has_damage and not any(not cond and k in "物法" for cond, _, k, _, _ in actions):
                    raise ValueError(f"{card.name} 缺少无条件攻击，无法与原有攻击次数系统配合")
                for cond, _, k, _, hits in actions:
                    if (card.aim == "自" and k not in SELF + "盾愈能抽伤"
                            or card.aim == "散" and k in "物法" and hits == 1
                            or card.aim in "群散自" and cond in list("败斩盛缚毒裂湿寒燃破")
                            or cond == "败" and k != "愈"
                            or has_damage and k == "锋"):
                        raise ValueError(f"时序或目标不兼容 {card.name}")
                cards.append(card)
    # 每个槽位都有且只有一张，避免多行覆盖同一个资源。
    size = len(BIOMES) * len(SCHOOLS) * len(STARS)
    if len(cards) != size or len({c.slug for c in cards}) != size or len({c.name for c in cards}) != size:
        raise ValueError("技能卡数量、身份或名称重复")
    if len({(c.aim, c.sequence) for c in cards}) != size:
        raise ValueError("目标和完整效果重复，不能只换属性、卡名或费用")
    return cards


def literal(value):
    """输出合法的 Godot 字符串与数值字面量。"""
    return json.dumps(value, ensure_ascii=False)


class ResourceText:
    """收集外部引用和子资源，保持先声明后引用、相同输入得到相同结果。"""

    def __init__(self):
        # 引用按首次使用的顺序去重，跨资源不共享编号。
        self.refs = {}
        # 本资源的有序子资源块，保存配置而非实例状态。
        self.blocks = []

    def ref(self, path, kind="Script"):
        """返回路径对应的 ExtResource 表达式。"""
        if path not in self.refs:
            self.refs[path] = (kind, f"r{len(self.refs) + 1}")
        return f'ExtResource("{self.refs[path][1]}")'

    def block(self, script, fields, root=False):
        """添加一段脚本资源，返回可用于后续块的引用。"""
        # 编号按牌谱顺序产生，不依赖机器或时间。
        key = f"e{len(self.blocks) + 1}"
        # 根资源必须最后写入；嵌套效果需要在父效果之前声明。
        header = "[resource]" if root else f'[sub_resource type="Resource" id="{key}"]'
        # 只有真正需要的属性才覆盖引擎默认值。
        lines = [header, "script = " + self.ref(script)]
        lines.extend(f"{field} = {value}" for field, value in fields.items())
        self.blocks.append("\n".join(lines))
        return f'SubResource("{key}")'

    def finish(self):
        """按 Godot 4 文本资源格式返回完整内容，不生成或重建已有 UID。"""
        # 路径引用支持无 UID 的新资源，现有脚本随附的 UID 保留。
        lines = ['[gd_resource type="Resource" format=3]', '']
        for path, (kind, key) in self.refs.items():
            # 引用已有脚本时沿用配套 UID，避免手工复制导致错绑。
            uid_file = ROOT / (path + ".uid")
            # 本次新增脚本以路径引用，保持编辑器导入前后制卡结果一致。
            uid = f' uid="{uid_file.read_text(encoding="utf-8").strip()}"' if path == "resources/item/card/skill_card_data.gd" else ""
            lines.append(f'[ext_resource type="{kind}"{uid} path="res://{path}" id="{key}"]')
        return "\n".join(lines) + "\n\n" + "\n\n".join(self.blocks) + "\n"


def array(refs):
    """序列化类型化的 Resource 数组。"""
    return "Array[Resource]([" + ", ".join(refs) + "])"


def status_text(key):
    """生成可共享状态。玩家增益按自己回合开始计时，敌方减益到敌人回合结束再减时。"""
    # 配置对象不含当前层数，状态组件负责生成各自独立的运行时实例。
    text = ResourceText()
    # 标识在跨系连携时必须完全相同，不能用卡牌名拼接。
    sid, name, description, school = STATES[key]
    # 灼烧和孢毒使用原有的回合开始伤害钩子，过期由状态容器逐层扣除。
    fields = dict(Id='&"wx_' + sid + '"', DisplayName=literal(name), Description=literal(description),
                  Icon=text.ref(f"res/skillcard/elemental/{SCHOOLS[school]}_icon.svg", "Texture2D"),
                  MaxStacks=4 if key in "毒燃" else 1, Policy=0, DurationTickTiming=int(key not in SELF),
                  InitOwnerTurnDuration=1 if key in "燃破汲" else 2)
    if key in MODIFIERS:
        # 属性条目一律以加法接入，暴击与吸血为 0～1 小数。
        script = "attribute_modifier"
        fields["Modifiers"] = array(text.block("core/combat/status/attribute_modifier_data.gd",
                                             dict(Type=attr, Mode=0, ValuePerStack=value))
                                    for attr, value in MODIFIERS[key].items())
    elif key in "毒燃":
        script = "burn"
        fields.update(DamagePerStack=10 if key == "毒" else 16, DamageType=1,
                      Element=ELEMENTS[school], DamageModifiers=0)
    elif key == "破":
        script = "vulnerable"
        fields.update(TargetDamageType=0, DamageMultiplier=1.5)
    elif key == "锋":
        script = "next_attack_damage_bonus"
        fields.update(FlatSegmentDamageBonusPerStack=8, AttackSkillUses=1)
    else:
        script = "hit_count_modifier"
        fields.update(FlatHitCountBonusPerStack=1, AttackSkillUses=1)
    text.block(f"core/combat/buffs/{script}_status_data.gd", fields, root=True)
    return text.finish()


def condition_fields(cond, consume):
    """返回条件配置与对应的提示前缀，消费符号只对可消耗状态有效。"""
    if cond in CHECKS:
        # 取值来自独立配置表，防止文案和实际阈值分离。
        mode, threshold, label = CHECKS[cond]
        return dict(Condition=mode, Threshold=threshold), label + "时"
    # 组合只消耗五境系统自身的状态，其他来源的同名盾不会被扣掉。
    sid, label = ("shield", "护盾") if cond == "盾" else STATES[cond][:2]
    # 敌方状态检查主目标，范围牌只消耗一次。
    owner = "自身" if cond == "盾" or cond in SELF else "主目标"
    # 无条件牌只产生原生效果，条件牌额外用一层配置封装。
    fields = dict(Condition=int(owner == "主目标"), StatusId='&"wx_' + sid + '"', Consume=literal(consume))
    return fields, (f"若{owner}有{label}，耗尽后" if consume else f"{owner}有{label}时")


def effect(text, card, key, value, hits):
    """生成单个原生效果及卡面描述，相邻目标使用主目标一半的基础威力。"""
    if key in "物法":
        # 群体和扩散需要选中全部条目，随机连击由现有候选池按存活情况逐段重选。
        fields = dict(BaseDamage=value, HitCount=hits, HitTargetMode=int(card.aim == "散"),
                      Type=int(key == "法"), Element=ELEMENTS[card.school],
                      TargetScope=1 if card.aim in "群溅" else 2)
        if card.aim == "溅":
            fields["SecondaryDamageMultiplier"] = 0.5
        # 多段数字始终表示每段基础威力，以免被误读为固定扣血。
        amount = str(value) if hits == 1 else f"{value}×{hits}"
        return text.block("core/combat/effects/damage_effect.gd", fields), f"{key}伤{amount}"
    if key in VITALS:
        # 玩家当前资源与永久属性分开处理，抽牌走战斗管理器回调。
        operation, label = VITALS[key]
        return text.block("core/combat/effects/player_resource_effect.gd",
                          dict(Operation=operation, Amount=value)), label.format(value)
    if key == "盾":
        # 盾量按牌单独配置，但共享编号，让两次施盾叠加并允许跨系消耗。
        shield = text.block("core/combat/buffs/shield_status_data.gd",
                            dict(Id='&"wx_shield"', DisplayName='"护盾"', Description='"下回合开始时消失。"',
                                 Icon=text.ref("res/skillcard/elemental/earth_icon.svg", "Texture2D"),
                                 DefaultShieldAmount=value, InitOwnerTurnDuration=1, DurationTickTiming=0))
        return text.block("core/combat/effects/apply_shield_card_effect.gd",
                          dict(ShieldStatus=shield, TargetScope=0)), f"获得{value}护盾"
    # 主目标减益、群体减益和自身增益各有独立的作用范围。
    sid, name, detail, _ = STATES[key]
    # 引用同一只读配置，避免同名状态在重施时读到另一张牌的参数。
    status = text.ref(f"resources/buffs/biomes/{sid}.tres", "Resource")
    # 对群体施加时也只给自己一次增益。
    scope = 0 if key in SELF else 1 if card.aim == "群" else 2
    return text.block("core/combat/effects/apply_status_card_effect.gd", dict(Status=status, TargetScope=scope)), (
        "获得" if key in SELF else "施加") + name


def face_labels(card):
    """提取两行可比较的短标签。数字只来自对应动作，不把条件收益并入保底值。"""
    # 把主要伤害放在第一行。随机、扩散、全体和固定多段在卡面就能区分。
    direct = []
    # 第二行优先提示生命代价或耗尽条件，否则按结算顺序显示附加效果。
    extra = []
    # 只合并无条件的多层状态，条件加层必须独立展示。
    stacks = [key for cond, _, key, _, _ in card.actions() if not cond and key in "毒燃"]
    for cond, consume, key, amount, hits in card.actions():
        if cond:
            # “耗盾”和“有盾”具有不同的接续价值，需在选卡时即可辨别。
            prefix = ("耗" + ("盾" if cond == "盾" else LABELS[cond])) if consume else (
                TRIGGER_LABELS[cond] if cond in TRIGGER_LABELS else LABELS[cond])
            # 伤害追加值不提前与基础伤害合并，弹窗仍逐项显示。
            text = prefix + (SHORT_ACTIONS[key] + str(amount) if key in SHORT_ACTIONS else LABELS[key])
            if consume:
                extra.insert(0, text)
            else:
                extra.append(text)
        elif key in "物法":
            # 卡面宽度为 109 像素，范围牌省略“伤”字，保留物理或法术标记。
            prefix = TARGET_PREFIX[card.aim] + key if card.aim in TARGET_PREFIX else key + "伤"
            direct.append(prefix + str(amount) + (f"×{hits}" if hits > 1 else ""))
        elif key in STATES:
            extra.append(LABELS[key] + (f"×{stacks.count(key)}" if stacks.count(key) > 1 else ""))
        elif key == "伤":
            extra.insert(0, f"失血{amount}")
        else:
            extra.append(LABELS[key] + str(amount))
    return list(dict.fromkeys(direct + extra))[:2]


def render_combat(card, enemy=False):
    """共用效果与说明生成逻辑。敌方只生成战斗技能，分类直接供预告使用。"""
    # 两份配置共享编号、名称与说明，不共享执行实例。
    skill = ResourceText()
    # 技能的效果严格按牌谱顺序结算。
    effects = []
    # 文案与效果同一次遍历生成，状态解释放在末尾且每种只展开一次。
    parts = []
    # 记录要展开的状态，按首次出现顺序排列。
    notes = {}
    # 目标标签展示在卡面，群体和随机牌需一眼可分辨。
    target, caption = AIMS[card.aim]
    # 单牌攻击/防御/状态根据实际功能确定。
    keys = []
    for cond, consume, key, amount, hits in card.actions():
        # 子效果必须先于条件包装器生成。
        child, phrase = effect(skill, card, key, amount, hits)
        keys.append(key)
        if cond:
            # 满足条件才执行这一项，不跳过后续基础效果。
            fields, prefix = condition_fields(cond, consume)
            fields["Bonus"] = child
            child = skill.block("core/combat/effects/conditional_card_effect.gd", fields)
        if key in STATES:
            notes[STATES[key][1]] = STATES[key][2]
            if key in "毒燃":
                phrase += "1层"
        if key == "盾":
            notes["护盾"] = "下回合开始时消失"
        if cond:
            # 方括号划定条件作用范围，紧随其后的普通效果不要求支付状态。
            phrase = "【" + prefix + ("造成" if key in "物法" else "") + phrase + "】"
        effects.append(child)
        parts.append(phrase)
    # 逐段随机与扩散的目标规则不能只写在卡面短标签里。
    heading = "扩散（邻位半伤，减益仅主目标）" if card.aim == "溅" else caption
    # 卡面不堆叠解释，悬停和背包说明提供数值及动作顺序。
    description = f"{heading} · " + " → ".join(parts) + "。"
    for label in ("灼烧", "孢毒"):
        # 先合并最长的连续施加，保留中间被条件或攻击隔开的层数。
        for stacks in (4, 3, 2):
            description = description.replace(" → ".join([f"施加{label}1层"] * stacks),
                                              f"施加{label}{stacks}层")
    if notes:
        description += "\n" + "。".join(f"{k} {v}" for k, v in notes.items()) + "。"
    # 生成与既有 CSV 管理器可往返的字符串型编号。
    common = dict(CardId=literal(card.slug), CardName=literal(card.name), Description=literal(description))
    # 只有直接伤害才消耗攻击次数；盾和治疗按防御着色。
    category = 1 if any(k in "物法" for k in keys) else 2 if any(k in "盾愈固" for k in keys) else 3
    # 保留玩家技能的原始序列化格式，不为它们设置敌方预告字段。
    fields = dict(Element=ELEMENTS[card.school], TargetingType=target, Effects=array(effects), **common)
    if enemy:
        fields["intent_category"] = category
    skill.block("core/combat/skills/combat_skill_data.gd", fields, True)
    return skill.finish(), description, category, common


def render(card):
    """生成卡牌和战斗技能，返回资源文本和可直接写入策划总表的数值说明。"""
    # 共用底层效果，不为怪物分配库存卡或计入刻印池。
    skill, description, category, common = render_combat(card)
    # 共享战斗效果与库存物品分离，只在物品上设置费用、星级和类别。
    front = ResourceText()
    # 同类标签去重，避免叠加两层灼烧时显示两次相同标签。
    labels = face_labels(card)
    front.ref("resources/item/card/skill_card_data.gd")
    # 直接引用原版五行图标，保持背包与战斗卡框的语义一致。
    icon = front.ref(f"res/skillcard/{BIOMES[card.school]}_skill_card.png", "Texture2D")
    # 技能路径必须可被 card_table/export_current_cards.py 逆向解析。
    combat = front.ref(f"resources/combat_skills/{card.folder}/{card.slug}.tres", "Resource")
    front.block("resources/item/card/skill_card_data.gd",
                dict(StarLevel=card.stars, Skill=combat, cost=card.cost,
                     CardTags=f"Array[String]({literal(labels)})", CardCategory=category,
                     CardIcon=icon, **common), True)
    return front.finish(), skill, description, ("攻击", "防御", "状态")[category - 1]


def generate(cards):
    """预先构造所有内容，避免校验失败时写出半个卡池。"""
    # 共享状态的数值在全池只生成一份。
    outputs = {f"resources/buffs/biomes/{data[0]}.tres": status_text(k) for k, data in STATES.items()}
    # 总表同时用于策划复核和文档同步，按五行、地图、位次排列。
    table = []
    for card in cards:
        # 一行对应一张物品和一个真实战斗技能。
        front, skill, description, category = render(card)
        outputs[f"resources/skill_cards/{card.folder}/{card.slug}.tres"] = front
        outputs[f"resources/combat_skills/{card.folder}/{card.slug}.tres"] = skill
        table.append((card, description, category))
    return outputs, table


def write_or_check(outputs, write):
    """写入受管文件或校验文本，不清理未知文件，不覆盖已有根 UID。"""
    # 先列出所有不一致的路径，检查模式下禁止隐式修复。
    differences = []
    for name, value in outputs.items():
        # 文件名完全由枚举、固定编号和受管目录组成。
        path = ROOT / name
        # 兼容编辑器保存后增加的根 UID，不能让重建破坏别处引用。
        original = path.read_text(encoding="utf-8") if path.is_file() else ""
        if name.endswith(".tres"):
            # 只处理头行，不改变任何被引用脚本的 UID。
            uid = re.match(r'^\[gd_resource [^\]]*(uid="uid://[a-z0-9]+")', original)
            if uid:
                value = value.replace("format=3]", f"format=3 {uid[1]}]", 1)
        if original == value:
            continue
        differences.append(name)
        if write:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(value, encoding="utf-8", newline="\n")
    if differences and not write:
        raise ValueError(f"有 {len(differences)} 项与牌谱不同，前五项为 {differences[:5]}")
    print(f"已检查 {len(outputs)} 个文件，写入 {len(differences)} 个。")


def refresh_tables(sync, cards):
    """只更新当前五境牌行，沿用旧卡和怪物表原值，拒绝覆盖未合并的工作簿。"""
    if sync.PENDING_XLSX_FILE.exists():
        raise ValueError("存在待应用工作簿，请先核对并处理 pending 文件")
    # 原有行来自表格，其他系统尚未应用的资源改动不能混入技能导出。
    original = sync.read_csv_rows(sync.SKILL_CSV)
    # 怪物只读，连单元格数字的原始格式也保留。
    monsters = sync.read_csv_rows(sync.MONSTER_CSV)
    if sync.XLSX_FILE.exists():
        for sheet, rows, headers in [(1, original, sync.SKILL_HEADERS), (2, monsters, sync.MONSTER_HEADERS)]:
            # 两个来源不一致时无法判断哪个才是用户刚改的版本。
            header, workbook_rows = sync.read_xlsx_sheet_table(f"xl/worksheets/sheet{sheet}.xml")
            if header != headers or rows != workbook_rows:
                raise ValueError("工作簿和 CSV 尚未同步，已保留原表，请先核对两边的修改")
    # 限定完整路径，只覆盖清单内的卡，不按名字模糊匹配。
    paths = {f"res://resources/skill_cards/{c.folder}/{c.slug}.tres" for c in cards}
    # 解析技能归属时复用编辑器表格插件，保证多行说明、标签格式一致。
    owners, _, names = sync.collect_monster_skill_map()
    # 五境资源按路径排序，不改变原有非五境牌的行顺序。
    managed = [r for r in sync.collect_skill_rows(owners, names) if r["resource_path"] in paths]
    if len(managed) != len(paths):
        raise ValueError("五境资源不完整，无法更新表格")
    # 在内存中拼合后先验证所有引用，预检失败时不触碰任何表格。
    updated = managed + [row for row in original if row["resource_path"] not in paths]
    sync.validate_import_rows(sync.SKILL_HEADERS, updated, sync.MONSTER_HEADERS, monsters)
    if original == updated and sync.XLSX_FILE.exists():
        print("五境技能表与资源一致，无需写入。")
        return
    if sync.XLSX_FILE.exists() and not sync.xlsx_is_writable(sync.XLSX_FILE):
        raise ValueError("请先关闭正在编辑的卡牌工作簿，未写入表格")
    # 原子写入工作簿，由通用同步工具处理文件被临时占用时的待应用文件。
    target = sync.write_xlsx_workbook(updated, monsters)
    if target != sync.XLSX_FILE:
        raise ValueError("工作簿被占用，已输出 pending 文件，CSV 保留原值")
    if updated != original:
        sync.write_csv_rows(sync.SKILL_CSV, sync.SKILL_HEADERS, updated)
    sync.write_sync_state()
    print(f"已同步 {len(managed)} 张五境牌，保留 {len(monsters)} 行怪物表。")


def main():
    """默认只校验，显式传入 --write 才重新制作。"""
    if __package__:
        from . import export_current_cards as sync
        from .biome_skill_guide import guide_files
    else:
        import export_current_cards as sync
        from biome_skill_guide import guide_files
    # 由命令行决定是否落盘，不使用当前工作目录推断根路径。
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="按五行牌谱更新受管资源")
    parser.add_argument("--refresh-tables", action="store_true", help="核对并刷新五境技能 CSV 和本地工作簿")
    # 仅显式选中的输出会被写入，无参数时所有目录保持只读。
    options = parser.parse_args()
    # 先完整解析再写文件，避免单张卡的错误被忽略。
    cards = load_cards()
    # 文档和资源必须使用同一批通过校验的牌。
    resources, table = generate(cards)
    resources.update(guide_files(table, STATES))
    write_or_check(resources, options.write)
    if options.refresh_tables:
        refresh_tables(sync, cards)
    print(f"校验通过，共 {len(table)} 张五行技能卡。")


if __name__ == "__main__":
    main()
