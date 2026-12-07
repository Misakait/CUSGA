extends Control

## 局内暂停菜单。
##
## 宿主是 `Main/UI/HUDLayer/HUDRoot`：该节点在局外探索与局内战斗中都不会被释放
## （局内战斗把 `battle.tscn` 作为 Main 的子节点挂载，`current_scene` 仍是 Main），
## 因此一份实例就能覆盖两种状态，不需要新增 Autoload，也不需要在 `battle.tscn`
## 里重复一份（见 .trellis/spec/frontend/state-management.md「局内战斗的 UI 宿主」）。
##
## 「继续游戏」与「暂停/恢复」共同映射到 `SceneTree.paused`
## 的开与关，「退出游戏」请求主动结束并展示结算。实际发奖、存档和场景切换
## 由 SettlementManager 统一完成，本组件不直接修改资产。
## 参数设置的「立即死亡」通过当前玩家生命组件产生正常死亡事实。

## 暂停开关的输入动作名，在 project.godot 中注册并绑定 ESC。
const PAUSE_ACTION: StringName = &"pause_game"
const JELLY_MOTION: GDScript = preload("res://core/ui/transitions/ui_transition.gd")
const PAUSE_OWNERS_GROUP: StringName = &"ui_pause_owners"
const PAUSE_HANDOFF_METHOD: StringName = &"take_pause_release_ownership"

## 退出游戏时切回的主菜单场景路径。
##
## 刻意走 `change_scene_to_file` 而不是 `GlobalEventBus.scene_requested`：
## `SceneManager` 只在主菜单、仓库、商店之间切换，进入 Main 之后它的 `_current_id`
## 仍然停在 `"main_menu"`，此时发 `scene_requested("main_menu")` 会被
## `_on_scene_requested` 的 `scene_id == _current_id` 判据提前吞掉，玩家按「退出游戏」
## 将毫无反应。这条路径与 `login_menu_controller.gd` 进入游戏时使用的
## `change_scene_to_file(MAIN_SCENE_PATH)` 保持对称，进出使用同一套场景语义。
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu_scenes/login_menu.tscn"

## 菜单是否处于展开状态。
##
## 用它而不是直接读 `SceneTree.paused` 作为开关判据：天赋选择界面
## （resources/talents/talent_manager.gd）也会把全局暂停置为 true，两者共用同一个
## 全局开关，必须有本地标志才能区分「菜单开着」与「别的系统正在暂停游戏」。
var _is_menu_open: bool = false

## 本次打开菜单之前，全局是否已经处于暂停状态。
##
## 若从地图接手了恢复责任，此值改为 false；关闭时再归还或交给其它仍打开的界面。
## 原本来自天赋选择等其它系统的暂停仍保留，避免让本该停住的界面重新开始运行。
var _was_paused_before_open: bool = false
## 暂停占有期覆盖退出动画，避免快速重开时把自身暂停误记成外部暂停。
var _owns_pause_state: bool = false
var _page_transition_pending: bool = false
var _menu_motion: JELLY_MOTION = null
var _option_motion: JELLY_MOTION = null
var _dimmer_tween: Tween = null

## 右上角常驻的暂停键。
@onready var _pause_button: Button = %PauseButton

## 暂停时才显示的整屏浮层，承载遮罩与菜单面板。
@onready var _pause_overlay: Control = %PauseOverlay

## 菜单第一行的「继续游戏」按钮。
@onready var _continue_button: Button = %ContinueButton
## 菜单中的「参数设置」按钮。
@onready var _options_button: Button = %OptionsButton

## 菜单中的「退出游戏」按钮。
@onready var _exit_button: Button = %ExitButton
## 暂停菜单的主选项页面。
@onready var _main_menu_page: Control = %MainMenuPage
## 参数设置页面实例。
@onready var _option_panel: Control = %OptionPanel
@onready var _dimmer: ColorRect = $PauseOverlay/Dimmer


## 初始化子控件引用，并把暂停键与菜单按钮接入各自流程。
## 返回值：无。
func _ready() -> void:
	# 暂停期间本节点必须继续处理输入与按钮事件，否则菜单弹出后再也关不掉自己。
	# 与天赋选择界面（talent_manager.gd）保持同一约定。
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(PAUSE_OWNERS_GROUP)
	_menu_motion = JELLY_MOTION.new()
	_menu_motion.name = "PauseJellyTransition"
	add_child(_menu_motion)
	_menu_motion.setup([_main_menu_page], 0.0, 0.18, 0.0, JELLY_MOTION.MotionStyle.FADE)
	_option_motion = JELLY_MOTION.new()
	_option_motion.name = "OptionsJellyTransition"
	add_child(_option_motion)
	_option_motion.setup([_option_panel], 0.015, 0.20, 0.0, JELLY_MOTION.MotionStyle.SOFT_SCALE)
	_pause_overlay.visible = false
	_show_main_menu_page()
	_pause_button.pressed.connect(_on_pause_button_pressed)
	_continue_button.pressed.connect(_on_continue_button_pressed)
	_options_button.pressed.connect(_on_options_button_pressed)
	_exit_button.pressed.connect(_on_exit_button_pressed)
	if _option_panel.has_signal(&"back_requested"):
		_option_panel.connect(&"back_requested", _on_option_panel_back_requested)
	if _option_panel.has_signal(&"death_requested"):
		_option_panel.connect(&"death_requested", _on_death_requested)


