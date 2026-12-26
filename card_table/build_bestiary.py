"""从五份手写怪物表生成原生资源、遭遇池和图鉴。默认只检查，不改动现有表格。"""

import argparse
import csv
import json
from dataclasses import dataclass

if __package__:
    from . import build_biome_skills as cards
    from . import export_current_cards as sync
    from .bestiary_guide import guide_files
else:
    import build_biome_skills as cards
    import export_current_cards as sync
    from bestiary_guide import guide_files

# 输入位置不依赖用户的启动目录，工具和手写表不会进入游戏包。
ROOT = cards.ROOT
# 每境的基础攻、防。攻防比值在运行时仍走 DamageFormula。
BASE = {"木": (70, 50), "土": (96, 79), "水": (123, 105), "火": (151, 133), "金": (180, 160)}
# 按物攻、物防、法强、法抗排列，单位为基础值的百分比。生命、速度逐只填写。
ROLES = {
    "猛攻": (122, 103, 68, 72), "迅袭": (110, 74, 83, 80),
    "铁卫": (103, 147, 69, 66), "术师": (68, 72, 122, 103),
    "灵袭": (83, 80, 110, 74), "灵卫": (69, 66, 103, 147),
    "双修": (100, 94, 100, 94), "重躯": (109, 117, 103, 116),
}
# 每境每种属性有六个固定位置，第一、二种普通怪分别偏好昼间和夜间。
RANKS = ("普通", "普通", "普通", "普通", "精英", "首领")
# 高阶怪的主要额外压力来自生命、变招和组合，防止把全部属性同时倍增。
POWER = {"普通": 100, "精英": 106, "首领": 112}
# 火、金两境的物穿率和法穿率，按普通、精英、首领排列。与表格一样按百分数填，前期没有穿透。
PIERCE = {"火": ((4, 3), (8, 5), (13, 9)), "金": ((14, 9), (25, 18), (36, 26))}
# 掉落依次为次数、原料、遗珍、属性胚、通用胚、遗珍武器和皮革的权重。每档权重合计 100。
LOOT = {"普通": (3, 40, 15, 30, 5, 2, 8), "精英": (4, 32, 19, 31, 8, 3, 7),
        "首领": (5, 22, 24, 30, 12, 5, 7)}
# 遭遇已经命中以后才使用这些权重，前四位普通怪，后两位精英和首领。
DAY = (30, 12, 20, 20, 14, 4)
# 夜间只提高第二只普通怪与高阶怪的相对权重。
NIGHT = (12, 30, 18, 16, 18, 6)
# 老怪组的完整保留比例。命中原组时不拆分、不重复抽取。
LEGACY = 15
# 每个外来属性权重为 1，本地属性占 4/8。
NATIVE = 4
# 只在构建时查物品清单，战斗中掉落池直接引用物品资源。
ITEMS = json.loads((ROOT / "resources/content/content_manifest.json").read_text(encoding="utf-8"))["items"]
# 人工表中的中文名必须能唯一定位本境原料。
RAW = {item["name"]: item for item in ITEMS.values() if item["kind"] == "材料"}
# 只读取四个明确列名，漏填中间槽位不能让后续技能自动向前移动。
COLUMNS = ("招式一", "招式二", "招式三", "招式四")


@dataclass(frozen=True)
class Move(cards.Card):
    """与技能牌共用效果语法和战斗资源，编号独立，不生成玩家物品。"""

    # 一只怪物内从 1 开始的技能编号。
    number: int

    @property
    def slug(self):
        """稳定编号不依赖名称或列表排序。"""
        return f"yao_{cards.BIOMES[self.biome]}_{cards.SCHOOLS[self.school]}_{self.slot:02}_{self.number}"

    @property
    def path(self):
        """战斗技能放在独立子目录，避免写入玩家卡池。"""
        return f"resources/combat_skills/bestiary/{cards.BIOMES[self.biome]}/{cards.SCHOOLS[self.school]}/{self.slug}.tres"


