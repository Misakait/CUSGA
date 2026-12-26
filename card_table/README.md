# 卡牌表格管理说明

本目录是项目的卡牌表格管理入口，路径为：

- `card_table/`

不要再使用旧目录 `tools/card_csv/`。旧目录已经迁移到项目根目录下的 `card_table/`。

Godot 编辑器会通过 `Card CSV Sync` 插件调用本目录中的同步脚本，手动实现技能卡、怪物卡资源与表格文件的双向同步。

## 五境玩家技能卡

先打开[离线图鉴](../docs/五境技能卡图鉴.html)按地图、属性或机制查牌。选“连携示例”可以按出牌顺序比较六套搭配。完整运行规则、各系攻击与防御成长指标、逐牌数值见[玩法总表](../docs/游戏机制与玩法内容.md#五境技能卡数值表)。地图决定卡池强度，刻印页签决定技能属性，通用卡胚可以补足所选属性的卡胚。

五境牌的可维护原稿是 `biomes/` 下的 5 个 UTF-8 CSV，每行一张。每个文件含木、土、水、火、金五境各 20 张。地图与编号一起决定身份，不要在调费用时重排编号。例子 `wx_metal_earth_17` 对应 `biomes/metal.csv` 的土境第 17 张“劈山斧”，资源相对路径为 `biomes/earth/metal/wx_metal_earth_17.tres`。库存资源根为 `resources/skill_cards/`，战斗资源根为 `resources/combat_skills/`。地图金境目录是 `gold`，技能金系目录是 `metal`。每小池的 1～12、13～18、19～20 号依次为三星、四星、五星。

| 牌谱项 | 写法与含义 |
| --- | --- |
| 目标 | 自、单、群、随、散、溅，依次表示自身、指定单敌、全体敌人、随机一名、每段随机、主目标加相邻半威力 |
| 基础动作 | `物18x3` 为物理 18 × 3 段，`法40` 为法术 40。盾、愈、能、抽、伤后跟正整数，依次表示护盾、治疗、返能、抽牌、失血 |
| 敌方状态 | 缚、裂、湿、寒、毒、燃、破，依次为缠藤、裂甲、浸透、寒意、孢毒、灼烧、破绽 |
| 自身状态 | 迅、固、武、灵、暴、汲、锋、连，依次为急流、石肤、武势、灵息、会心、汲取、蓄锋、复弦 |
| 条件 | 残为自身生命不高于 50%，斩为存活目标生命不高于 50%，盛为目标生命至少 80%，败为击败主目标。竭和余分别为余额不高于 30、至少 50。孤和众分别为存活敌人 1 名、至少 2 名 |
| 顺序 | 空格分动作。`毒?愈18` 有孢毒就回复 18，不扣层。`盾!物62 物79` 有盾则消耗全部盾打出 62，随后无条件打 79。条件只包裹紧接的一项 |

在项目根目录运行下列命令。默认只读校验，`--write` 按牌谱重建 500 张玩家牌、500 份技能、15 份共享状态、玩法文档生成区和检索页。先确认没有待保留的手改资源。脚本不会删除额外文件。

```powershell
python -X utf8 card_table/build_biome_skills.py --write --refresh-tables
python -X utf8 card_table/build_biome_skills.py
python -X utf8 -m unittest discover -s card_table -v
```

`--refresh-tables` 只更新五境玩家牌行，沿用现有旧技能与怪物 CSV 的内容，同时刷新本地 XLSX。若现有 XLSX 与 CSV 不一致，或存在 pending 文件，则不覆盖表格。此时已经生成的资源和图鉴仍保留。合并表格后只带 `--refresh-tables` 再运行即可。测试核对 25 个小池、数值曲线、资源、图鉴与技能 CSV 的一致性，并在内存预演表格导入。

连携的固定编号与玩法提示在 `biome_skill_guide.py` 的 `COMBOS`。改牌后名称、标价、最早可集齐的地图会自动重算，提示里的条件、段数和数值需要同步检查。调整状态或效果时，再运行[三个 Godot 测试场景](../docs/游戏机制与玩法内容.md#如何验证与复调)核对实际结算。

**双向同步边界**　下文的通用 XLSX / CSV 管理器递归读写卡面字段，保留已有的星级、分类与嵌套效果。它不会从描述自动生成伤害、状态或条件，也不会改写上述五份牌谱。对五境牌的长期调整请编辑牌谱与制卡工具。只改 XLSX 或检查器会在下一次重建时被牌谱覆盖。原怪物招式、测试牌与旧资源继续使用原有同步流程。

## 五境怪物

[离线怪物图鉴](../docs/五境怪物图鉴.html)可按地图、战斗属性、档位、招式、状态或掉落查询。点出招顺序中的数字会定位到对应招式。详细数值见[玩法总表](../docs/游戏机制与玩法内容.md#五境怪物数值表)，配装、遭遇和难度测试见[设计与实测](../docs/五境怪物设计与实测.md)。

原稿为 `bestiary/{wood,earth,water,fire,metal}.csv`。文件对应战斗属性，首列指定所在地图，每张地图 6 行。编号 1～4 为普通，5 为精英，6 为首领。地图、属性和编号共同决定资源身份，调参或改名时保持三者不变。金境的目录为 `gold`，金系为 `metal`。

| 列 | 使用方法 |
| --- | --- |
| 怪物、战型 | 怪物名不超过 6 字。战型填猛攻、迅袭、铁卫、术师、灵袭、灵卫、双修、重躯之一。 |
| 生命、速度、原料 | 填生命上限、基础 ATB 速度和本境清单中已有的原料名。双攻、双防和百分比穿透由 `build_bestiary.py` 中的地图基准、战型与档位计算。 |
| 循环、半血 | 每位数字代表一个技能槽，依次循环，允许重复。常规循环覆盖 1～3。只有首领填半血列，首位必须为 4。如 `123` 与 `4123` 表示半血后加入第四招再接原循环。 |
| 招式一～四 | 填唯一招式名和空格分隔的动作。例 `角芽 物53 毒 毒` 先造成一段物伤，再叠两层孢毒。`青林响 法69 毒!愈28` 仅在玩家有孢毒时消耗孢毒并治疗怪物。攻击、自身增益与条件语法同上。敌人不抽牌、不消耗或返还能量。普通与精英第四招留空。 |
| 应对 | 写进图鉴的战术提示。写清楚哪个预告后适合出盾、改用另一类攻击或抢先压血。 |

在项目根目录执行以下命令，第一行只读检查，第二行根据原稿生成并同步表格。第三行重新生成总清单，最后一行运行测试。

```powershell
python -X utf8 card_table/build_bestiary.py
python -X utf8 card_table/build_bestiary.py --write --refresh-tables
python -X utf8 tools/content/export_content_guide.py
python -X utf8 -m unittest discover -s card_table
```

输出包括 `resources/monster/biomes/` 里的 150 个怪物、`resources/combat_skills/bestiary/` 里的 475 个敌方战斗技能、`resources/content/drops/bestiary/` 里的 150 个掉落池和 `resources/encounters/biome_bestiary.tres`。还会同步图鉴与玩法总表中 `BESTIARY_BEGIN` 和 `BESTIARY_END` 之间的内容。修改玩家牌名、能量或效果后也要重建怪物图鉴，以同步其中的三星应对卡组。

**双向同步范围**　`--refresh-tables` 合并上述 150 行到 `monster_cards.csv` 和本地工作簿，保留其余怪物和玩家牌单元格。工作簿有冲突时保留原表，合并后可单独运行该选项。该保护不撤销 `--write` 已经生成的资源。通用导入器按 `Skills` 的槽位顺序读写有循环的招式，保留原循环，拒绝删除仍被循环引用的槽位。只在工作簿改名、替换招式或调整基础属性，重建后会被原稿覆盖。需要保留的设计请同步到五份原稿或数值配置。

## 文件说明

| 文件 | 是否建议手动编辑 | 作用 |
|---|---:|---|
| `card_tables.xlsx` | 是 | 推荐的人工编辑入口，带有 `element`、`targeting_type` 下拉选项。 |
| `skill_cards.csv` | 可选 | 技能卡 CSV，适合纯文本批量处理和查看 Git 差异。 |
| `monster_cards.csv` | 可选 | 怪物卡 CSV，适合纯文本批量处理和查看 Git 差异。 |
| `export_current_cards.py` | 否 | Godot 插件调用的同步脚本。 |
| `.sync_state.json` | 否 | 本地同步状态缓存，会自动生成，不应提交。 |
| `.card_csv_sync_result.json` | 否 | Godot 与 Python 之间的 UTF-8 结果文件，带本次请求标识并自动覆盖，不应手动编辑或提交。 |
| `card_tables.pending.xlsx` | 否 | 当 `card_tables.xlsx` 被 Excel/WPS 锁定时生成的待应用工作簿。 |
| `.sync_backups/` | 否 | 每次成功导入前自动创建的资源备份，最多保留最近 10 份。 |
| `.gdignore` | 否 | 让 Godot 忽略本目录，避免把 CSV 当资源导入。 |

## 推荐使用方式

### 先记住这一条

一次只在**一个地方**修改同一张卡牌：要么修改表格，要么修改 Godot Inspector。保存后再点击“安全同步卡牌表格”，不要在两个地方同时编辑同一张卡牌。

1. 打开 Godot 编辑器。
2. 点击顶部菜单中的 `项目 -> 工具 -> 打开卡牌表格`。首次使用时会先显示操作顺序；确认后插件自动生成工作簿（如有需要），再用系统默认的 Excel、WPS 或 LibreOffice 打开它。
3. 修改表格后，**保存并关闭** `card_tables.xlsx`。
4. 回到 Godot，点击 `项目 -> 工具 -> 安全同步卡牌表格`。
5. 阅读确认框的同步方向与覆盖提示后确认。插件会先校验表格、备份将改写的资源，再按修改时间自动选择导入或导出。
6. 等待编辑器弹出“完成”“无需同步”或“失败”结果；失败时不会改写资源，也不会显示成功提示。

### 两种正确操作顺序

| 你要修改的位置 | 必须执行的顺序 |
|---|---|
| 表格 | 打开表格 → 修改 → 保存并关闭 Excel/WPS → 安全同步卡牌表格 → 在 Godot 检查结果 |
| Godot Inspector | 选择卡牌资源 → 修改 → 保存资源 → 安全同步卡牌表格 → 打开表格检查结果 |

同步依据修改时间决定方向：表格较新时导入到 Godot；Godot 资源较新时导出到表格。因此，同一张卡牌同时在两边改动时可能覆盖较旧的一边，应先手动确认正确版本后再同步。

如果只想批量文本处理，也可以直接编辑：

- `card_table/skill_cards.csv`
- `card_table/monster_cards.csv`

## 手动同步规则

插件不会轮询 XLSX/CSV 变化，只会在你点击菜单项时运行。

日常只需要两个菜单：

1. `打开卡牌表格`：如果工作簿不存在则生成一次，再在系统表格程序中打开；已有工作簿不会被覆盖。
2. `安全同步卡牌表格`：确认后先预检，再根据修改时间自动选择“表格导入资源”或“资源导出表格”。同步前会备份受影响的 `.tres`，成功时才重新扫描 Godot 资源。
3. 如果 `card_tables.xlsx` 正在被 Excel/WPS 打开，资源导出会写入 `card_tables.pending.xlsx`；关闭主 XLSX 后再次执行安全同步，pending 文件会按原有规则应用为正式工作簿。

同步会拒绝缺列、重复路径或名称、非法枚举/数值、未知技能或怪物关联，以及越出受管目录的 `resource_path`。修正表格后重新同步即可；校验失败不会改写任何 `.tres` 资源。

## XLSX 打开时的注意事项

Windows 下 Excel/WPS 会锁定打开中的 `.xlsx` 文件。

因此：

- 当 `card_tables.xlsx` 打开时，Godot 无法直接覆盖它。
- 脚本会改为生成 `card_tables.pending.xlsx`。
- 关闭 `card_tables.xlsx` 后，点击 `安全同步卡牌表格` 会把 `card_tables.pending.xlsx` 替换为正式的 `card_tables.xlsx`。
- 如果你同时修改了主 XLSX 和 pending XLSX，脚本会优先保护较新的主 XLSX，避免覆盖你的手动编辑。

建议工作流：

1. 编辑 XLSX 时，先保存并关闭 XLSX。
2. 再回到 Godot 同步。
3. 如果要在 Godot Inspector 里改资源，最好先关闭 XLSX；如果生成了 `card_tables.pending.xlsx`，关闭 XLSX 后点击 `安全同步卡牌表格`。

## 冲突处理原则

当前系统不会弹窗询问冲突解决方式。

如果 XLSX/CSV 和 Godot `.tres` 同时被修改，脚本会根据修改时间和 `.sync_state.json` 判断同步方向。

为了避免误覆盖，推荐遵守：

- 要改表格时：先改 `card_tables.xlsx`，保存关闭，再回 Godot 同步。
- 要改 Godot 资源时：先关闭 XLSX，在 Godot 里改完并保存资源，再手动导出或同步。
- 不要同时在 Godot 和 XLSX 中改同一张卡或同一个怪物。

## `skill_cards.csv` 字段说明

| 字段 | 说明 |
|---|---|
| `resource_path` | 技能卡资源路径。新增技能卡时可以留空。 |
| `id_slug` | 新增资源的文件名标识，例如 `fire_blast`。已有资源导出时来自 `.tres` 文件名。 |
| `card_id` | 技能卡 ID，可为空。 |
| `card_name` | 技能中文名。 |
| `description` | 技能描述。 |
| `icon_path` | 技能卡图标路径。 |
| `cost` | 技能费用。 |
| `tags` | 标签，多个值用英文分号 `;` 分隔。 |
| `combat_skill_path` | 实际战斗技能资源路径。留空时按 `id_slug` 自动生成。 |
| `element` | 五行中文名，可填/选择 `无`、`金`、`木`、`水`、`火`、`土`。 |
| `targeting_type` | 目标类型中文名，可填/选择 `自身`、`单体敌人`、`全体敌人`、`任意单体单位`、`全体单位`、`随机敌人`、`扩散敌人`。 |
| `monster_owners` | 拥有该技能的怪物中文名，多个怪物用英文分号 `;` 分隔。也兼容怪物 `resource_path` 或 `id_slug`。 |

### `monster_owners` 示例

`淬火铁卫;锻铁战偶;铁鳞魔`

如果你从某个技能的 `monster_owners` 里删除一个怪物名，同步后脚本会从该怪物技能池中移除这个技能，除非怪物表中的 `skill_names` 对该怪物进行了手动覆盖。

## `monster_cards.csv` 字段说明

| 字段 | 说明 |
|---|---|
| `resource_path` | 怪物资源路径。新增怪物时可以留空。 |
| `id_slug` | 怪物文件名标识。已有资源导出时自动来自 `.tres` 文件名，例如 `anvil_cuihuotiewei.tres` 会导出为 `anvil_cuihuotiewei`。 |
| `monster_name` | 怪物中文名。 |
| `element` | 怪物五行中文名，可填/选择 `无`、`金`、`木`、`水`、`火`、`土`。 |
| `faction` | 阵营枚举数字。 |
| `model_scene_path` | 怪物模型场景路径。 |
| `behavior_tree_scene_path` | 行为树场景路径。 |
| `skill_names` | 怪物拥有的技能中文名，多个技能用英文分号 `;` 分隔。 |
| `base_phys_atk` | 基础物理攻击。 |
| `base_phys_def` | 基础物理防御。 |
| `base_mag_power` | 基础法术强度。 |
| `base_mag_resist` | 基础法术抗性。 |
| `base_speed` | 基础速度。 |
| `base_max_health` | 基础生命上限。 |
| `base_fixed_phys_penetration` | 基础固定物理穿透。 |
| `base_phys_penetration_rate` | 基础物理穿透率。 |
| `base_fixed_magic_penetration` | 基础固定法术穿透。 |
| `base_magic_penetration_rate` | 基础法术穿透率。 |
| `base_crit_rate` | 基础暴击率。 |
| `base_crit_damage` | 基础暴击伤害倍率。 |
| `base_evasion_rate` | 基础闪避率。 |
| `base_lifesteal_rate` | 基础吸血率。 |

`StartingStats` 中除 `BaseMaxEnergy` 以外的 `Base*` 基础属性都会同步到怪物表；`BaseMaxEnergy` 继续保留在资源默认值或 Inspector 配置中，不进入 CSV/XLSX 表格。

原有 51 种正式怪物按 `resources/content/content_manifest.json` 中的 `biome` 分区，`build_bestiary.py` 生成五组 `legacy_habitats`。随机招式优先读取当前绑定的 `CSV_MonsterSkillSet.Skills`，不合并资源里旧的迁移条目。敌方专用的 `base_damage_bonus` 随该技能组保存，木、土、水、火、金境依次为 7、21、38、50、72。表格改招时保留该字段，不会给玩家的同名牌加伤害。修改归属时核对 `monster_cards.csv` 的 `skill_names` 和 `skill_cards.csv` 的 `monster_owners`，使用 `test_bestiary.py` 验证反向导入。

属性成长列已经从表格中移除，例如：

- `phys_atk_growth`
- `phys_def_growth`
- `mag_power_growth`
- `mag_resist_growth`
- `speed_growth`

这些成长属性不会因为表格中没有列而被清空；脚本只是不再通过表格编辑它们。

### `skill_names` 示例

`金芒覆八方;金术;鎏光咒`

如果你把 `淬火铁卫` 的 `skill_names` 改成：

`金芒覆八方`

同步后淬火铁卫的技能池会以这一列为准，变成只拥有 `金芒覆八方`。

## 技能归属优先级

技能归属有两个入口：

1. 技能表 `skill_cards.csv` / `card_tables.xlsx` 中的 `monster_owners`
2. 怪物表 `monster_cards.csv` / `card_tables.xlsx` 中的 `skill_names`

规则是：

- 如果某个怪物的 `skill_names` 被你手动改过，则这个怪物的技能池以 `skill_names` 为准。
- 否则，技能表的 `monster_owners` 是技能归属的权威来源。
- 删除 `monster_owners` 中的某个怪物名，会从该怪物技能池中移除对应技能。
- 删除怪物表 `skill_names` 中的某个技能名，会从该怪物技能池中移除对应技能。

## 新增技能卡

新增技能卡时：

1. 在 `skill_cards` 表中复制一行。
2. 清空 `resource_path`。
3. 填写唯一的 `id_slug`。
4. 填写 `card_name`、`description`、`element`、`targeting_type` 等字段。
5. 保存表格并同步。

脚本会自动创建：

- `resources/skill_cards/{id_slug}.tres`
- `resources/combat_skills/{id_slug}.tres`

注意：复杂 `Effects` 暂时不会通过表格展开编辑。新增技能的复杂效果需要后续在 Godot Inspector 中补充，或之后再扩展效果表。

## 新增怪物卡

新增怪物时：

1. 在 `monster_cards` 表中复制一行。
2. 清空 `resource_path`。
3. 填写唯一的 `id_slug`。
4. 填写 `monster_name`、`element`、`skill_names` 等字段。
5. 保存表格并同步。

脚本会自动创建：

- `resources/monster/{id_slug}.tres`

已有怪物导出时，`id_slug` 始终由 `.tres` 文件名决定。

## 编码与表格软件

CSV 使用 UTF-8-BOM 写出，方便 Excel/WPS 正常显示中文。

读取 CSV 时兼容：

- UTF-8-BOM
- UTF-8
- GB18030 / GBK

如果 Excel/WPS 打开 CSV 后锁定文件，脚本会跳过该 CSV 的写入，但不会中断导入流程。

## Git 与 Godot 导入说明

本目录包含 `.gdignore`，目的是让 Godot 忽略 `card_table/`，避免把 CSV 当成翻译资源或普通资源导入，生成无用的 `.import` / `.translation` 文件。

以下文件属于本地状态或生成文件，不应提交：

- `card_table/.sync_state.json`
- `card_table/.card_csv_sync_result.json`
- `card_table/card_tables.xlsx`
- `card_table/card_tables.pending.xlsx`
- `card_table/~$*.xlsx`
- `card_table/.sync_backups/`
- `card_table/__pycache__/`

CSV、README、同步脚本和 `.gdignore` 应该提交。

## 手动命令

在项目根目录 `CUSGA/` 下可以手动运行：

- 导出表格：`python card_table/export_current_cards.py --export`
- 导入表格：`python card_table/export_current_cards.py --import`
- 双向同步：`python card_table/export_current_cards.py --sync`
- 自动判断（推荐的命令行方式）：`python card_table/export_current_cards.py --auto`
- 仅在 XLSX 缺失时创建工作簿：`python card_table/export_current_cards.py --ensure-workbook`

命令执行结束会输出一行 `CARD_CSV_SYNC_RESULT=...` 的机器可读结果。退出码为 `0` 表示整个操作成功；表格校验、资源备份、文件写入或 Python 执行失败都会返回非零退出码。

## 常见问题

### 为什么 Godot 文件系统面板里看不到 `card_table/`？

因为本目录有 `.gdignore`。这是预期行为，用来防止 Godot 导入 CSV 和 XLSX。

### 为什么我改了 XLSX，Godot 没同步？

先看 Godot 控制台是否打印：

`正在读取 XLSX 表格：card_table\card_tables.xlsx`

如果打印的是 `正在读取 CSV 表格。`，说明脚本判断 CSV 更新，或 XLSX 没有保存成功。

建议保存并关闭 XLSX 后，再点击 `安全同步卡牌表格`。

### 为什么 Godot 里改了资源，XLSX 没变？

如果 XLSX 正在被 Excel/WPS 打开，脚本不能直接覆盖它，会先写入：

`card_table/card_tables.pending.xlsx`

关闭 XLSX 后点击 `安全同步卡牌表格`，pending 文件会替换正式 XLSX。

### `.sync_state.json` 能不能删？

可以。删除后下一次同步会重新生成。但一般不需要手动改它。