## 场景被释放时归还全局暂停状态。
##
## 正常退出走 `_on_exit_button_pressed`，这里只兜住非正常释放（例如外部换场景、
## 编辑器停跑）。没有这层兜底时，Main 在暂停状态下被释放会让下一个场景带着
## `paused = true` 启动，表现为整屏无响应且没有可见原因。
## 返回值：无。
func _exit_tree() -> void:
	_reset_transitions()
	_restore_pause_if_owned()


func _input(event: InputEvent) -> void:
	if not _owns_pause_state:
		return
	if not _page_transition_pending and not _active_page_motion().is_animating():
		return
	if event.is_action(PAUSE_ACTION) or event.is_action(&"open_map"):
		return
	# 子面板会在发出死亡意图前禁用按钮，因此必须在原生焦点确认之前拦住动效中的输入。
	# 暂停和地图快捷键仍可反向切换；其它按键等当前页面稳定后再交给控件。
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


## 在未处理输入阶段响应暂停开关。
##
## 用 `_unhandled_input` 而不是 `_input`：正在编辑文本或自行处理 ESC 的 UI
## 应当优先消费该事件，菜单只在没人要这个按键时才接管。
## 参数 event：尚未被其它节点消费的输入事件。
## 返回值：无。
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed(PAUSE_ACTION):
		toggle_pause_menu()
		get_viewport().set_input_as_handled()


## 切换暂停菜单的展开状态。
## 返回值：无。
func toggle_pause_menu() -> void:
	var settlement: Node = get_node_or_null("/root/SettlementManager")
	if settlement != null and bool(settlement.call("is_run_ending")):
		return
	if _is_menu_open:
		close_pause_menu()
	else:
		open_pause_menu()


## 展开菜单并暂停游戏。
##
## 重复调用是幂等的：已在展开状态时直接返回，不会重复记录暂停前状态。
## 返回值：无。
func open_pause_menu() -> void:
	var settlement: Node = get_node_or_null("/root/SettlementManager")
	if settlement != null and bool(settlement.call("is_run_ending")):
		return
	if _is_menu_open:
		return

	_is_menu_open = true
	# 游戏在菜单展开后暂停；页眉只需在打开这一刻读取本局日期。
	var clock := get_node_or_null("/root/TimeSystem")
	var day_label: Label = %DayLabel
	day_label.visible = clock != null
	if clock != null:
		var is_night := bool(clock.get("IsNight"))
		day_label.text = "第 %d 天 · %s" % [
			int(clock.get("CurrentDay")), "夜晚" if is_night else "白天"
		]
	# 先记录原状态再接管暂停，关闭时才能只归还自己造成的改变。
	var reopening: bool = _owns_pause_state
	if not _owns_pause_state:
		_was_paused_before_open = get_tree().paused
		_owns_pause_state = true
	get_tree().paused = true
	_pause_overlay.visible = true
	_page_transition_pending = false
	if not reopening:
		_show_main_menu_page()
		_dimmer.modulate.a = 0.0
	_animate_dimmer(1.0, 0.16)
	_active_page_motion().play_open()


## 收起菜单，退出动画完成后再恢复游戏。
##
## 重复调用是幂等的：未展开时直接返回。
## 返回值：无。
func close_pause_menu() -> void:
	if not _is_menu_open:
		return

	_is_menu_open = false
	_page_transition_pending = false
	_animate_dimmer(0.0, JELLY_MOTION.CLOSE_DURATION)
	_active_page_motion().play_close(_finish_menu_close)


func _finish_menu_close() -> void:
	_pause_overlay.visible = false
	_reset_transitions()
	_show_main_menu_page()
	_restore_pause_if_owned()


## 接过最后一个界面关闭时恢复游戏的责任，保留其它暂停界面的展开状态。
## 参数无；仅本菜单仍占有暂停时返回 true，否则返回 false。
func take_pause_release_ownership() -> bool:
	if not _owns_pause_state:
		return false
	_was_paused_before_open = false
	return true


func _restore_pause_if_owned() -> void:
	if not _owns_pause_state:
		return
	_owns_pause_state = false
	var tree := get_tree()
	if tree != null and not _was_paused_before_open:
		var settlement: Node = get_node_or_null("/root/SettlementManager")
		if settlement != null and bool(settlement.call("is_run_ending")):
			return
		# 关闭动画结束时，另一张界面可能刚取得暂停；交接责任才能等最后一张退场。
		for value: Variant in tree.get_nodes_in_group(PAUSE_OWNERS_GROUP):
			if not is_instance_valid(value) or value == self:
				continue
			var pause_owner: Node = value as Node
			if pause_owner.has_method(PAUSE_HANDOFF_METHOD) and bool(pause_owner.call(PAUSE_HANDOFF_METHOD)):
				return
		tree.paused = false