@dataclass(frozen=True)
class Monster:
    """怪物静态设计。两个循环与战斗中的位置计数器相互独立。"""

    # 怪物属性只决定战斗五行、技能五行与属性卡胚。
    school: str
    # 所在地图决定基础强度、产出原料和遗珍。
    biome: str
    # 本境本系中的位置，范围为 1～6。
    slot: int
    # 怪物牌标题，预留最多六个汉字。
    name: str
    # 决定基础攻防偏向的战型名。
    role: str
    # 未应用地形浮动时的生命上限。
    hp: int
    # ATB 的基础速度，超过 100 时可能快于无装备角色。
    speed: int
    # 原料直接采用清单里的实际中文物品名。
    material: str
    # 普通行动顺序，编号从 1 开始。
    order: str
    # 首领变招后的独立循环，其他怪物留空。
    second: str
    # 每项均为有独立资源标识的招式。
    moves: tuple
    # 只显示在策划图鉴中的具体应对建议。
    hint: str

    @property
    def rank(self):
        """位置和掉落档位一一对应。"""
        return RANKS[self.slot - 1]

    @property
    def slug(self):
        """取招式稳定编号中共享的怪物部分。"""
        return self.moves[0].slug.rsplit("_", 1)[0]

    @property
    def path(self):
        """怪物按地图和战斗元素分目录，金境和金属性的英文键分别是 gold 和 metal。"""
        return f"resources/monster/biomes/{cards.BIOMES[self.biome]}/{cards.SCHOOLS[self.school]}/{self.slug}.tres"

    @property
    def drop_path(self):
        """分离掉落池，单怪独立调权，不共享可写配置。"""
        return f"resources/content/drops/bestiary/{cards.BIOMES[self.biome]}/{self.slug}.tres"

    @property
    def stats(self):
        """逐个返回物攻、物防、法强和法抗，正数四舍五入。"""
        # 地图基础不和战斗五行混用。精英和首领只额外提高双攻。
        attack, guard = BASE[self.biome]
        return tuple((ratio * (guard * 100 if i % 2 else attack * POWER[self.rank]) + 5000) // 10000
                     for i, ratio in enumerate(ROLES[self.role]))

    @property
    def penetration(self):
        """对高防角色施加一定压力，物理穿透略高以匹配守御套的偏科。"""
        if self.biome not in PIERCE:
            return 0, 0
        return PIERCE[self.biome][max(0, self.slot - 4)]


def parse_move(school, biome, slot, number, raw):
    """验证敌人能实际施放的动作，并从目标范围自动选择自身或单体。"""
    # 名称和动作以第一个空格分界，后续所有动作按书写顺序执行。
    name, _, sequence = raw.partition(" ")
    # 初步解析条件与动作，再根据施加对象决定目标类型。
    parsed = list(cards.Card(school, biome, slot, name, 0, "单", sequence).actions())
    if not parsed or not name or not any(not cond for cond, *_ in parsed):
        raise ValueError(f"招式缺少名称或无条件动作 {raw}")
    # 敌人没有手牌和能量，普通单人战也没有第二个可选玩家。
    if any(key in "抽能" or cond in ("余", "竭", "孤", "众", "败") for cond, _, key, *_ in parsed):
        raise ValueError(f"敌方不可用的动作 {raw}")
    # 保证多段、汲取和蓄锋都在正确的技能作用域触发。
    keys = [key for _, _, key, *_ in parsed]
    if any(k in "物法" for k in keys):
        if "锋" in keys or "连" in keys or not any(not c and k in "物法" for c, _, k, *_ in parsed):
            raise ValueError(f"蓄力或攻击时序不安全 {raw}")
    if "汲" in keys and not any(key in "物法" for key in keys[keys.index("汲") + 1:]):
        raise ValueError(f"汲取后缺少本回合攻击 {raw}")
    # 读敌方条件的治疗也必须指向玩家，治疗本身仍由效果选择施法者。
    aimed = any(k not in cards.SELF + "盾愈伤" or c in ("斩", "盛", "湿", "毒", "缚", "裂", "燃", "寒", "破")
                for c, _, k, *_ in parsed)
    return Move(school, biome, slot, name, 0, "单" if aimed else "自", sequence, number)


