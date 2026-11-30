# 五生态像素景物与地图美术

五生态60个地点已接入专用原生瓦片地面与95种独立景物。木生态31种，土、水、火、金各16种。绘制源使用 Pillow 的整数像素绘图，不使用图像模型。各素材保存为透明底 PNG，场景采用2倍整数缩放。地面与固定部分保留最近邻采样，植物上部由原生动画轻摆并使用线性过滤。下方保留木生态维护说明；土水火金的素材表、动画参数与重建方法见本文末节。

| 素材 | 原始尺寸（像素） | 文件 |
| --- | --- | --- |
| 古树 | 144×148 | res/content/scenery/wood/ancient_tree.png |
| 小树 | 64×76 | res/content/scenery/wood/young_tree.png |
| 草丛 | 20×16 | res/content/scenery/wood/grass_tuft.png |
| 浆果丛 | 48×36 | res/content/scenery/wood/berry_bush.png |
| 竹丛 | 64×84 | res/content/scenery/wood/bamboo.png |
| 苔石 | 48×32 | res/content/scenery/wood/moss_rock.png |
| 粗麻 | 32×36 | res/content/scenery/wood/fiber_grass.png |
| 树根 | 72×28 | res/content/scenery/wood/tree_roots.png |
| 枯枝 | 32×18 | res/content/scenery/wood/fallen_branch.png |
| 落叶 | 32×18 | res/content/scenery/wood/fallen_leaves.png |
| 小花 | 16×20 | res/content/scenery/wood/small_flower.png |
| 白桦 | 80×116 | res/content/scenery/wood/birch_tree.png |
| 垂柳 | 120×126 | res/content/scenery/wood/willow_tree.png |
| 花树 | 104×116 | res/content/scenery/wood/flowering_tree.png |
| 青杉 | 92×128 | res/content/scenery/wood/spruce_tree.png |
| 蕨丛 | 44×36 | res/content/scenery/wood/fern.png |
| 阔叶灌丛 | 54×40 | res/content/scenery/wood/leaf_bush.png |
| 青伞菇 | 44×32 | res/content/scenery/wood/blue_mushrooms.png |
| 蜜色菌簇 | 44×32 | res/content/scenery/wood/amber_mushrooms.png |
| 灵草 | 40×42 | res/content/scenery/wood/herb_patch.png |
| 白花簇 | 40×36 | res/content/scenery/wood/white_flowers.png |
| 紫花簇 | 40×36 | res/content/scenery/wood/violet_flowers.png |
| 香蒲 | 48×68 | res/content/scenery/wood/cattails.png |
| 荷叶 | 56×32 | res/content/scenery/wood/lotus_leaves.png |
| 蜂巢 | 52×58 | res/content/scenery/wood/honey_hive.png |
| 苔木 | 80×42 | res/content/scenery/wood/fallen_log.png |
| 空心树桩 | 50×46 | res/content/scenery/wood/hollow_stump.png |
| 古根拱 | 120×88 | res/content/scenery/wood/root_arch.png |
| 林间木棚 | 108×104 | res/content/scenery/wood/market_stall.png |
| 青木灵石 | 54×66 | res/content/scenery/wood/spirit_stone.png |
| 林间浅池 | 88×56 | res/content/scenery/wood/forest_pool.png |

木生态12张生产地图分别实例化 `scenes/map_scenes/decorations/<地点标识>_pixel.tscn`。每种贴图都有独立同名场景，位于 `scenes/map_scenes/decorations/props/`，可以直接拖进地图、移动或复制。`ResourceAreas` 的隐藏多边形描述各材料允许生成的位置，树木、石材、浆果、纤维草和林下植物分别成片；竹材有独立竹丛范围，沼泽鱼点对应浅池和荷叶。移动景物后同步移动对应区域。

地面瓦片位于 `res/content/scenery/wood/wood_ground_tiles.png`，图集256×800像素，每格16×16。第0～15行为土路，第16～31行为林下草，第32～47行为落叶地，第48行为8种草地变化，第49行为8种浅水变化。过渡块依次读取上、右、下、左、左上、右上、右下、左下八个相邻方向。草地主色 `#629746`，土路 `#c4a16b`，林下草 `#558b43`，落叶地 `#8c9951`。小路使用文末的10种不同路网，路径由原生瓦片拼合，固定出口、内部绕行。对应 TileSet 为 `wood_ground_tiles.tres`。

