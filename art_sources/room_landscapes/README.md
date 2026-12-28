# 五生态像素景物与地图美术

五生态60个地点已接入专用原生瓦片地面与95种独立景物。木生态31种，土、水、火、金各16种。绘制源使用 Pillow 的整数像素绘图，不使用图像模型。各素材保存为透明底 PNG，场景采用2倍整数缩放。地面与固定部分保留最近邻采样，植物上部由原生动画轻摆，同样使用最近邻采样。下方保留木生态维护说明；土水火金的素材表、动画参数与重建方法见本文末节。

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

木生态地面是 `res/content/scenery/wood/wood_ground_tiles.png` 和同名 TileSet，每格 16×16 像素。五生态共用的瓦片结构、配色和道路画法见下方地面色表。

边缘图集 `wood_edges_tiles.png` 为320×320像素，按原 `res/UI/尘世原.png` 调色，保留同位置轮廓和原 TileSet 碰撞。原图保留，其他地图不引用新图集。12图仍使用原生 TileMapLayer；地面覆盖格子、固定边界、桥口位置和方向开关保留。

重建完整木生态时运行 `python art_sources/room_landscapes/build_wood_biome.py`，生成31张景物贴图、31个独立场景、12张拼合场景和地面铺法。原两图生成入口 `build_wood_samples.py` 仍可用；重建全部应以 `build_wood_biome.py` 为准。新增20张贴图源为 `draw_wood_expansion.py`。只绘制独立景物可运行 `draw_pixel_scenery.py`。重建会覆盖上述生成文件；长期改变摆放应编辑生成源，或停止重建后在 Godot 编辑场景。随后用 Godot 4.7.1 编辑器 MCP 扫描文件系统，实机截图需重新运行游戏采集。

试玩入口为 `scenes/map_scenes/previews/all_biomes_walk.tscn`。按F6、完成选卡后，F1～F5切生态，按 [ / ] 逐处查看60张地图，1／2回巨树／竹径，3／4到树后／竹后查看遮挡，V切换1倍全景与正式1.5倍率，WASD行走。正常游戏不加载预览快捷键。测试场景 `tests/godot/painted_resource_runtime_tests.tscn` 覆盖60图各256个种子、16种桥口组合、区域匹配、完整生成、卡片间距、阻挡、数据保留及失败时坐标不变。`scenery_prop_runtime_tests.tscn` 使用真实物理检测验证95个单件场景的靠近淡化、离开恢复、快速折返、原生动画及暂停。详细操作见[五生态验收说明](../../docs/五生态地图美术验收.md)。

## 单件场景与动画

`scenes/map_scenes/decorations/props/` 内每张贴图对应一个同名 `.tscn`。打开任意场景即可直接调整动画和检测区，不需要修改着色器或房间控制器。

每件景物包含 `Sprite2D`、`AnimationPlayer`、`Proximity/CollisionShape2D`。植物另有固定的 `Base` 显示根部；上部 `Sprite2D` 以根部为轴轻摆，使用最近邻采样。静物保留同样的场景结构，动画播放器为空，不播放摆动。两个精灵使用同一张透明贴图的不同矩形区域。接地阴影画在独立景物 PNG 内。例如木生态的 `ground_shadow()` 用两层深青灰，土、水、火、金的 `shadow()` 用两层半透明椭圆，让脚与附近地色衔接。阴影随景物一起淡化。

`Proximity` 是只检测玩家的区域：物理层0、掩码16，不产生实体阻挡；矩形宽高为贴图宽高各加24原图像素，中心位于 `(0,-贴图高度/2)`，跟随场景2倍缩放。玩家进入区域时，`scripts/map_scripts/scenery_prop.gd` 用一个Tween将整件景物淡到35%不透明度，离开恢复100%，各用0.18秒正弦缓入缓出。Inspector可调整 `nearby_opacity` 和 `fade_duration`。快速折返会取消旧Tween，从当前透明度继续。检测由区域进入／退出信号驱动，没有每帧扫描玩家或更新景物材质的逻辑。

高景物按独立场景配置使用 z=1，草花、落叶、贴地水洼等使用 z=0；`RoomContentRoot` 的资源卡使用 z=2。角色靠近时可看见遮住角色的树冠或大景物逐渐变透明，走到根部仍有实体接触。暂停会同时停止动画和渐变。

### 行走、门洞与池岸