def read_monster(school, row):
    """解析单只怪物。表格错误都在打开任何输出文件前抛出。"""
    # 表内两种键分别指定地图和该属性的编号。
    biome, slot = row["地图"], int(row["编号"])
    if biome not in BASE or slot not in range(1, len(RANKS) + 1):
        raise ValueError(f"地图或位置错误 {row}")
    # 三个常驻技能，首领有第四个专属技能。
    count = 4 if RANKS[slot - 1] == "首领" else 3
    if any(bool(row[k]) != (i < count) for i, k in enumerate(COLUMNS)):
        raise ValueError(f"招式槽位不完整 {row}")
    # 招式的位置也是头顶预告与详情面板使用的编号。
    moves = tuple(parse_move(school, biome, slot, i + 1, row[k]) for i, k in enumerate(COLUMNS[:count]))
    # 半血后从第二条循环开头出招，切换时不打断已预告招式。
    unit = Monster(school, biome, slot, row["怪物"], row["战型"], int(row["生命"]), int(row["速度"]),
                   row["原料"], row["循环"], row["半血"], moves, row["应对"])
    if (not 1 <= len(unit.name) <= 6 or not unit.hint or unit.role not in ROLES
            or unit.hp <= 0 or unit.speed <= 20 or set(unit.order) != set("123")
            or (count == 3 and unit.second) or (count == 4 and
            (not unit.second.startswith("4") or not set(unit.second) <= set("1234")))):
        raise ValueError(f"怪物属性或循环无效 {row}")
    if not RAW.get(unit.material, {}).get("id", "").startswith(cards.BIOMES[biome] + "_"):
        raise ValueError(f"原料不属于本境 {row}")
    for cycle in (unit.order, unit.second):
        # 不生成无法结束的纯防御循环。
        if cycle and not any(k in "物法" and not c for step in cycle
                             for c, _, k, *_ in moves[int(step) - 1].actions()):
            raise ValueError(f"{unit.name} 的循环没有攻击")
    return unit


def read_units():
    """校验全池的稳定编号、战术与名称。拒绝与表格系统按中文名查找的技能重名。"""
    # 只接受固定的五份输入，表格内容不会成为可写路径。
    units = []
    for school, filename in cards.SCHOOLS.items():
        with (ROOT / "card_table/bestiary" / f"{filename}.csv").open(encoding="utf-8-sig") as stream:
            units.extend(read_monster(school, row) for row in csv.DictReader(stream))
    # 每境六只乘五行，各档都有相同数量的样本。
    count = len(BASE) * len(cards.SCHOOLS) * len(RANKS)
    if len(units) != count or len({unit.slug for unit in units}) != count:
        raise ValueError("必须每境每系恰好六只，编号各不重复")
    if len({tuple(move.sequence for move in unit.moves) for unit in units}) != count:
        raise ValueError("出现完全相同的招式组合")
    # 跳过本工具管理的路径，重复构建时不把自己的同名输出算作冲突。
    names = {sync.parse_scalar(p.read_text(encoding="utf-8"), "MonsterName") for p in sync.MONSTER_DIR.rglob("*.tres")
             if not p.is_relative_to(sync.MONSTER_DIR / "biomes")}
    # 玩家表里填写中文技能名时也会遍历没有对应物品牌的旧战斗技能。
    skills = {sync.parse_scalar(p.read_text(encoding="utf-8"), "CardName") for p in sync.COMBAT_SKILL_DIR.rglob("*.tres")
              if not p.is_relative_to(sync.COMBAT_SKILL_DIR / "bestiary")}
    for unit in units:
        if unit.name in names:
            raise ValueError(f"怪物重名 {unit.name}")
        names.add(unit.name)
        for move in unit.moves:
            if move.name in skills:
                raise ValueError(f"招式重名 {unit.name} / {move.name}")
            skills.add(move.name)
    return units


