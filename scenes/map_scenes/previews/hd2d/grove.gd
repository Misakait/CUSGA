## 单房间试玩入口。隔离局内快照、带入栏和开局选牌，保留正式采集、背包、碰撞与时间。
extends Node

const LAND = preload("res://scenes/map_scenes/previews/hd2d/terrain.gd")
var _mode := 0
var _overview := false
var _cards_visible := true
var _show_hint := true
var _hint := Label.new()


func _enter_tree() -> void:
	# 样板只由 F6 独立启动，保持写入暂停直到此进程结束，避免采集或退出时覆盖正式进度。
	SaveManager.begin_run_write_hold()
	# 子节点进入树前就移除本次实例里的持久化入口。不影响正式运行实例。
	for path in ["RuntimeState/RunSnapshot","RunStartInitializer","UI/HUDLayer/HUDRoot/SkillCardDraftScreen"]:
		var child := get_node_or_null(path)
		if child != null:
			child.free()
	$Gameplay/EncounterManager.BaseGatheringSpawnChance = 0.0
	$Exploration3D.preview_camera = true
	$PlayerChar/Camera2D.enabled = false
	$PlayerChar.global_position.x = LAND.BRIDGE.get_center().x


func _ready() -> void:
	_setup_preview_menu()
	_hint.add_theme_font_override("font",preload("res://res/font/Uranus_Pixel_11Px.ttf"))
	_hint.add_theme_font_size_override("font_size",17)
	_hint.add_theme_constant_override("outline_size",5)
	_hint.add_theme_color_override("font_outline_color", Color("112833"))
	_hint.add_theme_color_override("font_color", Color("ffe8b4"))
	_hint.position = Vector2(31,666)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI/HUDLayer/HUDRoot.add_child(_hint)
	$UI/HUDLayer/HUDRoot.move_child(_hint,0)
	_refresh_hint()


func _setup_preview_menu() -> void:
	# 样板没有正式结算流程，退出直接结束本次试玩，继续游戏仍由暂停菜单恢复。
	var menu := $UI/HUDLayer/HUDRoot/PauseMenu
	var button := menu.get_node("%ExitButton") as Button
	button.pressed.disconnect(Callable(menu, "_on_exit_button_pressed"))
	button.text = "结束试玩"
	button.get_node("../ExitEffect").text = "试玩进度不写入正式存档"
	button.pressed.connect(func() -> void: get_tree().quit())


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_V: _overview = not _overview
		KEY_N: _mode = (_mode+1)%4
		KEY_G: $Exploration3D.toggle_cards()
		KEY_C:
			_cards_visible = not _cards_visible
			for room in $MapSystem/MapInstantiator.active_instances.values():
				room.get_node("RoomContentRoot").visible = _cards_visible
		KEY_H: _show_hint = not _show_hint
		_: return
	$Exploration3D.preview_view(_mode, _overview)
	_refresh_hint()
	get_viewport().set_input_as_handled()


func _refresh_hint() -> void:
	_hint.text = "远古巨树   /   %s      WASD 移动    长按采集    V 全景    N 光照    G 新旧对比    C 显隐    H 提示" % ["随游戏时间","夕照","夜色","清晨"][_mode]


func _process(_delta: float) -> void:
	_hint.visible = _show_hint and not $UI/HUDLayer/HUDRoot/CenterOverlay/InventoryUI.visible and not $UI/HUDLayer/HUDRoot/CenterOverlay/CraftingUI.visible
