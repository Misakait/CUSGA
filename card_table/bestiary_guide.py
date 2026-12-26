"""用真实怪物与招式数据生成策划图鉴和完整玩法数值附录。"""

import base64
import json
from pathlib import Path

if __package__:
    from . import build_biome_skills as cards
else:
    import build_biome_skills as cards

# 正文只替换两个标记之间的部分，保持技能卡表与内容清单的生成区独立。
BEGIN = "<!-- BESTIARY_BEGIN -->"
# 必须出现在自动重建的物品、地图与配方章节之前。
END = "<!-- BESTIARY_END -->"
# 每境两套三星对策，先物理后法术。只引用同境已有玩家牌，不额外发牌。
COUNTERS = {
    "木": ((("金", 4), ("金", 3)), (("水", 1), ("木", 4))),
    "土": ((("金", 3), ("金", 5)), (("金", 2), ("水", 1))),
    "水": ((("土", 1), ("金", 3)), (("水", 5), ("火", 5))),
    "火": ((("木", 5), ("金", 5)), (("金", 2), ("火", 4))),
    "金": ((("金", 2), ("金", 4)), (("水", 5), ("水", 1))),
}


def counter_pairs():
    """从已有卡牌读取能量和描述，保证建议可在一回合内执行。"""
    # 用编号关联，重命名时读到的仍是最新名称。
    index = {(c.biome, c.school, c.slot): c for c in cards.load_cards()}
    # 两套建议都可以通过同境普通刻印获得，不依赖高星牌。
    pairs = {}
    for biome, options in COUNTERS.items():
        pairs[biome] = []
        for pair in options:
            # 顺序影响武势、破甲、引爆等连携，按定义顺序保留。
            hand = [index[(biome, school, slot)] for school, slot in pair]
            if any(c.stars != 3 for c in hand) or sum(c.cost for c in hand) > 100:
                raise ValueError(f"{biome}境推荐需要重新选择")
            pairs[biome].append([dict(name=c.name, cost=c.cost, text=cards.render_combat(c)[1]) for c in hand])
    return pairs


def entry(unit, notes, loot, items, rates):
    """将展示所需内容从编译后的资源和作者原稿中提取出来。"""
    # 物防较薄时走物理，等抗时给高速怪选择物理方向，慢速怪尝试法术。
    _, armor, _, resist = unit.stats
    # 两个选项都能在图鉴查看，默认只展开一组。
    preferred = int(armor > resist or (armor == resist and unit.speed <= 100))
    # 怪物所在生态的基础原料、遗珍和武器均通过原物品清单取名。
    biome = cards.BIOMES[unit.biome]
    # 概率分母为已经触发的本境采集遭遇，包含返回旧组的份额。
    day, night, old, native = rates
    # 本地组一份权重，其他四个属性各占一个单位权重。
    share = (100 - old) * (native if unit.biome == unit.school else 1) / (native + len(cards.SCHOOLS) - 1)
    # 展示按配置的命中顺序逐招列出，无需从描述推断预告类型。
    moves = [dict(name=move.name, text=notes[move.slug][0], kind=notes[move.slug][1]) for move in unit.moves]
    return dict(id=unit.slug, name=unit.name, school=unit.school, stage=unit.biome, role=unit.role, rank=unit.rank,
                hp=unit.hp, speed=unit.speed, stats=unit.stats, pierce=unit.penetration,
                order=unit.order, second=unit.second, moves=moves, hint=unit.hint, preferred=preferred,
                chance=[round(share * table[unit.slot - 1] / sum(table), 6) for table in (day, night)],
                draws=loot[unit.rank][0], weights=loot[unit.rank][1:],
                items=[unit.material, items[biome + "_essence"]["name"], unit.school + "卡胚", "通用卡胚",
                       items[biome + "_relic_weapon"]["name"], items["leather"]["name"]])