def packed(numbers):
    """按 Godot 原生数组格式保存循环编号与槽位权重。"""
    return "PackedInt32Array(" + ", ".join(str(n) for n in numbers) + ")"


def render_monster(unit):
    """复用已有表格工具的技能条目、属性块生成器，允许编辑器正常导入导出。"""
    # 先写固定字段，之后按原编辑器的写入顺序补全技能和全部属性。
    template = f'''[gd_resource type="Resource" format=3]

[ext_resource type="Script" path="{sync.MONSTER_SCRIPT}" id="monster_script"]
[ext_resource type="Resource" path="res://{unit.drop_path}" id="drop"]
[ext_resource type="Script" path="{sync.MONSTER_SKILL_ENTRY_SCRIPT}" id="csv_entry_script"]
[ext_resource type="Script" path="{sync.MONSTER_SKILL_SET_SCRIPT}" id="csv_set_script"]
[ext_resource type="Script" path="{sync.STARTING_STATS_SCRIPT}" id="csv_stats_script"]

[resource]
script = ExtResource("monster_script")
MonsterName = {cards.literal(unit.name)}
encounter_rank = {max(0, unit.slot - 4)}
ElementalProperty = {cards.ELEMENTS[unit.school]}
Faction = 0
drop_pool = ExtResource("drop")
SkillSet = SubResource("CSV_MonsterSkillSet")
InitialAttributes = SubResource("CSV_StartingStats")
'''
    # 从同一张表取得展示顺序，不按中文名重新排序。
    text = sync.update_monster_skillset(template, ["res://" + move.path for move in unit.moves])
    # 原字段是浮点数。保留与导入器相同的数字格式，避免无改动导入改写资源。
    values = {field: f"{value}.0" for field, value in zip(
        ("base_phys_atk", "base_phys_def", "base_mag_power", "base_mag_resist",
         "base_speed", "base_max_health"), (*unit.stats, unit.speed, unit.hp))}
    values["base_phys_penetration_rate"] = str(unit.penetration[0])
    values["base_magic_penetration_rate"] = str(unit.penetration[1])
    text = sync.update_monster_stats(text, values)
    # 两个循环都挂在技能集合上，地形倍率复制怪物时仍能原样保留。
    order = "\naction_order = " + packed(unit.order)
    if unit.second:
        order += "\ndesperate_order = " + packed(unit.second)
    return text.replace('\n[sub_resource type="Resource" id="CSV_StartingStats"]',
                        order + '\n\n[sub_resource type="Resource" id="CSV_StartingStats"]')


def render_drop(unit):
    """原料和遗珍按所在境，属性卡胚按怪物战斗属性，不受地图编号差异影响。"""
    # 使用现有掉落池，角色击败敌人后仍需胜利才会投放。
    text = cards.ResourceText()
    # entries 是带具体资源类型的数组，必须引用 MonsterDropEntry 脚本。
    entry = text.ref("resources/loot/monster_drop_entry.gd")
    # 本地原料均为八种原材料之一，不能替换为其他档位的高阶成品。
    biome = cards.BIOMES[unit.biome]
    # 概率与路径顺序固定，在加载前先检查所有物品是否真实存在。
    paths = [RAW[unit.material]["path"], ITEMS[biome + "_essence"]["path"],
             f"items/imprint/{cards.SCHOOLS[unit.school]}_embryo.tres", "items/imprint/universal_embryo.tres",
             ITEMS[biome + "_relic_weapon"]["path"], ITEMS["leather"]["path"]]
    # 抽取次数单独读取，每次按整数权重有放回抽取。
    draws, *weights = LOOT[unit.rank]
    if len(paths) != len(weights) or sum(weights) != 100 or not all((ROOT / path).is_file() for path in paths):
        raise ValueError(f"{unit.name} 掉落配置异常")
    # 共享物品数据，掉落实例由引擎中的 RollLoot 构造。
    entries = [text.block("resources/loot/monster_drop_entry.gd",
                          dict(drop_weight=w, drop_item=text.ref(p, "Resource"))) for p, w in zip(paths, weights)]
    text.block("resources/loot/monster_drop_pool.gd",
               dict(draw_count=draws, entries=f"Array[{entry}]([{', '.join(entries)}])"), True)
    return text.finish()


