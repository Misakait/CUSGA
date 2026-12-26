extends RefCounted

## 地图只选择强度档，卡胚只选择五行。两者的金分别叫 gold 和 metal，不能共用枚举。
## 目录按地图、技能五行分层，开局和刻印不需要加载 500 张牌或扫描怪物用牌。

## 生产地图的根目录，后面的第一段是生态名，分支和过渡房间同样适用。
const MAP_ROOT: String = "res://scenes/map_scenes/map_env/"
## 旧项目和开局检查器使用的公共根目录，新增五境池独立置于其下。
const SKILL_DIRECTORY: String = "res://resources/skill_cards"
## 卡牌根目录，旧卡仍保留在上一级给战斗补牌、怪物和旧存档使用。
const CARD_ROOT: String = SKILL_DIRECTORY + "/biomes/"
## 顺序与 map_control.tscn 的生产数组一致，缺少地图时只允许进入第一档。
const BIOMES: Array[String] = ["wood", "earth", "water", "fire", "gold"]
## 以战斗元素编号作键，值是制卡工具生成的属性目录。
const SCHOOLS: Dictionary = {1: "wood", 4: "earth", 3: "water", 5: "fire", 2: "metal"}
## 开局只发三星池中的牌，防止跳过第一张地图的搭配过程。
const START_STAR: int = 3


## 将当前房间资源路径转换为地图档位，无地图或非生产地图按木境处理。
## @param scene_path MapSceneResource.scene_path 的完整资源路径。
## @return 五个生产地图目录名之一。
static func biome_for_scene(scene_path: String) -> String:
	if scene_path.begins_with(MAP_ROOT):
		# 只匹配路径段，防止房间文件名带有另一生态的字样。
		var key: String = scene_path.trim_prefix(MAP_ROOT).get_slice("/", 0)
		if key in BIOMES:
			return key
	return BIOMES[0]


## 在玩家确认刻印时读取当前坐标，不缓存上次打开面板时所在房间。
## @param model 当前局的 MapWorldModel，测试或独立场景可为 null。
## @return 当前生态目录名，地图尚未加载时只返回第一档。
static func current_biome(model: Node) -> String:
	if not is_instance_valid(model) or not model.has_method("get_scene_resource"):
		return BIOMES[0]
	# 只读逻辑坐标，预加载的相邻房间和地图浏览位置均不参与判断。
	var room: Resource = model.call("get_scene_resource", model.get("current_position")) as Resource
	return biome_for_scene(str(room.get("scene_path"))) if room != null else BIOMES[0]


## 加载单个生态、单个五行的可用牌，返回独立数组，牌的共享配置只读。
## @param biome 生产生态名。非法目录不参与路径拼接。
## @param element 战斗五行编号。
## @return 按路径排序的真实技能卡，空池由刻印服务拦截扣费。
static func cards_for(biome: String, element: int) -> Array[Resource]:
	# 独立结果避免一次洗牌或筛选改变其它抽取。
	var result: Array[Resource] = []
	if biome not in BIOMES or not SCHOOLS.has(element):
		return result
	# 使用引擎资源目录接口识别导出包内已重映射的 .tres。
	var directory: String = CARD_ROOT.path_join(biome).path_join(SCHOOLS[element])
	for file_name: String in ResourceLoader.list_directory(directory):
		if not file_name.ends_with(".tres") or file_name.begins_with("test_card_"):
			continue
		# 校验脚本实际解析的元素，防止挪错目录的资源混入另一个卡池。
		var card: Resource = load(directory.path_join(file_name)) as Resource
		if card != null and card.get("Skill") != null and card.get("Element") == element:
			result.append(card)
	result.sort_custom(_by_path)
	return result


## 构造开局候选全集。只在开局界面首次请求时调用，由界面缓存。
## @return 首图五行三星池，保持跨属性的稳定路径顺序。
static func starter_cards() -> Array[Resource]:
	# 避免把高星牌带入开局，即使刻印的星级权重以后发生变化。
	var result: Array[Resource] = []
	for element: int in SCHOOLS:
		for card: Resource in cards_for(BIOMES[0], element):
			if card.get("StarLevel") == START_STAR:
				result.append(card)
	result.sort_custom(_by_path)
	return result


static func _by_path(left: Resource, right: Resource) -> bool:
	return left.resource_path < right.resource_path
