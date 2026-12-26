"""从实际编译通过的牌表生成玩法数值附录和离线检索页，供策划横向比较。"""

import json
import re
from collections import Counter
from pathlib import Path

# 根据脚本定位工作区，避免从编辑器启动时写进用户目录。
ROOT = Path(__file__).resolve().parents[1]
# 文档中的两个边界将手写规则与生成表隔离，禁止重排其它章节。
START = "<!-- BIOME_SKILLS_BEGIN -->"
# 生成区尾标记必须保留在五生态物品章之前。
END = "<!-- BIOME_SKILLS_END -->"
# 横向查表顺序与地图生态顺序一致，金系图标另用 metal。
ORDER = "木土水火金"
# 先按可集齐的最早地图，再按实际出牌顺序列出示范。固定编号不随名称、费用调整而改变。
COMBOS = [
    ("金系连珠", ("wx_metal_wood_02", "wx_metal_wood_11"),
     "磨刀后先打连珠，4 段威力由每段 13 提至 21。中间插入其他攻击会提前用掉蓄锋。"),
    ("木系续航", ("wx_wood_wood_04", "wx_wood_wood_11", "wx_wood_earth_17"),
     "对同一目标先上孢毒，药引读毒回复 18，药王藤耗毒再回复 44。想留持续伤害就晚些打最后一张。"),
    ("土金破阵", ("wx_earth_wood_01", "wx_earth_wood_05", "wx_metal_earth_17"),
     "土垒检测到护盾返 10。可保留 48 盾抵挡下次受击，也可耗尽它打出 62 与 79 两段物理威力。"),
    ("水火蒸腾", ("wx_water_wood_01", "wx_water_wood_17", "wx_fire_water_05"),
     "先给主目标施加浸透。听雨抽 2，扣费后余额不超过 30 则返 12。蒸腾耗浸透打出 34 与 48 两段法术威力。"),
    ("火金引爆", ("wx_fire_wood_01", "wx_fire_wood_08", "wx_metal_fire_20"),
     "先点燃再打烛泪，追加 16 法术威力。断日耗尽灼烧追加 86 物理威力，若击败则回复 42 生命。"),
    ("金系万剑", ("wx_metal_gold_13", "wx_metal_gold_19"),
     "神机匣同时增加段数和每段威力。万剑朝宗打出 9 段 36 威力并抽 2 张。会心只刷新时间。"),
]


def combo_examples(cards):
    """从正式配置计算每套连携的标价和最早可集齐地图。资源缺失时拒绝生成错误示例。"""
    # 只读索引保证改名后图鉴和玩法附录仍能追溯同一张牌。
    index = {card.slug: card for card in cards}
    # 网页和文档共用同一份顺序与说明。
    examples = []
    for title, ids, hint in COMBOS:
        # 直接查键可在牌谱挪动身份时立即报告缺失的编号。
        steps = [index[slug] for slug in ids]
        # 统计标价，不把未必触发的返能计入开销。
        energy = sum(card.cost for card in steps)
        if energy > 100:
            raise ValueError(f"连携示例超过基础能量预算 {title}")
        examples.append(dict(title=title, ids=ids, hint=hint, cost=energy,
                             stage=max((card.biome for card in steps), key=ORDER.index),
                             order=" → ".join(card.name for card in steps)))
    return examples


def weights():
    """读取刻印实际权重，避免策划附录与游戏使用两套掉率。"""
    # 明确匹配既有数字字典，资源格式改变时要求同步调整统计，不能默认等权。
    rules = (ROOT / "core/imprint/imprint_service.gd").read_text(encoding="utf-8")
    # 只解析正整数，禁止执行从文件读取的任意表达式。
    line = next(row for row in rules.splitlines() if row.startswith("const STAR_WEIGHTS:"))
    return {int(star): int(weight) for star, weight in re.findall(r"(\d+)\s*:\s*(\d+)", line)}


def attack_curve(cards):
    """计算每系每境每百能量的无条件基础威力，范围攻击只统计一个主目标。"""
    return _base_curve(cards, "物法")


def protection_curve(cards):
    """只统计非攻击牌直接提供的无条件护盾与回复点数，不折算状态价值。"""
    return _base_curve(cards, "盾愈")