def legacy_habitats():
    """无参数，返回按实际地图归属划分的旧怪路径，怪物自身五行不决定栖息地。"""
    # 地形整合清单同时控制掉落和原主场景遭遇组，不能按名字或招式反推区域。
    content = json.loads((ROOT / "resources/content/content_manifest.json").read_text(encoding="utf-8"))
    # 固定路线顺序，组内沿用原始清单次序，三个旧入口都由同一份表抽取。
    pools = {region: [] for region in cards.BIOMES.values()}
    # 一只怪物只能占一个名额，同名资源重复会导致其遇敌率翻倍。
    seen = set()
    for monster in content["monsters"]:
        # 验证完整路径，避免纳入开发用测试怪或尚未落地的设计稿。
        path = monster["path"]
        if path in seen or not (ROOT / path).is_file() or not path.startswith("resources/monster/"):
            raise ValueError(f"重复或不存在的旧怪资源 {path}")
        seen.add(path)
        pools[monster["biome"]].append("res://" + path)
    if len(seen) != 51 or not all(pools.values()):
        raise ValueError("旧怪清单不完整，请先运行五生态整合步骤")
    return pools


def render_bestiary(units):
    """第一组固定为本境属性，其他四组各占一份，组内按编号排序。"""
    # 目录清单仅包含路径，避免在进入主页时就加载 475 个招式。
    groups = []
    for biome, label in cards.BIOMES.items():
        # 分组顺序不依赖策划输入行的位置。
        schools = [biome] + [school for school in cards.SCHOOLS if school != biome]
        # 组内顺序与昼夜权重一一对应。
        local = sorted((unit for unit in units if unit.biome == biome),
                       key=lambda unit: (schools.index(unit.school), unit.slot))
        # Godot 引擎负责导出包内部文本路径到二进制资源的映射。
        refs = ", ".join(cards.literal("res://" + unit.path) for unit in local)
        groups.append(f'&"{label}_encounter": PackedStringArray({refs})')
    # 确认命中原组后才在本境等概率选择，不为额外怪物创建新的几率判定。
    originals = []
    for label, paths in legacy_habitats().items():
        # 路径索引与新怪一致，未遇到的原有怪物不提前加载。
        refs = ", ".join(map(cards.literal, paths))
        originals.append(f'&"{label}_encounter": PackedStringArray({refs})')
    # 与 Resource 的导出字段同名，参数可在检查器逐项检查。
    text = cards.ResourceText()
    text.block("resources/encounters/biome_bestiary.gd", dict(
        legacy_percent=LEGACY, native_weight=NATIVE, day_weights=packed(DAY), night_weights=packed(NIGHT),
        habitats="Dictionary[StringName, PackedStringArray]({\n" + ",\n".join(groups) + "\n})",
        legacy_habitats="Dictionary[StringName, PackedStringArray]({\n" + ",\n".join(originals) + "\n})"), True)
    return text.finish()


def generate(units):
    """先构造全部资源和逐招说明，再统一写入或检查。"""
    # 显式索引也可以核对生产环境实际绑定的路径。
    outputs = {"resources/encounters/biome_bestiary.tres": render_bestiary(units)}
    # 名称与描述来自真正生成的招式，图鉴不再复制一份威力表。
    notes = {}
    for unit in units:
        outputs[unit.path] = render_monster(unit)
        outputs[unit.drop_path] = render_drop(unit)
        for move in unit.moves:
            # 只生成战斗资源，不生成技能卡和交易道具。
            content, description, category, _ = cards.render_combat(move, enemy=True)
            outputs[move.path] = content
            notes[move.slug] = (description, ("攻击", "防御", "状态")[category - 1])
    return outputs, notes