边缘图集 `wood_edges_tiles.png` 为320×320像素，按原 `res/UI/尘世原.png` 调色，保留同位置轮廓和原 TileSet 碰撞。原图保留，其他地图不引用新图集。12图仍使用原生 TileMapLayer；地面覆盖格子、固定边界、旧障碍、桥口位置和方向开关保留。

重建完整木生态时运行 `python art_sources/room_landscapes/build_wood_biome.py`，生成31张景物贴图、31个独立场景、12张拼合场景和地面铺法。原两图生成入口 `build_wood_samples.py` 仍可用；重建全部应以 `build_wood_biome.py` 为准。新增20张贴图源为 `draw_wood_expansion.py`。只绘制独立景物可运行 `draw_pixel_scenery.py`。重建会覆盖上述生成文件；长期改变摆放应编辑生成源，或停止重建后在 Godot 编辑场景。随后用 Godot 4.7.1 编辑器 MCP 扫描文件系统，实机截图需重新运行游戏采集。

试玩入口为 `scenes/map_scenes/previews/all_biomes_walk.tscn`。按F6、完成选卡后，F1～F5切生态，按 [ / ] 逐处查看60张地图，1／2回巨树／竹径，3／4到树后／竹后查看遮挡，V切换1倍全景与正式1.5倍率，WASD行走。正常游戏不加载预览快捷键。测试场景 `tests/godot/painted_resource_runtime_tests.tscn` 覆盖60图各256个种子、16种桥口组合、区域匹配、完整生成、卡片间距、阻挡、数据保留及失败时坐标不变。`scenery_prop_runtime_tests.tscn` 使用真实物理检测验证95个单件场景的靠近淡化、离开恢复、快速折返、原生动画及暂停。详细操作见[五生态验收说明](../../docs/五生态地图美术验收.md)。

## 单件场景与动画

`scenes/map_scenes/decorations/props/` 内每张贴图对应一个同名 `.tscn`。打开任意场景即可直接调整动画和检测区，不需要修改着色器或房间控制器。

每件景物包含 `Sprite2D`、`AnimationPlayer`、`Proximity/CollisionShape2D`。植物另有固定的 `Base` 显示根部；上部 `Sprite2D` 以根部为轴轻摆，使用线性过滤。静物保留同样的场景结构，动画播放器为空，不播放摆动。原贴图没有重绘，两个精灵只显示同一贴图的不同矩形区域。

`Proximity` 是只检测玩家的区域：物理层0、掩码16，不产生实体阻挡；矩形宽高为贴图宽高各加24原图像素，中心位于 `(0,-贴图高度/2)`，跟随场景2倍缩放。玩家进入区域时，`scripts/map_scripts/scenery_prop.gd` 用一个Tween将整件景物淡到35%不透明度，离开恢复100%，各用0.18秒正弦缓入缓出。Inspector可调整 `nearby_opacity` 和 `fade_duration`。快速折返会取消旧Tween，从当前透明度继续。检测由区域进入／退出信号驱动，没有每帧扫描玩家或更新景物材质的逻辑。

树、竹、莓丛、纤维草和苔石的场景固定z=1；草花、树根、落叶、枯枝z=0。玩家图层不改。12张木生态地图的资源表现根 `RoomContentRoot` 为z=2，保证名称与交互提示可读。原地图中封闭的内部空洞由 `Ground/WaterBasin` 使用浅水瓦片垫底，z=-1，仅补视觉；原地面格子、边界和通行范围不变，水洼不能生成资源卡。透明与动画均不修改已有碰撞、资源生成区域或采集状态，游戏暂停时一起停止。

