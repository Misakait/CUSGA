"""只读检查五境怪物、战斗资源、选怪概率、图鉴与策划表。"""

import json
import re
import unittest
from collections import Counter

if __package__:
    from . import build_bestiary as builder, export_current_cards as sync
    from . import report_bestiary as report
else:
    import build_bestiary as builder
    import export_current_cards as sync
    import report_bestiary as report


class BestiaryTests(unittest.TestCase):
    """使用生产编译器生成预期内容，并独立检查接入位置和技能顺序。"""

    @classmethod
    def setUpClass(cls):
        """一次读入全部策划输入，测试不接触编辑器或用户工作簿。"""
        # 六个位置和战斗属性由各自的表格决定。
        cls.units = builder.read_units()
        # 内存中的期望文件必须与检入资源逐字一致。
        cls.outputs, cls.notes = builder.generate(cls.units)

    def test_roster(self):
        """每境必须有五系，且每系在同一地图有四普通、一精英、一首领。"""
        self.assertEqual(Counter(u.rank for u in self.units), {"普通": 100, "精英": 25, "首领": 25})
        self.assertEqual(len({u.name for u in self.units}), 150)
        self.assertEqual(len({m.name for u in self.units for m in u.moves}), 475)
        self.assertEqual(len({tuple(m.sequence for m in u.moves) for u in self.units}), 150)
        for school in "木金水土火":
            for stage in "木土水火金":
                # 同一地图同一属性的六个位置必须各出现一次。
                group = [u for u in self.units if u.school == school and u.biome == stage]
                self.assertEqual(sorted(u.slot for u in group), list(range(1, 7)))
                for unit in group:
                    self.assertEqual(len(unit.moves), 4 if unit.rank == "首领" else 3)
                    self.assertEqual(set(unit.order), set("123"))
                    self.assertEqual(unit.second.startswith("4"), unit.rank == "首领")

    def test_stats_and_rewards(self):
        """按档位比较平均耐久与主攻，允许同图高速怪与重甲怪有不同的生命。"""
        for rank, draws in (("普通", 3), ("精英", 4), ("首领", 5)):
            # 用严格递增的组均值验证跨图成长，不用错位的单个属性做假设。
            previous = (0, 0)
            for stage in "木土水火金":
                # 样本数量在同一档五境一致，比较总和等同于比较均值。
                group = [u for u in self.units if u.biome == stage and u.rank == rank]
                # 铁卫法强、术师物攻偏低，用较高一侧衡量进攻基础。
                current = (sum(u.hp for u in group), sum(max(u.stats[::2]) for u in group))
                self.assertTrue(all(a < b for a, b in zip(previous, current)))
                previous = current
                for unit in group:
                    # 六项均为单次抽取权重，整池必须是 100。
                    pool = self.outputs[unit.drop_path]
                    weights = [int(w) for w in re.findall(r"drop_weight = (\d+)", pool)]
                    self.assertEqual((len(weights), sum(weights)), (6, 100))
                    self.assertIn(f"draw_count = {draws}", pool)
                    self.assertIn(f'/{builder.cards.BIOMES[stage]}_relic_weapon.tres"', pool)
                    self.assertIn(f'/imprint/{builder.cards.SCHOOLS[unit.school]}_embryo.tres"', pool)

    def test_combos(self):
        """蓄力要在下一招用上，破甲等效果要有对应攻击。第二阶段单独检查。"""
        for unit in self.units:
            for cycle in (unit.order, unit.second):
                # 同速时，非叠层的攻防修正仅能覆盖本招余下部分和下一招。
                matching = {"武": "物", "灵": "法", "暴": "物法", "湿": "法", "裂": "物"}
                # 有些招式连续重复，要求每种增益至少有一次实际用途。
                active = set()
                paid_off = set()
                for step, index in enumerate(cycle):
                    # 末尾蓄力会跨越循环起点。
                    move = unit.moves[int(index) - 1]
                    following = unit.moves[int(cycle[(step + 1) % len(cycle)]) - 1]
                    actions = list(move.actions())
                    for pos, (_, _, key, _, _) in enumerate(actions):
                        if key not in matching:
                            continue
                        active.add(key)
                        if any(a[2] in matching[key] or a[0] == key
                               for a in actions[pos + 1:] + list(following.actions())):
                            paid_off.add(key)
                    keys = {a[2] for a in move.actions()}
                    if keys.isdisjoint("锋连"):
                        continue
                    # 复弦只在多段攻击时消耗，普通攻击不能兑现。
                    self.assertTrue(any(not cond and k in "物法" and ("连" not in keys or n > 1)
                                        for cond, _, k, _, n in following.actions()), unit.name)
                self.assertEqual(paid_off, active, unit.name)

    def test_unusable_moves_rejected(self):
        """缺少行动条件、费用系统或有效攻击的配置不能进入战斗。"""
        for move in ("错误 抽1", "错误 能5", "错误 余?物30", "错误 汲 盾3", "错误 连 物30x2", "错误 毒!愈7"):
            with self.assertRaises(ValueError, msg=move):
                builder.parse_move("木", "木", 1, 1, move)

    def test_files_and_habitats(self):
        """资源完整，房间实际引用的地形与采集标签属于相同的地图。"""
        self.assertEqual(len(self.outputs), 776)
        for path, expected in self.outputs.items():
            self.assertEqual((builder.ROOT / path).read_text(encoding="utf-8"), expected, path)
        # 旧生态整合清单中的场景路径是运行时进入地图的入口。
        content = json.loads((builder.ROOT / "resources/content/content_manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(Counter(m["biome"] for m in content["maps"]), dict.fromkeys(builder.cards.BIOMES.values(), 12))
        for room in content["maps"]:
            # 找到声明和赋值，避免只检查文本中是否出现过文件名。
            scene = (builder.ROOT / room["scene"]).read_text(encoding="utf-8")
            binding = re.search(r'terrain_profile = ExtResource\("([^"]+)"\)', scene)
            self.assertIsNotNone(binding, room["scene"])
            self.assertEqual(sync.parse_resource_paths(scene)[binding[1]], "res://" + room["profile"])
            profile = (builder.ROOT / room["profile"]).read_text(encoding="utf-8")
            self.assertIn(f'&"{room["biome"]}_encounter"', profile)

    def test_legacy_habitats_and_moves(self):
        """按栖息地而非元素校验旧怪，改技能后不得丢掉敌方专用威力。"""
        # 各区按实装生态的原有物种分布，避免只检查总数而发生错区。
        expected = {"wood": (8, 7), "earth": (11, 21), "water": (10, 38),
                    "fire": (4, 50), "gold": (18, 72)}
        # 一份聚合目录对应五个标签，每只怪只占一个位置。
        pools = builder.legacy_habitats()
        self.assertEqual(set(pools), set(expected))
        self.assertEqual(len({path for paths in pools.values() for path in paths}), 51)
        # 只统计真实引用的招式，失去技能组或改回测试卡都应失败。
        slots = 0
        for biome, (count, bonus) in expected.items():
            self.assertEqual(len(pools[biome]), count)
            for path in pools[biome]:
                # 旧怪的无序随机池按路径排序，模拟删去一招，确保确实触发重建。
                text = (builder.ROOT / path.removeprefix("res://")).read_text(encoding="utf-8")
                paths = sync.monster_skill_paths(text)
                self.assertGreaterEqual(len(paths), 2, path)
                self.assertFalse(any("/test_" in name for name in paths), path)
                self.assertEqual(sync.update_monster_skillset(text, paths), text, path)
                changed = sync.update_monster_skillset(text, paths[:-1])
                self.assertEqual(sync.monster_skill_paths(changed), paths[:-1], path)
                self.assertEqual(sync.parse_scalar_in_subresource(
                    changed, "CSV_MonsterSkillSet", "base_damage_bonus"), str(bonus), path)
                slots += len(paths)
        self.assertEqual(slots, 252)

    def test_exported_order_defaults(self):
        """Godot 4.7.1 二进制导出可能忽略用普通数组初始化的 PackedInt32Array 覆盖值。"""
        for script, fields in (("monster/monster_skill_set_data.gd", ("action_order", "desperate_order")),
                               ("encounters/biome_bestiary.gd", ("day_weights", "night_weights"))):
            # 先在生成前检查默认值类型，出包后还需用引擎实际执行全部招式。
            source = (builder.ROOT / "resources" / script).read_text(encoding="utf-8")
            for key in fields:
                self.assertRegex(source, rf"@export var {key}\s*:(?:\s*PackedInt32Array\s*)?=\s*PackedInt32Array\(")

    def test_catalog(self):
        """图鉴和数值附录一起验证，按已触发的遭遇为分母核对昼夜概率。"""
        # 概率应与真实的昼夜配置相符，并留有十五个百分点给主场景的旧组。
        rates = builder.DAY, builder.NIGHT, builder.LEGACY, builder.NATIVE
        files = builder.guide_files(self.units, self.notes, builder.LOOT, builder.ITEMS, rates)
        for path, expected in files.items():
            self.assertEqual((builder.ROOT / path).read_text(encoding="utf-8"), expected, path)
        # 直接读取离线页面实际嵌入的数据。
        page = files["docs/五境怪物图鉴.html"]
        records = json.loads(page.split('id="dataset">')[1].split("</script>")[0])["units"]
        self.assertEqual({r["id"] for r in records}, {u.slug for u in self.units})
        for stage in "木土水火金":
            group = [r for r in records if r["stage"] == stage]
            for time in (0, 1):
                self.assertAlmostEqual(sum(r["chance"][time] for r in group), 85)
                self.assertAlmostEqual(sum(r["chance"][time] for r in group if r["school"] == stage), 42.5)

    def test_monster_table_roundtrip(self):
        """将发布表走完整的往返路径，不允许把敌方招式写进玩家库存。"""
        # 读取项目共享 CSV，避免依赖任一台机器的 Excel 缓存。
        cards, rows = sync.validate_import_rows(
            sync.SKILL_HEADERS, sync.read_csv_rows(sync.SKILL_CSV),
            sync.MONSTER_HEADERS, sync.read_csv_rows(sync.MONSTER_CSV))
        self.assertFalse(any("yao_" in row["resource_path"] for row in cards))
        managed = [r for r in rows if "/monster/biomes/" in r["resource_path"]]
        self.assertEqual(len(managed), 150)
        self.assertFalse(sync.plan_monster_updates(managed, cards, sync.build_future_skill_key_map(cards)))
        # 原怪物的招式同时在怪物表与技能归属列中维护，重导入不得回退为空招或测试卡。
        legacy = {path for paths in builder.legacy_habitats().values() for path in paths}
        # 两只仅用于开发的怪物不属于正式采集，不能因此改写它们的技能或初始属性。
        original_rows = [row for row in rows if row["resource_path"] in legacy]
        self.assertEqual(len(original_rows), 51)
        self.assertFalse(sync.plan_monster_updates(original_rows, cards, sync.build_future_skill_key_map(cards)))

    def test_slot_edit_preserves_orders(self):
        """重排操作保留原编号循环与掉落，删掉半血变招引用的槽位应报错。"""
        # 选用两条循环都存在的首领作为样本。
        unit = next(u for u in self.units if u.rank == "首领")
        original = self.outputs[unit.path]
        paths = ["res://" + move.path for move in unit.moves]
        self.assertEqual(sync.monster_skill_paths(original), paths)
        self.assertEqual(sync.update_monster_skillset(original, paths), original)
        with self.assertRaises(sync.CardTableSyncError):
            sync.update_monster_skillset(original, paths[:-1])
        changed = sync.update_monster_skillset(original, paths[::-1])
        self.assertEqual(sync.monster_skill_paths(changed), paths[::-1])
        self.assertIn("action_order = " + builder.packed(unit.order), changed)
        self.assertIn("desperate_order = " + builder.packed(unit.second), changed)
        self.assertIn("res://" + unit.drop_path, changed)

    def test_balance_reports(self):
        """标准组和跨境补充组均应按实际场次算均值，缺行、混入报错或重复时拒绝。"""
        for modes, count in ((report.MODES, 900), (report.GEAR, 240)):
            # 两轮合计赢一场、余血 0.8、打四回合，表格要把失败计入分母。
            rows = [f"BESTIARY_SAMPLE {builder.cards.BIOMES[u.biome]} {u.rank} {u.name} {m} 1 4 0.8 12"
                    for u in self.units for m in modes if modes != report.GEAR or u.biome != "木"]
            self.assertEqual(len(rows), count)
            rows.append(f"BESTIARY_BALANCE_RESULT fights={count * 2} trials=2")
            results, trials = report.parse_samples(rows, self.units, modes)
            self.assertIn("5/10 · 2.0 · 40.0%", report.summary(results, trials, modes))
            for broken in (rows[1:], rows[:-1], [rows[0], *rows], [*rows, "SCRIPT ERROR: probe"]):
                with self.assertRaises(ValueError):
                    report.parse_samples(broken, self.units, modes)


if __name__ == "__main__":
    unittest.main()