def refresh_tables(units):
    """增量刷新怪物表，保留旧怪物和技能牌的未发布数值。"""
    if sync.PENDING_XLSX_FILE.exists():
        raise ValueError("存在待应用工作簿，已保留原表")
    # 玩家牌保持每一个原始单元格不变，避免无关的修改混入怪物表。
    player_rows = sync.read_csv_rows(sync.SKILL_CSV)
    # 旧怪物的表内数值可能正在设计，不能用资源默认值覆盖。
    original = sync.read_csv_rows(sync.MONSTER_CSV)
    if sync.XLSX_FILE.exists():
        for sheet, rows, headers in ((1, player_rows, sync.SKILL_HEADERS), (2, original, sync.MONSTER_HEADERS)):
            # 两份表格存在冲突时不帮用户自动选择任意一边。
            head, cells = sync.read_xlsx_sheet_table(f"xl/worksheets/sheet{sheet}.xml")
            if head != headers or rows != cells:
                raise ValueError("工作簿与 CSV 尚未同步，已保留原表")
    # 限定完整路径，不模糊匹配同名前缀。
    paths = {"res://" + unit.path for unit in units}
    # 通过与编辑器导出同一入口，确保名称能重新找到战斗技能。
    _, assignments, _ = sync.collect_monster_skill_map()
    # 只合并本次管理的行，保留其他行的相对顺序。
    rows = [row for row in sync.collect_monster_rows(assignments) if row["resource_path"] in paths]
    if len(rows) != len(paths):
        raise ValueError("怪物资源不完整，无法更新表格")
    # 完整引用与路径校验成功后才写入文件。
    updated = [row for row in original if row["resource_path"] not in paths] + rows
    sync.validate_import_rows(sync.SKILL_HEADERS, player_rows, sync.MONSTER_HEADERS, updated)
    if updated == original and sync.XLSX_FILE.exists():
        print("怪物表已同步，无需写入。")
        return
    if sync.XLSX_FILE.exists() and not sync.xlsx_is_writable(sync.XLSX_FILE):
        raise ValueError("卡牌工作簿正在使用，已保留原表")
    if sync.write_xlsx_workbook(player_rows, updated) != sync.XLSX_FILE:
        raise ValueError("工作簿被占用，已输出 pending 文件，CSV 保留原值")
    if updated != original:
        sync.write_csv_rows(sync.MONSTER_CSV, sync.MONSTER_HEADERS, updated)
    sync.write_sync_state()
    print(f"同步 {len(rows)} 种新怪，共 {len(updated)} 行怪物，保留 {len(player_rows)} 行技能。")


def main():
    """无参数时只读，显式指定写入才能重新生成文件。"""
    # 资源输出与表格刷新互相独立，允许在本地开展未同步的调参。
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="更新五境怪物资源与图鉴")
    parser.add_argument("--refresh-tables", action="store_true", help="核对并增量更新怪物 CSV 与工作簿")
    # 选项只控制落盘行为，不跳过校验。
    options = parser.parse_args()
    # 所有怪物均在生成前通过完整性检查。
    units = read_units()
    # 引擎资源与可读说明来自同一批数据。
    outputs, notes = generate(units)
    outputs.update(guide_files(units, notes, LOOT, ITEMS, (DAY, NIGHT, LEGACY, NATIVE)))
    cards.write_or_check(outputs, options.write)
    if options.refresh_tables:
        refresh_tables(units)
    print(f"校验通过，共 {len(units)} 种怪物，{len(notes)} 个独立招式。")


if __name__ == "__main__":
    main()