景物与玩家接触的形状由 [prop_footprints.py](prop_footprints.py) 统一维护。95 种独立景物中有 65 种带 `Footprint` 静态物理体（木 14、土 12、水 12、火 13、金 14），物理层 **32**、掩码 **16**。脚部多边形以原图底边中点为原点，实例应用 **2 倍**缩放和水平镜像。树木只挡树干，屋棚只挡底座；叶冠、屋檐和贴地阴影下可行走。30 种柔软或零散景物允许通过，包括浆果丛、纤维草、阔叶灌丛、花簇、蘑菇、海藻和落叶。名称与顶点以 `FOOTPRINTS` 为准。

* 常规岩石、竹根和设备底座采用八边形，按外接框宽度的 **20%**、高度的 **28%** 切角，横纵切量分别取整并至少为 **2 原图像素**。角色沿斜边移动时使用原有滑动碰撞。古树、横木和八种共用岩脚的矿岩单独描边，摊位按柜台底座阻挡。
* 每座门拱的两侧基脚各有一个多边形。石、海、火、钢门两脚内缘在 **x=−23 和 +24**，树根拱在 **x=−31 和 +28**；2 倍摆放后的中央净宽分别为 **94、118 世界像素**。
* 林间浅池的脚部外框为 `(−37, −48)～(35, −9)` 原图像素。潮池、银鱼池、熔岩池、熔岩泡、热泉与流沙坑各按十一点水线阻挡池面，鱼卡和池畔物资可落在匹配区域的岸边。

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

表中动画为“截线y（原图像素）／最大左右摆角（度）／一轮（秒）”；其余素材的AnimationPlayer为空。全部沿用前述单件场景、0.18秒靠近淡至35%、离开恢复100%的参数。植物上下部和静物均使用最近邻采样，实例统一2倍整数缩放。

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

每个生态的 `<生态>_ground_tiles.png/.tres` 图集均为 **512×800 像素**，单格 **16×16**。第 0～15 行是小路，16～31 行是资源地，32～47 行是沉积斑块，第 48、49 行分别有 8 种基础地面、内洞底色。`ground_art.py::ground_atlas()` 按上、右、下、左、左上、右上、右下、左下八邻格画路肩。相邻瓦片共享边中点，利用四角覆盖度让倒角沿整块瓦片延伸。满格道路留白，草叶、风蚀沙纹、潮纹、页岩和铜锈刻痕等只出现在对应地表；`ground_variant(x, y)` 按格子坐标稳定选择 8 个变体。桥肩与底图使用同一取值，桥面和室内重叠位置使用同一格的路肩瓦片；拼缝两侧各自按隔壁有路绘制。边界图 `<生态>_edges_tiles.png` 沿用各自原图的透明轮廓。土、水、火、金的边界、桥侧缘及使用这套图集的障碍边块由 `ground_art.py::paint_edge_tiles()` 分别绘成断续砂砾、潮痕、玄武岩裂纹和铜锈刻痕。落笔限于实际用到的图集格，原像素透明度逐点保留。房间中的图集坐标与各自 TileSet 的碰撞多边形保持一致。

`build_other_biomes.py::bind_edges()` 负责把旧房间里引用同一原始 PNG 的图集源接到专用边界图。部分桥口与障碍把该 PNG 的 Godot 导入路径内嵌在场景内；构建器按原图的 `.import` 文件比对完整路径，只替换匹配的纹理引用。火生态单独的 `火-生态-Obstacle.png` 继续用于其专属障碍。

| 生态 | 基础地面 | 小路 | 资源地 | 沉积斑块 | 内洞底色 |
| --- | --- | --- | --- | --- | --- |
| 木 | #669852 | #c3a26d | #54875a | #839554 | #459783 |
| 土 | #c29d70 | #d9b781 | #b58e61 | #ae7e62 | #88745a |
| 水 | #6da7a2 | #c4c6a9 | #57969a | #8db3a7 | #377e90 |
| 火 | #726470 | #af9483 | #605a6b | #926f68 | #b95d49 |
| 金 | #788d7f | #bfac84 | #637f77 | #99936f | #4a766f |

各片隐藏多边形 `ResourceAreas` 以材料标识关联真实景物簇，土水火金具体映射在 `build_other_biomes.py::MATERIAL_PROPS`。硬质主景放在产区一侧，矮草沿地表色块边缘成小群，前方留出可采集的空地。晶澈之河的海藻带位于连续上岸；木生态藤沼的鱼区沿着池塘。运行时先把所有景物实体转为房间坐标。每个资源中心的脚下 **34×39 世界像素**（左上偏移 **−17、−15**）须同时满足地面、边界、障碍、景物实体检查，正常卡面之间相隔 **7 世界像素**。详细抽样及旧房间规则见[地形物资配置](../../docs/地形物资配置.md)。