def _base_curve(cards, actions):
    """在相同星级权重下比较各地图每百能量的牌面数值，攻击与防御分开计算。"""
    # 星级内按全池张数分摊权重，之后只累计有对应基础效果的牌及其标价。
    odds = weights()
    # 按同属性同地图的实际星级库存分摊总权重。
    sizes = Counter((c.school, c.biome, c.stars) for c in cards)
    # 不先取每张牌的比值，避免一张低费小牌主导高费组合的评价。
    rows = {}
    for school in ORDER + "合":
        # 按五境顺序收集未四舍五入的指标，供回归测试检查。
        series = []
        for biome in ORDER:
            # 分子只计算无条件的点数，不把范围、额外条件与附带状态换算成伤害或护盾。
            power = 0.0
            # 分母使用同一批符合条件的牌的标价，不预支返能。
            energy = 0.0
            for card in cards:
                if card.biome != biome or school not in (card.school, "合"):
                    continue
                # 兼有直伤和护盾的牌以进攻为主，避免只用小额附带盾与纯防御牌对比。
                if actions == "盾愈" and any(k in "物法" for _, _, k, _, _ in card.actions()):
                    continue
                # 多段取全段总值，只有一个敌人时随机和扩散均可完整命中。
                value = sum(v * hits for cond, _, key, v, hits in card.actions()
                            if not cond and key in actions)
                if value:
                    # 除以总权重的归一因子在比值中约去。
                    weight = odds[card.stars] / sizes[card.school, card.biome, card.stars]
                    power += value * weight
                    energy += card.cost * weight
            if not energy:
                raise ValueError(f"{school}系在{biome}境没有可用于统计的{actions}牌")
            series.append(100 * power / energy)
        rows[school] = series
    return rows