| 场景 | 上部截线y（原图像素） | 最大左右摆角（度） | 一轮（秒） |
| --- | --- | --- | --- |
| ancient_tree.tscn | 102 | 0.25 | 4.0 |
| young_tree.tscn | 50 | 0.45 | 3.8 |
| bamboo.tscn | 75 | 0.8 | 3.6 |
| berry_bush.tscn | 28 | 0.45 | 3.4 |
| fiber_grass.tscn | 30 | 1.3 | 3.0 |
| grass_tuft.tscn | 13 | 1.8 | 2.8 |
| small_flower.tscn | 17 | 1.8 | 3.2 |
| birch_tree.tscn | 78 | 0.35 | 3.8 |
| willow_tree.tscn | 91 | 0.45 | 3.6 |
| flowering_tree.tscn | 80 | 0.35 | 3.8 |
| spruce_tree.tscn | 106 | 0.3 | 4.0 |
| fern.tscn | 30 | 1.5 | 2.8 |
| leaf_bush.tscn | 32 | 0.6 | 3.2 |
| herb_patch.tscn | 35 | 1.0 | 3.0 |
| white_flowers.tscn | 30 | 1.6 | 2.8 |
| violet_flowers.tscn | 30 | 1.6 | 3.0 |
| cattails.tscn | 60 | 0.8 | 3.5 |

动画名 `sway`，关键帧在0、1/4、1/2、3/4、完整周期，依次为0、正摆角、0、负摆角、0，使用循环三次插值。各实例按位置错开起始时间：`fposmod(global_x*0.013+global_y*0.007,动画长度)`。数值保存在各场景AnimationPlayer内，生成源为 `build_wood_samples.py` 的 `make_prop_scenes()`，新增素材参数读取 `draw_wood_expansion.py::ASSETS`。




![本批新增20种素材](wood_expansion_assets.png)

![独立素材](pixel_assets_preview.png)



## 土、水、火、金的48个地点

四生态各16张独立透明PNG、16个同名场景，共64种，位于 `res/content/scenery/<生态>/` 和 `scenes/map_scenes/decorations/props/`。`draw_other_biomes.py` 是逐个素材的可编辑绘图源；`build_other_biomes.py` 生成独立场景、四套地面、48个拼合场景，并接入原生产地图。完整重建运行 `python -X utf8 art_sources/room_landscapes/build_other_biomes.py`。只重画PNG运行 `draw_other_biomes.py`。重建不改木生态地图，也不改变物品、合成、掉落、怪物或物资配置。

表中动画为“截线y（原图像素）／最大左右摆角（度）／一轮（秒）”；其余素材的AnimationPlayer为空。全部沿用前述单件场景、0.18秒靠近淡至35%、离开恢复100%的参数。植物上部线性过滤，底部和静物最近邻，实例统一2倍整数缩放。