原地图的其他地面明细层、旧 Decorations 和中央调试 Label 停显。封闭洞底由 `MapContainer/Ground/WaterBasin` 在 z=−1 着色。岛屿南侧的露根土层、砂岩层理、潮礁、玄武岩和金属断面位于 `MapContainer/IslandFace`，z=−8；这两层都不作为可行走地面。断面源稿在 `island_faces.py`，纹理为 `res/content/scenery/island_faces.png`（**256×160**，每生态使用两行 16 像素瓦片）。连续岩层按地点选择起始列，外沿向下露出 **14～26 像素**。生成时只跳过地面和封闭洞，断面从桥下连续通过，并裁在房间的 **80×45 格**内。两种地图重建入口都会生成该图集、TileSet 和各房间的静态断面层。

完整试玩为 `scenes/map_scenes/previews/all_biomes_walk.tscn`，F1～F5选木土水火金，[ / ]查看60处，V切1倍／1.5倍。五生态验收共用此入口。正式地图无预览快捷键。验收及实机图见[五生态地图美术验收](../../docs/五生态地图美术验收.md)。两项运行测试现分别覆盖60图×256种子及95种景物场景。


## 岛外水面与地面点缀

正式房间的 `MapContainer/Obstack/TileMapLayer` 保留空节点以便旧路径读取。生成入口在布路前调用 `shore.py::clear_old_blocks()` 清空旧瓦片并禁用该层的显示、碰撞和导航。行走仍受岛岸、封口、桥栏以及独立景物的接地实体约束。开桥时 `Planks` 跟随桥面，闭桥时 `EndCap` 跟随封口。它们使用父层的显示顺序，不额外添加物理实体。

`terrain_paint.py` 以地点名固定取样。图集第 16～31 列在 0～15 行存放 256 种四角色阶组合，在 16～17 行存放桥板和封口，在 18～20 行存放片石、碎砾和路边苔痕。每个角点有 4 个色阶，同一角点由相邻瓦片共用。`TerrainTone` 覆盖原生地面，`PathMarks` 在路心、道路内侧边缘、道路外侧边缘和其他地面分别按 26%、17%、52%、6.5% 取样，避开桥端。两层只显示，不参与碰撞。场景景物通过 `scenery_finish.py` 在原尺寸上重绘或加工，保持原动画切线与接地坐标。

场景的 `PixelScenery/IslandWater` 使用共享的 `res/content/scenery/island_water.png`，原图 320×180 像素，按 6×6 平铺并放大 2 倍，每侧向外多绘一间房的距离，绘制在 z=−12。水纹按房间尺寸衔接，位于岛岸断面、内部池底和桥面下方，不参与移动、碰撞、导航或资源选址。大地图缩略图保留透明海域。

`PixelScenery/SurfaceDetail` 是无碰撞、无导航的原生瓦片层。每块 16×16 原图像素，按 2 倍最近邻采样。图集第 48 与 49 行的第 8～15 列分别绘制 8 种地被和 8 种路面碎石。以地点标识初始化独立随机序列，在 2×2 格完整地面内取样，排除边界、障碍、桥面、桥栏和封口。含 0、1、2、3、4 格道路时放置概率依次为 27%、46%、0%、0%、39%。场景加载时直接读取生成的坐标。地表与水面由 `art_sources/room_landscapes/surface_detail.py` 绘制。

## 景物落脚

`scenery_layout.py::settle_props()` 按 8 世界像素间隔搜索半径 176 世界像素内的合法落脚点。实体必须完整落在地面上，避开墙、障碍、出生脚印和其他实体。瀑布与对应的接水潭允许贴合，藤蔓湿地的荷叶和香蒲保留原有水岸构图。相邻硬景物的落脚高度差不超过 64 世界像素时，不透明轮廓重叠面积上限为较小者的 58%。

在合法点中选代价最低处，以下数值使用世界像素。代价以位移平方为基础，移出原采集带加 176²。硬景物进入预留通道加 56²，配套接水潭除外。通道为实体横向扩展最多 36、纵向最多 20 的圆角范围，出生点另预留以 (640,377) 为中心、半轴 60 和 49 的椭圆。软植被根脚与硬景物重叠加 40²，与已有软植被之间满足 dx² + 2dy² < 32² 时加 32²。这些间距只影响离线选点，不放大游戏里的真实碰撞。

