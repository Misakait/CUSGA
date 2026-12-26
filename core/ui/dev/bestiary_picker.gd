extends HBoxContainer

## 开发者即时战斗选项。只列出当前配置中的对手，不保存战斗对象、不写存档、不修改采集规则。

## 采集标签按实际地图进度排列。标识与卡胚、战斗五行的数字编号分开。
const REGIONS := {
	&"wood_encounter": "木境", &"earth_encounter": "土境", &"water_encounter": "水境",
	&"fire_encounter": "火境", &"gold_encounter": "金境"
}
## 下标沿用战斗属性编号。原有遭遇组可能混有不同属性，单独分组展示。
const SCHOOLS := ["原组", "木系", "金系", "水系", "土系", "火系"]
## 地图选择框的第一个位置保留原来的全池随机入口。
const RANDOM: int = 0

## 调用时通过协调器读当下的主场景配置，切换世界不能使用失效的调用目标。
var _provider: Callable
## 仅保存一张地图的名称、分组与标识，后续战斗要从管理器重新查找资源。
var _choices: Array = []
## 选图才请求一次名单。初始随机状态不加载任何怪物。
@onready var _biome: OptionButton = $Biome
## 选择战斗五行或原组，避免将所有怪物堆入一个长菜单。
@onready var _school: OptionButton = $School
## 列出当前组的对手。普通、精英和首领沿用正式槽位顺序。
@onready var _enemy: OptionButton = $Enemy


func _ready() -> void:
	_biome.add_item("随机")
	for tag: StringName in REGIONS:
		_biome.add_item(REGIONS[tag])
		_biome.set_item_metadata(_biome.item_count - 1, tag)
	_biome.item_selected.connect(_pick_biome)
	_school.item_selected.connect(_pick_school)
	_pick_biome(RANDOM)


## 打开开发者面板时绑定可用的名单入口，新的宿主从随机开始。
## @param provider 以地图标签查询候选项的协调器方法。
## @return 无。反复打开同一局的面板时保留此前选择，便于重复试打。
func bind_provider(provider: Callable) -> void:
	if _provider == provider:
		return
	_provider = provider
	_biome.select(RANDOM)
	_pick_biome(RANDOM)


## 读取即时战斗请求，只有显式选择随机才能发出空字符串。
## @return 当前选项身份，名单不可用时返回管理器会拒绝的无效标识。
func selected_id() -> String:
	if _biome.selected == RANDOM:
		return ""
	if _enemy.disabled or _enemy.selected < 0 or not _provider.is_valid():
		return "invalid"
	return _enemy.get_item_metadata(_enemy.selected)


func _pick_biome(index: int) -> void:
	_school.clear()
	_choices = []
	if index != RANDOM and _provider.is_valid():
		_choices = _provider.call(_biome.get_item_metadata(index))
	for row: Dictionary in _choices:
		# 只展示真实有候选项的分组，本地属性排在最前。
		var element: int = row.element
		if element >= 0 and element < SCHOOLS.size() and _school.get_item_index(element) < 0:
			_school.add_item(SCHOOLS[element], element)
	_school.disabled = _school.item_count == 0
	if _school.disabled:
		_school.add_item("五行")
	_school.select(0)
	_pick_school(0)


func _pick_school(index: int) -> void:
	_enemy.clear()
	if not _school.disabled:
		for row: Dictionary in _choices:
			if row.element == _school.get_item_id(index):
				_enemy.add_item(row.label)
				_enemy.set_item_metadata(_enemy.item_count - 1, row.id)
	_enemy.disabled = _enemy.item_count == 0
	if _enemy.disabled:
		_enemy.add_item("全部对手" if _biome.selected == RANDOM else "暂无对手")
	_enemy.select(0)
