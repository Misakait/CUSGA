## 场景管理器，支持场景缓存。
## 场景实例化一次后缓存在内存中，切换时只做 remove/add，不销毁。
## Autoload — 注册后删掉旧的 Warehouse Autoload。
extends Node

## 场景 ID → 资源路径，集中管理。
const SCENE_MAP: Dictionary = {
	"main_menu": "res://scenes/main_menu_scenes/login_menu.tscn",
	"warehouse": "res://scenes/Warehouse/WarehouseNew.tscn",
	"shop": "res://scenes/Shop/ShopNew.tscn",
}
const UI_ENTER_METHOD: StringName = &"play_ui_enter"
const UI_EXIT_METHOD: StringName = &"play_ui_exit"

## 缓存池：scene_id → 场景实例。实例化一次，永不销毁。
var _cache: Dictionary = {}
var _current_id: String = ""
## 从旧页面退场到新页面入场完成期间，只接收一次导航请求。
var _switching: bool = false
var _switch_serial: int = 0

var target_spawn_id: String = ""

func _ready() -> void:
	# 抓住游戏启动时加载的首个场景（Project Settings → Main Scene），缓存它
	var initial_scene: Node = get_tree().current_scene
	if initial_scene:
		_cache["main_menu"] = initial_scene
		_current_id = "main_menu"

	GlobalEventBus.scene_requested.connect(_on_scene_requested)

	if initial_scene and initial_scene.has_method("init"):
		initial_scene.init()

func _exit_tree() -> void:
	if (is_instance_valid(GlobalEventBus)
			and GlobalEventBus.scene_requested.is_connected(_on_scene_requested)):
		GlobalEventBus.scene_requested.disconnect(_on_scene_requested)
	# 切页期间缓存保留整棵界面树。退出应用时引擎只释放仍在树上的页面，
	# 其余脱离父节点的仓库、商店和菜单必须由持有缓存的管理器同步释放。
	for cached: Variant in _cache.values():
		if is_instance_valid(cached) and cached.get_parent() == null and not cached.is_inside_tree():
			cached.free()
	_cache.clear()


func _on_scene_requested(scene_id: String) -> void:
	if _switching or scene_id == _current_id:
		return

	var path: String = SCENE_MAP.get(scene_id, "")
	if path.is_empty():
		push_error("SceneManager: unknown scene_id '%s'" % scene_id)
		return

	_switch_to(scene_id, path)

func _switch_to(target_id: String, target_path: String) -> void:
	_switching = true
	_switch_serial += 1
	var serial: int = _switch_serial
	# 先确认目标可用，再让当前页面退场；加载失败时仍保留可操作的原页面。
	var cached_target: Variant = _cache.get(target_id)
	if not is_instance_valid(cached_target):
		_cache.erase(target_id)
		cached_target = null
	var target: Node = cached_target
	if target == null:
		var packed: PackedScene = load(target_path) as PackedScene
		if not packed:
			_switching = false
			push_error("SceneManager: failed to load '%s'" % target_path)
			var visible_scene: Node = get_tree().current_scene
			if visible_scene != null and visible_scene.has_method(UI_ENTER_METHOD):
				visible_scene.call(UI_ENTER_METHOD)
			return
		target = packed.instantiate()
		_cache[target_id] = target

	# 1. 解析当前场景：先把「缓存实例是否还活着」判掉，再决定移除谁。
	#
	# 缓存里的实例可能已经被 Godot 释放：Main 由 main_menu.gd 用
	# change_scene_to_file 直接加载，那一刻作为旧 current_scene 的主菜单实例就被回收了，
	# 而 _current_id 仍停在 "main_menu"。进游戏、再从暂停菜单退回主菜单之后，
	# 这次切换若不丢弃失效缓存，就会撞上已释放实例，并把旧场景留在树上继续运行。
	var cached_current: Variant = _cache.get(_current_id)
	if not is_instance_valid(cached_current):
		_cache.erase(_current_id)
		cached_current = null

	var current: Node = cached_current
	# 缓存里没有可用的当前场景时回退到运行时的 current_scene：
	# 它才是真正挂在树上、需要被移除的那一个。
	if current == null:
		current = get_tree().current_scene

	# 局外页面使用自己的退出/进入动效，不叠加战斗与换房使用的全屏黑幕。
	var continue_switch: Callable = _finish_ui_switch.bind(current, target, target_id, serial)
	if current != null and current.is_inside_tree() and current.has_method(UI_EXIT_METHOD):
		current.call(UI_EXIT_METHOD, continue_switch)
	else:
		continue_switch.call()


func _finish_ui_switch(current: Node, target: Node, target_id: String, serial: int) -> void:
	if serial != _switch_serial:
		return
	if is_instance_valid(current) and current.get_parent():
		if current.has_method("exit"):
			current.exit()
		current.get_parent().remove_child(current)

		# 只有缓存池里的实例才允许「移除后留着复用」；其余都是临时场景——典型来源是
		# main_menu.gd / pause_menu.gd 用 change_scene_to_file 载入、SceneManager 只是
		# 顺手把它从树上摘下来的那一个。临时场景一经 remove_child 就再无引用，若不显式
		# 回收就会变成永久孤儿：它的子节点、内联子资源和信号连接全部继续存活，并污染
		# 后续复用的同场景实例（例如 main_menu 共享的 Snapper 吸附记录会因此被旧卡牌占死）。
		if not _cache.values().has(current):
			current.queue_free()

	# 3. 挂入场景树，设为 current_scene
	get_tree().root.add_child(target)
	get_tree().current_scene = target
	_current_id = target_id
	if target.has_method("init"):
		target.init()
	if target.has_method(UI_ENTER_METHOD):
		target.call(UI_ENTER_METHOD, _finish_ui_enter.bind(serial))
	else:
		_finish_ui_enter(serial)


func _finish_ui_enter(serial: int) -> void:
	if serial == _switch_serial:
		_switching = false