## 不同形状的道路

`road_shapes.py::design()` 按每生态地点顺序和生态序号选择10种内部路网，索引为 `(地点索引+(生态阶数-1)*3)%10`。形状依次是林间环路、双弯岔路、斜向双叉、偏心回环、长弧支路、遗迹尽头、曲折峡路、月牙弯路、支环小径、双环连廊。每图内部控制点另按地点标识字符码和偏移：x为 `(和%5-2)*9` 世界像素，y为 `(和%3-1)*10` 世界像素；四个出口不偏移。具体折线路径与最终路形以代码和地图瓦片为准。

绘制器把独立景物的接地多边形按实例坐标、缩放及镜像铺到16像素网格。任何触到实体的格子与原 Boundary 一起排除。`build()` 从上下左右四邻皆可走的格子中选取最大的四向连通区域，把路网控制点吸附到这个区域；八方向搜索禁止穿过障碍角；基础步长为相邻格欧氏距离，叠加景物脚部避让成本 `Σ7*exp(-((x-景物x)/42)^2-((y-景物y)/26)^2)`，x/y单位为世界像素。搜索以已画的控制点为目标，保留作者想要的环路、分岔和尽头支路。路心向四周一格扩成3×3瓦片宽带（每格16像素），仅保留原地面且无实体障碍的部分。接往边界的道路使用下述桥口截面。

每个房间宽80格、高45格，拼接位置由地图模型按1280×720像素确定。以左上角为第0列、第0行，东西两侧在第20～23行铺路（中心 y=352，宽64像素），南北两侧在第37～39列铺路（中心 x=616，宽48像素）。这两段是五生态原桥栏之间都能通行的截面。`road_shapes.py::PORTALS` 固定最外两排的路面，随后从开口向内查找已有主路，优先向房内前进，遇到原碰撞和景物占地时绕行。超出室内地面的路只铺在真实桥面上。生成桥头瓦片的八邻居掩码包含对面房间对应的一排，从任一方向跨界均不会出现封头草边。没有双向连接时，原场景控制器关闭该方向的桥面并启用岸边封口。

每张 `Ground/TileMapLayer2` 用 `metadata/road_style` 记录形状。长桥原有覆盖到房间内部的部分按同位置地面铺法同步，不会再盖出旧直线十字。调整道路请编辑 `road_shapes.py`；调整实体轮廓请编辑 `prop_footprints.py`，再运行涉及生态的生成器，使独立场景和道路同时使用新形状。完整重建仍生成这些路形，不会恢复旧十字路。

临时实机截图保存到已忽略的 `wood_previews/` 和 `other_previews/` 后，可运行 `python -X utf8 art_sources/room_landscapes/build_preview_sheets.py` 重建五张12地点对照、四生态总览及道路对照；脚本只整理Godot截图。

大地图底图从 `resources/content/content_manifest.json` 枚举正式地点。改动岛岸、道路或景物位置后，在项目根目录运行 `python -X utf8 art_sources/room_landscapes/build_map_thumbnails.py`，一起更新 `res/content/scenery/world_map/rooms.png` 和 `rooms.json`。每幅图保留完整房间边界，从 1280 × 720 世界像素缩到 160 × 90 像素；透明边距参与图钉坐标换算。采集点和开放的桥由运行时根据本局数据叠加。

海图底纸、手记纸、罗盘与生态印章在同一素材目录。编辑 `draw_atlas_stationery.py` 后，在项目根目录运行 `python -X utf8 art_sources/room_landscapes/draw_atlas_stationery.py` 重绘这四张像素图。五枚印章从左到右依次为木、土、水、火、金，每格 64 × 64 像素。大地图操作和验收步骤见[五生态地图美术验收](../../docs/五生态地图美术验收.md#在大地图核对地点与采集点)。

手记中间的风景横幅由 `python -X utf8 art_sources/room_landscapes/draw_biome_vignettes.py` 重建。输出文件为 `res/content/scenery/world_map/biome_vignettes.png`，尺寸 **272 × 380 像素**，从上到下放置木生态古树、土生态峡谷、水生态瀑布、火生态火山口和金生态冶炼场五幅 **272 × 76 像素**的透明底套色木刻。

提交时只保留本目录的绘图源、素材表和汇总验收图，逐图原始截图、旧动画样片和旧遮挡截图不提交。`.gdignore` 使本目录不被Godot导入；实际游戏贴图仍从 `res/content/scenery/` 加载。游戏内容清单位于 `docs/游戏内容清单.md/.html`。