def mechanics_table(table, states):
    """生成从卡面可直接查到的结算数字、状态字典、分类数量与曲线。"""
    # 输入已经完成效果校验，保留原来的位次作为策划编号。
    cards = [card for card, _, _ in table]
    # 卡面分类与运行时卡框保持一致，治疗、护盾与石肤均计入防御。
    counts = Counter(category for _, _, category in table)
    # 表头之下只列动作行，状态说明集中在前面以避免重复数百次。
    rows = [
        f"共 {len(cards)} 张，攻击 {counts['攻击']} 张，防御 {counts['防御']} 张，状态 {counts['状态']} 张。"
        "所有技能均无独立冷却，使用次数由抽牌、手牌和能量控制。费用按能量点记。",
        "", "### 连携示例", "",
        "按最早可集齐的地图排列，假设已抽到全部组件，并且主目标可以持续承受前置伤害。"
        "标价未扣除返能。图鉴的“连携示例”可按以下顺序并排查看卡面。", "",
        "| 搭配 | 最早集齐 | 推荐选牌顺序 | 总标价 | 在战斗中如何取舍 |",
        "| --- | --- | --- | ---: | --- |",
    ]
    for combo in combo_examples(cards):
        rows.append(f"| {combo['title']} | {combo['stage']}境 | {combo['order']} | {combo['cost']} | {combo['hint']} |")
    rows.extend([
        "", "### 各系攻击牌每 100 能量基础威力", "",
        "按普通刻印的星级概率加权，以攻击牌的无条件直伤期望除以同一批牌的标价期望，再乘 100。"
        "多段全部计入，群攻和扩散只计 1 个主目标。忽略返能、状态、条件奖励、装备、防御、天气和克制。"
        "这是可复核的牌面比较指标，实际掉血走原伤害系统，不能据此推算胜率。", "",
        "| 技能系别 | 木境 | 土境 | 水境 | 火境 | 金境 |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ])
    for school, series in attack_curve(cards).items():
        rows.append("| " + ("全池" if school == "合" else school) + " | "
                    + " | ".join(f"{v:.1f}" for v in series) + " |")
    rows.extend([
        "", "### 各系防御牌每 100 能量基础护盾与回复点数", "",
        "只计有无条件护盾或回复的非攻击牌，按相同星级概率与标价加权。"
        "护盾与回复各计其标注点数，忽略溢出、护盾到期、条件效果、返能和双防修正。"
        "该表用于核对各境的基础点数，不代表这两种手段在实战中等价。", "",
        "| 技能系别 | 木境 | 土境 | 水境 | 火境 | 金境 |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ])
    for school, series in protection_curve(cards).items():
        rows.append("| " + ("全池" if school == "合" else school) + " | "
                    + " | ".join(f"{v:.1f}" for v in series) + " |")
    rows.extend([
        "", "### 战斗状态与读表规则", "",
        "按箭头顺序逐项结算。每个【】只约束括号内的那一项，不满足时继续后续动作。"
        "生命按当前上限比较，能量按扣费后执行到该项的实时余额判断，敌人数只统计仍活着的敌人。"
        "击败奖励检查主目标生命归零。篝火、装备与其他系统的同名状态不参与五境技能支付。",
        "", "物伤和法伤为每段基础威力，× 表示段数。单体与扩散选主目标，邻位威力为主段的一半并四舍五入，"
        "扩散减益仅给主目标。全体只打敌方，自身奖励只给一次。随机单体只选一次，逐段随机每段从存活敌人中重选。",
        "", "护盾可叠加，到施法者下个回合开始时消失。耗尽状态会移除全部层数或全部剩余护盾。"
        "非持续伤害的普通增减益上限 1 层，重复施加刷新持续时间。自身增益按自己的回合开始计时，"
        "敌方减益按持有者回合结束计时，持续伤害在该单位行动前结算。战斗结束移除玩家所有 wx_ 临时状态。", "",
        "| 状态 | 实际效果 | 状态编号 |", "| --- | --- | --- |",
        "| 护盾 | 按各牌点数吸收伤害，可累加，持续到下次行动开始 | wx_shield |",
    ])
    for sid, name, detail, _ in states.values():
        rows.append(f"| {name} | {detail} | wx_{sid} |")
    for school in ORDER:
        rows.extend(["", f"### {school}系技能卡", "",
                     "| 地图 | 名称 | 星级 | 能量 | 分类 | 目标与结算顺序 | 卡牌编号 |",
                     "| --- | --- | ---: | ---: | --- | --- | --- |"])
        for card, description, category in table:
            if card.school == school:
                rows.append(f"| {card.biome}境 | {card.name} | {card.stars} | {card.cost} | "
                            f"{category} | {description.splitlines()[0]} | {card.slug} |")
    return "\n".join(rows)


def guide_files(table, states):
    """返回玩法文档和图鉴的待写文本，由制卡入口统一校验、落盘。"""
    # 使用明确边界而非重写整份玩法文档，便于与内容清单工具交替运行。
    path = "docs/游戏机制与玩法内容.md"
    # 不存在标记时中止，防止新表意外吞掉之后的玩法章节。
    text = (ROOT / path).read_text(encoding="utf-8")
    if text.count(START) != 1 or text.count(END) != 1 or text.index(START) > text.index(END):
        raise ValueError("玩法文档缺少唯一、有序的五行表起止标记")
    # 图鉴离线打开时不能依赖本地 HTTP 服务或跨域读 CSV。
    template = Path(__file__).with_name("biome_catalog.html").read_text(encoding="utf-8")
    # 排序让第一页包含五个属性的入门牌，筛选一系后按生态和编号顺读。
    entries = sorted(table, key=lambda row: (ORDER.index(row[0].biome), row[0].slot, ORDER.index(row[0].school)))
    # 只序列化可见内容，卡名和备注不作为 HTML 解释。
    payload = json.dumps([dict(id=c.slug, name=c.name, school=c.school, stage=c.biome,
                              stars=c.stars, cost=c.cost, category=category, text=description)
                          for c, description, category in entries], ensure_ascii=False, separators=(",", ":"))
    # 连携示例只引用原牌编号，避免复制另一份卡面数据。
    combos = json.dumps(combo_examples([c for c, _, _ in entries]), ensure_ascii=False, separators=(",", ":"))
    return {
        path: text.split(START)[0] + START + "\n\n" + mechanics_table(table, states) + "\n\n" + END + text.split(END)[1],
        "docs/五境技能卡图鉴.html": template.replace("<!-- CARDS -->", payload.replace("<", "\\u003c"))
                                          .replace("<!-- COMBOS -->", combos.replace("<", "\\u003c")),
    }
