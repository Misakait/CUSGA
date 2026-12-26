"""验证牌谱、地图数值曲线、库存卡和战斗技能的一致性，所有检查均只读。"""

import csv
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

if __package__:
    from . import build_biome_skills as builder, export_current_cards as sync
    from .biome_skill_guide import attack_curve, guide_files, protection_curve
else:
    import build_biome_skills as builder
    import export_current_cards as sync
    from biome_skill_guide import attack_curve, guide_files, protection_curve


class BiomeSkillTests(unittest.TestCase):
    """保持一张牌一个身份，阻止卡面、结算和文档分叉。"""

    @classmethod
    def setUpClass(cls):
        """按制卡入口一次性完成全池解析，避免各测试反复读取千份配置。"""
        # 完整五系是当前数量、费用和地图投放的唯一输入。
        cls.cards = builder.load_cards()
        # 共用一次编译得到的期望值，只读校验不会修改项目资产。
        cls.files, cls.table = builder.generate(cls.cards)

    def test_card_identity_and_pools(self):
        """每境每系的三个星级均要可抽取，单卡的动作不能只换名或改费。"""
        self.assertEqual(len(self.cards), 500)
        self.assertEqual(len({(card.aim, card.sequence) for card in self.cards}), 500)
        for biome in builder.BIOMES:
            for school in builder.SCHOOLS:
                # 只读取本组静态配置，不受用户实际存档进度影响。
                group = [c for c in self.cards if c.biome == biome and c.school == school]
                self.assertEqual(sorted(c.stars for c in group), [3]*12 + [4]*6 + [5]*2)
                for card in group:
                    # 返能上界覆盖所有条件同时成立的极端情况。
                    refund = sum(value for _, _, key, value, _ in card.actions() if key == "能")
                    self.assertLess(refund, card.cost)
                    self.assertLessEqual(card.cost, 100)
                    self.assertTrue(1 <= len(builder.face_labels(card)) <= 2)

    def test_progression(self):
        """按普通刻印概率逐系验证成长，禁止平均值掩盖某一系的倒挂。"""
        for school, series in attack_curve(self.cards).items():
            for earlier, later in zip(series, series[1:]):
                self.assertGreater(later, earlier, f"{school}系每百能量基础威力倒挂 {series}")

    def test_protection_progression(self):
        """防御牌独立比较，不用更高的伤害抵消后期基础护盾或回复不足。"""
        for school, series in protection_curve(self.cards).items():
            for earlier, later in zip(series, series[1:]):
                self.assertGreater(later, earlier, f"{school}系每百能量基础防护倒挂 {series}")

    def test_assets_and_guide(self):
        """只校验，生成工具不会替错误的资源或文档悄悄修复。"""
        # 受管目录一旦残留额外资源，运行时的抽签概率就会发生变化。
        on_disk = {path.relative_to(builder.ROOT).as_posix()
                   for group in ("skill_cards", "combat_skills", "buffs")
                   for path in (builder.ROOT / "resources" / group / "biomes").rglob("*.tres")}
        self.assertEqual(set(self.files), on_disk)
        # 网页和数值表来自同一批牌，内嵌数据需要独立解析验证。
        guides = guide_files(self.table, builder.STATES)
        builder.write_or_check({**self.files, **guides}, False)
        # 牌表与示例分开序列化，校验原始身份与连携顺序。
        payload = guides["docs/五境技能卡图鉴.html"].split('type="application/json">')[1].split("</script>")[0]
        self.assertEqual({r["id"] for r in json.loads(payload)}, {card.slug for card in self.cards})

    def test_examples_match_cards(self):
        """已公布的连携必须可组成，网页标价、名称、地图与文档必须一致。"""
        # 从落地网页回读，防止只验证到生成器中间变量。
        catalog = (builder.ROOT / "docs/五境技能卡图鉴.html").read_text(encoding="utf-8")
        # 从唯一的示例数据节点解析，不执行脚本。
        examples = json.loads(catalog.split('id="examples" type="application/json">')[1].split("</script>")[0])
        # 牌谱为身份、标价与解锁地图的参照。
        index = {card.slug: card for card in self.cards}
        # 数值附录与网页显示同一顺序。
        guide = (builder.ROOT / "docs/游戏机制与玩法内容.md").read_text(encoding="utf-8")
        self.assertEqual(set(builder.BIOMES), {entry["stage"] for entry in examples})
        for entry in examples:
            # 每套可按默认能量打完，不依赖装备和抽牌额外收益。
            steps = [index[key] for key in entry["ids"]]
            self.assertEqual(entry["order"], " → ".join(card.name for card in steps))
            self.assertIn(entry["order"], guide)
            self.assertEqual(entry["cost"], sum(card.cost for card in steps))
            self.assertLessEqual(entry["cost"], 100)
            self.assertEqual(entry["stage"], max((card.biome for card in steps), key=list(builder.BIOMES).index))

    def test_csv_and_reimport(self):
        """验证嵌套目录会被正式插件发现，原样回写不导致资源变化。"""
        # 禁止导出器在测试中覆盖用户编辑中的表格。
        with patch.object(sync, "write_csv_rows"):
            # 从生产怪物清单解析归属，避免以固定数量替代真实引用。
            owners, _, names = sync.collect_monster_skill_map()
            # 重走编辑器路径，读取多行说明、费用、显示标签和技能路径。
            exported = sync.export_skill_csv(owners, names)
        with sync.SKILL_CSV.open(encoding="utf-8-sig", newline="") as stream:
            # 只检验受管五境牌，允许旧牌与怪物表有独立修改。
            existing = [r for r in csv.DictReader(stream) if r["id_slug"].startswith("wx_")]
        self.assertEqual(len(existing), len(self.cards))
        self.assertEqual(existing, [r for r in exported if r["id_slug"].startswith("wx_")])
        # 表格只读预检，不调用可能落盘的导入操作。
        normalized, _ = sync.validate_import_rows(sync.SKILL_HEADERS, exported,
                                                    sync.MONSTER_HEADERS, sync.read_csv_rows(sync.MONSTER_CSV))
        # 若有差异先显示文件名，避免把千张资源全文打印到日志。
        changes, _ = sync.plan_skill_updates([r for r in normalized if r["id_slug"].startswith("wx_")])
        self.assertFalse(changes, str(list(changes)[:5]))

    def test_refresh_preserves_legacy_and_refuses_conflicts(self):
        """在独立目录模拟旧表升级和编辑冲突，生产表格与同步时间戳均保持只读。"""
        # 取真实非五境行，确保保留原有顺序和全部手填字段。
        legacy = [row for row in sync.read_csv_rows(sync.SKILL_CSV) if not row["id_slug"].startswith("wx_")]
        # 刻意让首行数值与运行时不同，刷新技能不应把怪物重新导出。
        monsters = sync.read_csv_rows(sync.MONSTER_CSV)
        monsters[0]["base_phys_atk"] = "123.0"
        with tempfile.TemporaryDirectory(dir=sync.OUT_DIR) as directory:
            # 所有表格和状态都指向临时目录，游戏资源路径仍在项目根下。
            root = Path(directory)
            # 文件名与生产导出完全相同，覆盖真实的读回与冲突判断。
            paths = {key: root / getattr(sync, key).name for key in
                     ("XLSX_FILE", "PENDING_XLSX_FILE", "SKILL_CSV", "MONSTER_CSV", "STATE_FILE")}
            with patch.multiple(sync, OUT_DIR=root, **paths):
                sync.write_csv_rows(sync.SKILL_CSV, sync.SKILL_HEADERS, legacy)
                sync.write_csv_rows(sync.MONSTER_CSV, sync.MONSTER_HEADERS, monsters)
                # 保留换行、编码和原始精度的基准，比较字节可发现无意重排。
                before = sync.MONSTER_CSV.read_bytes()
                builder.refresh_tables(sync, self.cards)
                # 新增行排在原表之前，旧卡与怪物表值均不可改变。
                rows = sync.read_csv_rows(sync.SKILL_CSV)
                self.assertEqual(len(rows), len(legacy) + len(self.cards))
                self.assertEqual(rows[len(self.cards):], legacy)
                self.assertEqual(sync.read_xlsx_sheet_table("xl/worksheets/sheet1.xml")[1], rows)
                self.assertEqual(sync.read_xlsx_sheet_table("xl/worksheets/sheet2.xml")[1], monsters)
                self.assertEqual(sync.MONSTER_CSV.read_bytes(), before)
                with patch.object(sync, "write_xlsx_workbook") as writer:
                    builder.refresh_tables(sync, self.cards)
                    writer.assert_not_called()
                # 模拟 Excel 和 CSV 各自有编辑，必须保留两个版本供手动核对。
                original_book = sync.XLSX_FILE.read_bytes()
                rows[0]["cost"] = "99"
                sync.write_csv_rows(sync.SKILL_CSV, sync.SKILL_HEADERS, rows)
                with self.assertRaisesRegex(ValueError, "尚未同步"):
                    builder.refresh_tables(sync, self.cards)
                self.assertEqual(sync.XLSX_FILE.read_bytes(), original_book)
                self.assertEqual(sync.read_csv_rows(sync.SKILL_CSV), rows)
                sync.PENDING_XLSX_FILE.touch()
                with self.assertRaisesRegex(ValueError, "待应用"):
                    builder.refresh_tables(sync, self.cards)


if __name__ == "__main__":
    unittest.main()