| 生态 | 中文名 | PNG与独立场景同名标识 | 原图尺寸（像素） | 动画：截线 / 度 / 秒 |
| --- | --- | --- | --- | --- |
| 土 | 风蚀层岩 | sandstone_stack | 78×114 | 静止 |
| 土 | 石英簇 | quartz_cluster | 76×82 | 静止 |
| 土 | 螺旋化石 | fossil_slab | 66×54 | 静止 |
| 土 | 黏土堆 | clay_bank | 90×42 | 静止 |
| 土 | 燧石岩 | flint_boulder | 66×54 | 静止 |
| 土 | 盐晶地 | salt_crust | 90×42 | 静止 |
| 土 | 生铁矿脉 | iron_seam | 66×54 | 静止 |
| 土 | 煤岩 | coal_outcrop | 66×54 | 静止 |
| 土 | 旱地灌丛 | dry_shrub | 48×48 | 40 / 1.2 / 3.2 |
| 土 | 沙草 | tumble_grass | 48×48 | 39 / 1.8 / 2.8 |
| 土 | 残破岩柱 | broken_column | 78×114 | 静止 |
| 土 | 石笋 | cave_stalagmites | 76×82 | 静止 |
| 土 | 流沙涡 | sinkhole | 100×60 | 静止 |
| 土 | 岩石门 | stone_arch | 112×100 | 静止 |
| 土 | 赭石岩 | ochre_crag | 66×54 | 静止 |
| 土 | 石市摊棚 | stone_stall | 98×88 | 静止 |
| 水 | 扇珊瑚 | fan_coral | 78×70 | 60 / 0.6 / 3.4 |
| 水 | 管珊瑚 | tube_coral | 78×70 | 静止 |
| 水 | 珍珠贝 | pearl_clam | 66×46 | 静止 |
| 水 | 海藻 | kelp_tuft | 56×76 | 67 / 1.4 / 3.0 |
| 水 | 浮木 | driftwood | 88×46 | 静止 |
| 水 | 冰玉簇 | ice_spires | 76×82 | 静止 |
| 水 | 银鳞鱼池 | silverfish_pool | 100×60 | 静止 |
| 水 | 绢丝海葵 | silk_anemone | 54×52 | 44 / 1.3 / 3.2 |
| 水 | 贝壳滩 | blue_shells | 50×28 | 静止 |
| 水 | 海蚀石门 | sea_arch | 112×100 | 静止 |
| 水 | 潮汐水洼 | tidal_pool | 100×60 | 静止 |
| 水 | 礁岩柱 | reef_pillar | 78×114 | 静止 |
| 水 | 贝市篷棚 | coral_stall | 98×88 | 静止 |
| 水 | 冰岩 | ice_boulder | 66×54 | 静止 |
| 水 | 潮生草 | sea_grass | 48×48 | 40 / 1.3 / 2.8 |
| 水 | 飞瀑岩 | waterfall_stone | 78×114 | 静止 |
| 火 | 熔岩池 | lava_basin | 100×60 | 静止 |
| 火 | 黑曜石簇 | obsidian_spires | 76×82 | 静止 |
| 火 | 硫磺喷口 | sulfur_vent | 90×42 | 静止 |
| 火 | 余烬枯树 | ember_tree | 96×112 | 96 / 0.4 / 3.4 |
| 火 | 积灰堆 | ash_drift | 90×42 | 静止 |
| 火 | 焰花 | fire_bloom | 54×48 | 41 / 1.5 / 2.4 |
| 火 | 炽晶簇 | ember_crystal | 76×82 | 静止 |
| 火 | 火铜岩 | fire_ore | 66×54 | 静止 |
| 火 | 熔鳞巢 | scale_nest | 72×46 | 静止 |
| 火 | 玄武岩柱 | basalt_stack | 78×114 | 静止 |
| 火 | 炭化枯木 | charred_log | 88×46 | 静止 |
| 火 | 灰烬草 | cinder_grass | 48×48 | 40 / 1.2 / 2.8 |
| 火 | 灼岩石门 | fire_arch | 112×100 | 静止 |
| 火 | 炉火摊棚 | forge_stall | 98×88 | 静止 |
| 火 | 地热泉 | hot_spring | 100×60 | 静止 |
| 火 | 熔泡池 | lava_bubbles | 100×60 | 静止 |
| 金 | 铜锈树 | copper_tree | 96×112 | 96 / 0.3 / 3.8 |
| 金 | 精铁矿 | iron_outcrop | 66×54 | 静止 |
| 金 | 秘银晶簇 | silver_crystal | 76×82 | 静止 |
| 金 | 磁铁晶柱 | magnet_spires | 76×82 | 静止 |
| 金 | 齿轮残堆 | gear_heap | 78×54 | 静止 |
| 金 | 导灵线圈 | wire_coil | 62×44 | 静止 |
| 金 | 机核基座 | core_pedestal | 76×94 | 静止 |
| 金 | 金沙堆 | gold_sand | 90×42 | 静止 |
| 金 | 锈桶 | rusty_barrel | 46×60 | 静止 |
| 金 | 残破管道 | broken_pipe | 88×54 | 静止 |
| 金 | 钢穹门 | steel_arch | 112×100 | 静止 |
| 金 | 铸铁摊棚 | metal_stall | 98×88 | 静止 |
| 金 | 铜绿矿石 | copper_boulders | 66×54 | 静止 |
| 金 | 铆钉铁柱 | iron_pillar | 78×114 | 静止 |
| 金 | 导线草 | cable_reeds | 48×48 | 40 / 0.8 / 3.2 |
| 金 | 旧熔炉 | furnace | 76×94 | 静止 |

每生态使用 `<生态>_ground_tiles.png/.tres`，图集256×800，单块16×16；第0～15行是小路，16～31行是资源地，32～47行是矿物或沉积斑块，48行8种基础地面，49行8种内洞底色。边缘为 `<生态>_edges_tiles.png`，源自各生态原图集的调色副本，保持同位置像素轮廓和原TileSet碰撞。原文件不覆盖。基础地面格子、旧障碍、边界、桥口格子及连接开关完整保留。