## 把暂停键的一次点击转发为切换请求。
## 返回值：无。
func _on_pause_button_pressed() -> void:
	toggle_pause_menu()


## 收起菜单并继续游戏。
##
## 与「再按一次暂停键」完全等价，因此直接复用 `close_pause_menu`：暂停的归还判据
## （只解除本次打开造成的暂停）只存在一处，继续游戏与关闭菜单不可能出现两套行为。
## 返回值：无。
func _on_continue_button_pressed() -> void:
	close_pause_menu()


## 从暂停主菜单进入参数设置页。
##
## 页面切换只改变浮层内容，不解除暂停。
## 返回值：无。
func _on_options_button_pressed() -> void:
	if not _is_menu_open or _page_transition_pending or _option_panel.visible:
		return
	_page_transition_pending = true
	_menu_motion.play_close(_finish_open_options)


func _finish_open_options() -> void:
	_main_menu_page.visible = false
	_option_panel.visible = true
	if _option_panel.has_method(&"refresh_from_settings"):
		_option_panel.call(&"refresh_from_settings")
	_option_motion.play_open(_finish_page_transition)


## 从参数设置页返回暂停主菜单。
## 返回值：无。
func _on_option_panel_back_requested() -> void:
	if not _is_menu_open or _page_transition_pending or not _option_panel.visible:
		return
	_page_transition_pending = true
	_option_motion.play_close(_finish_return_to_menu)


func _finish_return_to_menu() -> void:
	_show_main_menu_page()
	_menu_motion.play_open(_finish_page_transition)


func _finish_page_transition() -> void:
	_page_transition_pending = false


## 通过玩家生命组件的正常伤害协议制造死亡，复用原有死亡信号与结算去重。
##
## 参数无；仅在当前局仍可进行时处理，重复点击由参数面板禁用按钮并由结算阶段门禁拦截。
## 返回值：无。
func _on_death_requested() -> void:
	if (
		not _is_menu_open
		or _page_transition_pending
		or not _option_panel.visible
		or _option_motion.is_animating()
	):
		return
	var settlement: Node = get_node_or_null("/root/SettlementManager")
	if settlement != null and not bool(settlement.call("is_run_active")):
		return
	var current_scene: Node = get_tree().current_scene
	var player: Node = current_scene.get_node_or_null("Player") if current_scene != null else null
	var health: Node = player.get_node_or_null("Components/HealthComponent") if player != null else null
	if health == null or not health.has_method("TakeDamage"):
		push_warning("参数设置无法找到玩家生命组件，未执行死亡请求。")
		return
	var current_value: int = int(health.get("CurrentValue"))
	if current_value > 0:
		# 先收起本地浮层，但不归还暂停；生命归零后由结算接管，避免世界推进一帧。
		_is_menu_open = false
		_owns_pause_state = false
		_reset_transitions()
		_pause_overlay.visible = false
		_show_main_menu_page()
		health.call("TakeDamage", current_value, 0)


## 主动结束本局并展示结算，不赠送死亡测试奖励。
## 返回值：无。
func _on_exit_button_pressed() -> void:
	if (
		not _is_menu_open
		or _page_transition_pending
		or not _main_menu_page.visible
		or _menu_motion.is_animating()
	):
		return
	# 先把菜单状态收起，避免 Main 释放后残留「开着的菜单」这一本地状态被复用。
	_is_menu_open = false
	_owns_pause_state = false
	_reset_transitions()
	_pause_overlay.visible = false
	var settlement: Node = get_node_or_null("/root/SettlementManager")
	if settlement != null:
		settlement.call("finish_run", "abandon", "abandon", "主动结束")
		return
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _show_main_menu_page() -> void:
	if _main_menu_page != null:
		_main_menu_page.visible = true
	if _option_panel != null:
		_option_panel.visible = false


func _active_page_motion() -> JELLY_MOTION:
	return _option_motion if _option_panel.visible else _menu_motion


func _animate_dimmer(alpha: float, duration: float) -> void:
	if _dimmer_tween != null and _dimmer_tween.is_valid():
		_dimmer_tween.kill()
	_dimmer_tween = create_tween()
	_dimmer_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_dimmer_tween.set_ignore_time_scale(true)
	_dimmer_tween.tween_property(_dimmer, "modulate:a", alpha, duration)


func _reset_transitions() -> void:
	# 结算与移出场景必须取消所有延迟回调，不能在新场景里重新显示旧面板。
	_page_transition_pending = false
	if _dimmer_tween != null and _dimmer_tween.is_valid():
		_dimmer_tween.kill()
	_dimmer_tween = null
	if is_instance_valid(_menu_motion):
		_menu_motion.reset()
	if is_instance_valid(_option_motion):
		_option_motion.reset()
	if is_instance_valid(_dimmer):
		_dimmer.modulate.a = 1.0