def mechanics(data, loot, rates):
    """生成完整可检索的战斗参数、循环、掉落与每招说明。"""
    # 每境共用同一日夜权重，单怪条件概率另在图鉴显示。
    day, night, old, native = rates
    # 所有伤害均为 DamageEffect 的基础威力，文档不能误写为最终扣血。
    lines = [
        "## 五境怪物数值表", "",
        f"[五境怪物图鉴](五境怪物图鉴.html)收录五行各 30 种，共 {len(data)} 种新怪，合计 "
        f"{sum(len(u['moves']) for u in data)} 个敌方专用招式。每境每系 6 种，含普通 4、精英 1、首领 1。"
        "前两境练习读招，中段引入连续行动与状态消费，后两境检验防御和构筑。稀有首领是采集遭遇，不锁地图通行。", "",
        "### 遭遇入口与昼夜分布", "",
        "60 个房间、378 个采集候选使用所在境的遭遇标签。木、土、水、火、金境的候选数为 94、72、75、67、70。"
        "操作依次经过采集行为、世界交互协调器和 `Main/Gameplay/EncounterManager`。同标签有 3 条规则，"
        "每条独立尝试，首次命中就停止。每次尝试昼 4%、夜 12%，无装备修正时合计昼 11.5264%、夜 31.8528%。"
        "夜间装备倍率乘在每条规则的 12% 上。", "",
        f"正式单怪命中后 {old}% 从本境原有普通怪中等概率选 1 只（木 8、土 11、水 10、火 4、金 18），"
        f"{100-old}% 用 `resources/encounters/biome_bestiary.tres` 选新怪。"
        f"本境属性权重 {native}，另外四系各 1。各系内部按下表抽一个槽位。"
        "以木境白天为例，千枝鹿母在已经触发的遭遇中占 85% × 50% × 4% = 1.7%，"
        "折成单次采集约 0.196%。没有池、路径丢失或整组权重为 0 时使用原组，不重掷遇敌概率。", "",
        "| 时段 | 普通 1 | 普通 2 | 普通 3 | 普通 4 | 精英 | 首领 |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
        "| 白天 | " + " | ".join(f"{w}%" for w in day) + " |",
        "| 夜晚 | " + " | ".join(f"{w}%" for w in night) + " |", "",
        "### 数值与读招", "",
        "战斗元素编号为木 1、土 4、水 3、火 5、金 2。表中数值为原始资源，正式战斗另套用地形、日期和状态修正。"
        "每日成长率六项均为 0。所有新怪固定物穿、固定法穿、基础暴击率、闪避率、吸血率都为 0，基础暴伤 1.5 倍。"
        "百分比穿透列依次为物理和法术。等级成长字段沿用物攻 25、物防 20、法强 30、法抗 20、速度 5，"
        "生命与其余项目成长 0。新怪使用敌对阵营 0，不消耗能量，每次行动 1 招，无额外冷却。", "",
        "招式从 1 开始编号。头顶预告在玩家回合锁定，右键详情按相同编号展示。循环读到末尾回到开头。"
        "首领在下一次选招时如生命 ≤50%，从第二循环的第 4 招开始并永久切换。已预告的招式不会被打断。"
        "例如千枝鹿母正常按 1→2→3 循环，半血后的新计划从 4→1→2→3 开始。"
        "旧怪物未配置循环时仍然随机。角色死亡释放后，其施加的状态按无来源清理。", "",
        "招式中的物伤和法伤为基础威力，乘号后为段数。效果按箭头先后执行，方括号内单独判断。"
        "孢毒、灼烧、缠藤、破绽、护盾等与玩家共用[战斗状态与读表规则](#战斗状态与读表规则)。"
        "护盾到施法者下一次行动开始时消失，半血判断使用当下生命。", "",
        "### 新怪掉落", "",
        "原料、遗珍和遗珍武器由地图决定，属性卡胚由怪物五行决定。每次独立放回抽取，命中一项发 1 件，"
        "不直接掉落玩家卡或敌方招式。普通怪沿用旧池分布，精英和首领增加抽数和高价值材料占比。", "",
        "| 档位 | 次数 | 原料 | 遗珍 | 属性卡胚 | 通用卡胚 | 遗珍武器 | 皮革 | 至少 1 件遗珍武器 |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for rank, (draws, *weights) in loot.items():
        # 概率用补集计算，不能将单抽概率直接乘以掉落次数。
        weapon = 1 - (1 - weights[4] / 100) ** draws
        lines.append(f"| {rank} | {draws} | " + " | ".join(f"{w}%" for w in weights) + f" | {weapon:.4%} |")
    for biome in cards.BIOMES:
        # 按地图分表，第一张查属性和循环，第二张查编号对应的详细威力。
        group = [u for u in data if u["stage"] == biome]
        lines.extend(["", f"### {biome}境怪物", "",
                      f"遗珍为{group[0]['items'][1]}，遗珍武器为{group[0]['items'][4]}。属性和招式均按缩放前的数值列出。", "",
                      "| 名称 | 五行 | 档位 | 战型 | 生命 | 物攻 | 物防 | 法强 | 法抗 | 速度 | 双穿率 | 普通循环 | 半血循环 | 原料 | 编号 |",
                      "| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- | --- | --- |"])
        for u in group:
            # 不省略 0 穿透或空缺的第二阶段，便于跨关卡核对。
            stats = " | ".join(str(n) for n in u["stats"])
            lines.append(f"| {u['name']} | {u['school']} | {u['rank']} | {u['role']} | {u['hp']} | {stats} | "
                         f"{u['speed']} | {u['pierce'][0]}% / {u['pierce'][1]}% | {'→'.join(u['order'])} | "
                         f"{'→'.join(u['second']) or '—'} | {u['items'][0]} | {u['id']} |")
        lines.extend(["", f"#### {biome}境敌方招式", "",
                      "| 怪物 | 招式 | 预告 | 目标与结算顺序 |", "| --- | --- | --- | --- |"])
        for u in group:
            for number, move in enumerate(u["moves"], 1):
                lines.append(f"| {u['name']} | {number} {move['name']} | {move['kind']} | {move['text'].splitlines()[0]} |")
    return "\n".join(lines)


def guide_files(units, notes, loot, items, rates):
    """同时得到可离线查询的图鉴和完整数值表，拒绝重写边界损坏的正文。"""
    # 按地图、同境属性优先、属性顺序、编号稳定排序，筛选后组内顺序保持不变。
    order = list(cards.BIOMES)
    # 图鉴显示名不参与稳定定位，浏览器可以按编号分享同一只怪物。
    ordered = sorted(units, key=lambda u: (order.index(u.biome), u.biome != u.school, order.index(u.school), u.slot))
    # 所有展示文本只使用已通过构建器校验的数据。
    data = [entry(unit, notes, loot, items, rates) for unit in ordered]
    # 复用游戏自有的五行图标，嵌入后离开仓库也可单文件查表。
    icons = {}
    for school, filename in cards.SCHOOLS.items():
        # SVG 来自固定受管目录，不接受表格提供的外部链接。
        source = cards.ROOT / "res/skillcard/elemental" / f"{filename}_icon.svg"
        icons[school] = "data:image/svg+xml;base64," + base64.b64encode(source.read_bytes()).decode("ascii")
    # 结构化数据不作为 HTML 解析，防止描述意外破坏页面。
    payload = json.dumps(dict(units=data, pairs=counter_pairs(), icons=icons),
                         ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")
    # 保留文档其他章节的所有文本和原有顺序。
    path = "docs/游戏机制与玩法内容.md"
    # 文档位于项目根下，不依赖生成时的工作目录。
    text = (cards.ROOT / path).read_text(encoding="utf-8")
    if text.count(BEGIN) != 1 or text.count(END) != 1 or not text.index(BEGIN) < text.index(END) < text.index("## 五生态物品与制作内容"):
        raise ValueError("五境怪物数值表标记不正确，已保留文档")
    # 模板和最终单文件分开，前者便于维护，后者可直接双击打开。
    template = Path(__file__).with_name("bestiary_catalog.html").read_text(encoding="utf-8")
    return {
        path: text.split(BEGIN)[0] + BEGIN + "\n\n" + mechanics(data, loot, rates) + "\n\n" + END + text.split(END)[1],
        "docs/五境怪物图鉴.html": template.replace("<!-- BESTIARY_DATA -->", payload),
    }