| 生态 | 基础地面 | 小路 | 资源地 | 沉积斑块 | 内洞底色 |
| --- | --- | --- | --- | --- | --- |
| 土 | #baa171 | #d6bb85 | #ae9062 | #ac8062 | #85765f |
| 水 | #7ba6a0 | #d4ceb0 | #5a9394 | #9ab9b2 | #3f7d8c |
| 火 | #71646b | #b39b83 | #5d5967 | #967064 | #b05e4e |
| 金 | #7d8b78 | #c1b38b | #657c70 | #9a9570 | #4e716c |

每图的隐藏ResourceAreas按实际材料配置绑定对应景物，精确绑定见 `build_other_biomes.py::MATERIAL_PROPS`。各片候选区域对应实际景物簇，道路在区域之间弯行。作者生成时按原地面和障碍调整整个景物簇，原水洞、坑洞保持不通行；晶澈之河的海藻带放在完整的上岸。运行时仍由原240候选×20轮算法避障，间距7世界像素。资源卡的Root为z=2，前景为z=1，地面景物为z=0；水洼、灰堆、金沙等平面景物不覆盖人物。新静物不新增实体碰撞，原地图的实体障碍保持。

原Ground的其他旧视觉明细层和旧Decorations停显，以免新旧两套装饰叠加。原明细瓦片与碰撞数据保留。内洞用原生WaterBasin瓦片层z=-1补底，不新增通行地面。道路形状由下述统一绘图源生成，并从实际桥口中心衔接；旧中央调试Label停显，正式入场提示保持。

完整试玩为 `scenes/map_scenes/previews/all_biomes_walk.tscn`，F1～F5选木土水火金，[ / ]查看60处，V切1倍／1.5倍。五生态共用此入口，旧木生态单独入口已经合并。正式地图无预览快捷键。验收及实机图见[五生态地图美术验收](../../docs/五生态地图美术验收.md)。两项运行测试现分别覆盖60图×256种子及95种景物场景。


## 不同形状的道路

`road_shapes.py::design()` 按每生态地点顺序和生态序号选择10种内部路网，索引为 `(地点索引+(生态阶数-1)*3)%10`。形状依次是林间环路、双弯岔路、斜向双叉、偏心回环、长弧支路、遗迹尽头、曲折峡路、月牙弯路、支环小径、双环连廊。每图内部控制点另按地点标识字符码和偏移：x为 `(和%5-2)*9` 世界像素，y为 `(和%3-1)*10` 世界像素；四个出口不偏移。具体折线路径与最终路形以代码和地图瓦片为准。

`build()` 只在原地面内布路，避开原Boundary、Obstack和古树ArtSolids外接矩形。路心只使用四邻格都有地面的安全格，八方向搜索禁止从障碍角落斜穿；基础步长为相邻格欧氏距离，叠加景物脚部避让成本 `Σ7*exp(-((x-景物x)/42)^2-((y-景物y)/26)^2)`，x/y单位为世界像素。搜索以已画的控制点为目标，保留作者想要的环路、分岔和尽头支路。路心向四周一格扩成3×3瓦片宽带（每格16像素），仅保留原地面且无实体障碍的部分；出口窄段按原有地面接上桥口。生成时验证整张路网四向连通，运行测试再检查实际TileMapLayer与四个桥面衔接。

每张 `Ground/TileMapLayer2` 用 `metadata/road_style` 记录形状。长桥原有覆盖到房间内部的部分按同位置地面铺法同步，不会再盖出旧直线十字。地面色、景物、资源区域、原碰撞与出口位置保持；调整道路请编辑本源文件后分别运行木生态或其他四生态生成器。完整重建仍生成这些路形，不会恢复旧十字路。

临时实机截图保存到已忽略的 `wood_previews/` 和 `other_previews/` 后，可运行 `python -X utf8 art_sources/room_landscapes/build_preview_sheets.py` 重建五张12地点对照、四生态总览及道路对照；脚本只整理Godot截图。

提交时只保留本目录的绘图源、素材表和汇总验收图，逐图原始截图、旧动画样片和旧遮挡截图不提交。`.gdignore` 使本目录不被Godot导入；实际游戏贴图仍从 `res/content/scenery/` 加载。游戏内容清单位于 `docs/游戏内容清单.md/.html`。
