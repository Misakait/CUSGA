extends CharacterBody2D

## 地形卡视图；地形状态由房间仓库拥有，掉落物由独立 Loot 视图承载。
signal Clicked(card: Node2D)
signal Pressed(card: Node2D)
signal Released(card: Node2D)
signal HoverStarted(card: Node2D)
signal HoverEnded(card: Node2D)

const TEMPLATE_TINT: Shader = preload("res://resources/interaction/card_template_tint.gdshader")
const CARD_STYLE = preload("res://scripts/item_scripts/resource_card_style.gd")

## 采集抖动与进入一次回弹的参数资产；不播放常驻呼吸，不改写共享参数。
@export var MotionConfig: Resource = preload("res://resources/interaction/item_motion_config.tres")
## 地形实体使用的物理层；默认第 6 层，与玩家的碰撞掩码一致。
@export_flags_2d_physics var TerrainCollisionLayer: int = 32
## 地形卡视觉与鼠标命中基础倍率；不缩放实体阻挡形状。
@export_range(0.25, 5.0, 0.05) var TerrainVisualScale: float = 1.0

var RoomPosition: Vector2i = Vector2i.ZERO
## 地形卡不使用掉落 ID，但保留字段让 BoardController 复用移除协议时无需分支。
var LootId: int = -1
var _terrain_instance: RefCounted = null
var _card_data: Resource = null
var _interaction_disabled: bool = false
var _hovered: bool = false
var _base_visual_scale: Vector2 = Vector2.ONE
var _resource_tint: Color = Color("83b86d")
var _icon_base_scale: Vector2 = Vector2.ONE
var _template_material: ShaderMaterial = null
## 长按破坏期间的整卡抖动；在 _ready 中按动作参数构造，节点未就绪时保持为空。
var _shake: DestroyShake = null

@onready var _visuals: Sprite2D = $Visuals
@onready var _button: Button = $Visuals/PlayerView
@onready var _label: Label = $Visuals/PlayerView/Label
@onready var _icon: Sprite2D = $Visuals/PlayerView/Icon
@onready var _status: Label = $Visuals/PlayerView/Amount
@onready var _state_label: Label = $Visuals/PlayerView/StateLabel
## 不参与抖动的进度锚点；长按圆环锚定它而不是 _icon，否则整张卡牌一抖圆环就会跟着抖。
## 它挂在根节点下而不是 Visuals 子树里，因为被抖动的正是 Visuals。
@onready var _progress_anchor: Marker2D = $ProgressAnchor
@onready var _collision: CollisionShape2D = $Collision
@onready var _interaction: Area2D = $Interaction
@onready var _animation_player: AnimationPlayer = $AnimationPlayer
@onready var _marker_controller: Node = $MarkerController


## 连接唯一的鼠标输入入口，关闭常驻动画并初始化采集反馈。
## @return 无返回值。
func _ready() -> void:
	_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 圆角模板与文字分离，每张卡使用独立材质，耗尽时不会污染其他资源点。
	_template_material = ShaderMaterial.new()
	_template_material.shader = TEMPLATE_TINT
	_button.material = _template_material
	_interaction.input_pickable = true
	_interaction.collision_layer = 1
	_interaction.collision_mask = 0
	_interaction.input_event.connect(_on_interaction_input)
	_interaction.mouse_entered.connect(_on_mouse_entered)
	_interaction.mouse_exited.connect(_on_mouse_exited)
	_configure_motion()
	# 抖整张卡牌：抖 Visuals 让卡框、卡名与卡内图标一起动，而不是只抖卡里的物品图标。
	# 抖动参数走与 Idle/Hover 相同的动作参数资产；资产缺失时由组件自带兜底值接管。
	_shake = DestroyShake.new(
		_visuals,
		_motion_float("DestroyShakeAmplitude", DestroyShake.DEFAULT_AMPLITUDE),
		_motion_float("DestroyShakeStepSeconds", DestroyShake.DEFAULT_STEP_SECONDS)
	)
	_shake.SyncAnchor(_icon, _progress_anchor)
	_update_pickable()


## 退出时终止抖动，避免 Tween 与贴图偏移残留到下一次复用。
## @return 无返回值。
func _exit_tree() -> void:
	_on_mouse_exited()
	if _shake != null:
		_shake.Stop()


## 按房间坐标登记掉落身份；地形的实例 ID 由局部网格坐标决定。
## @param room 地图房间坐标。
## @param loot_id 掉落 ID；地形传入 -1。
## @return 无返回值。
func SetRoomIdentity(room: Vector2i, loot_id: int = -1) -> void:
	RoomPosition = room
	LootId = loot_id
	if _marker_controller != null and _marker_controller.has_method(&"set_room_identity"):
		_marker_controller.call(&"set_room_identity", room)


## 绑定地形状态，启用按配置设定的物理阻挡。
## @param terrain_instance 带 TerrainData 的地形实例。
## @return 无返回值。
func InitializeTerrain(terrain_instance: RefCounted) -> void:
	if terrain_instance == null:
		push_error("Item.InitializeTerrain 需要地形实例。")
		return
	var data: Resource = terrain_instance.get("TerrainData") as Resource
	if data == null:
		push_error("Item.InitializeTerrain 缺少 TerrainData。")
		return
	_terrain_instance = terrain_instance
	_card_data = data
	_collision.set_deferred("disabled", false)
	collision_layer = TerrainCollisionLayer
	collision_mask = 0
	RefreshView()


## 返回地形状态；掉落物返回 null。
## @return 当前地形实例或 null。
func GetTerrainInstanceOrNull() -> RefCounted:
	return _terrain_instance


## 返回掉落堆叠；地形卡返回 null。
## @return 当前掉落堆叠或 null。
func GetLootStackOrNull() -> RefCounted:
	return null


## 返回显示配置。
## @return 当前卡牌资源或 null。
func GetCardData() -> Resource:
	return _card_data


## 返回卡牌显示名。
## @return 资源中的 CardName；无资源时为空字符串。
func GetCardDisplayName() -> String:
	return String(_card_data.get("CardName")) if _card_data != null else ""


## 判断是否为地形卡。
## @return 绑定地形实例时为 true。
func IsTerrainCard() -> bool:
	return _terrain_instance != null


## 判断是否为掉落卡。
## @return 绑定掉落堆叠时为 true。
func IsLootCard() -> bool:
	return false


## 提供长按进度条的稳定锚点。
## @return 不参与破坏抖动的 ProgressAnchor 节点；其屏幕位置等于图标静止时的右下角。
func GetProgressAnchor() -> Node:
	return _progress_anchor


## 按绑定资源刷新外观，不改写碰撞或房间位置。
## @return 无返回值。
func RefreshView() -> void:
	if _card_data == null or not is_node_ready():
		return
	CARD_STYLE.SetName(_label, String(_card_data.get("CardName")))
	_icon.texture = _card_data.get("CardIcon") as Texture2D
	# 不同物品图标原图大小不同；固定图标占用范围，避免大纹理盖住名称与状态。
	if _icon.texture != null:
		_icon_base_scale = Vector2.ONE * (52.0 / maxf(_icon.texture.get_width(), _icon.texture.get_height()))
	var configured_scale: Variant = _card_data.get("WorldVisualScale")
	var resource_scale: float = float(configured_scale) if configured_scale is float else 1.0
	_base_visual_scale = Vector2.ONE * TerrainVisualScale * clampf(resource_scale, 0.8, 1.4)
	_interaction.scale = _base_visual_scale
	_resource_tint = CARD_STYLE.BrightTint(_resolve_resource_tint())
	_configure_motion()
	_apply_state_appearance()
	# 锚点位置由图标纹理尺寸推导，纹理变化后必须重算，否则圆环会停在旧图标的右下角。
	if _shake != null:
		_shake.SyncAnchor(_icon, _progress_anchor)
	_visuals.visible = true
	_visuals.scale = _base_visual_scale * (0.72 if _interaction_disabled else 1.0)
	_animation_player.stop()
	_visuals.modulate = Color.WHITE
	_update_status()


## 禁用或恢复采集；冷却中的地形仍保留实体碰撞和详情悬停。
## @param disabled 是否禁止采集按下与点击。
## @return 无返回值。
func SetInteractionDisabled(disabled: bool) -> void:
	var changed: bool = disabled != _interaction_disabled
	_interaction_disabled = disabled
	_update_pickable()
	if not is_node_ready() or _card_data == null:
		return
	if changed:
		# 恢复态仍可悬停查看详情，只禁用采集，不把鼠标检测一同关闭。
		_animation_player.stop()
		_visuals.modulate = Color.WHITE
		_visuals.scale = _base_visual_scale * (0.72 if disabled else 1.0)
		_apply_state_appearance()
		if disabled:
			SetDestroying(false)
	_update_status()


func _resolve_resource_tint() -> Color:
	var configured: Variant = _card_data.get("WorldTint")
	if configured is Color and configured != Color.WHITE:
		return configured
	var behavior: Resource = _card_data.get("InteractionBehavior") as Resource
	if behavior is GatheringInteraction or behavior is ReusableGatheringInteraction:
		match String(behavior.get("GatheringTag")):
			"stone", "earth", "ore": return Color("b6a18b")
			"fishing", "water": return Color("63c6de")
			"wood": return Color("b69262")
	return Color("83b86d")


func _apply_state_appearance() -> void:
	_template_material.set_shader_parameter("template_tint", _resource_tint)
	_template_material.set_shader_parameter("restoring", _interaction_disabled)
	_icon.scale = _icon_base_scale * (0.65 if _interaction_disabled else 1.0)
	_icon.self_modulate = Color(0.36, 0.39, 0.37) if _interaction_disabled else Color.WHITE
	_label.add_theme_color_override("font_color", Color("fffbe3"))
	_status.add_theme_color_override("font_color", Color("fffbe3"))
	_visuals.self_modulate = Color.WHITE


func _update_status() -> void:
	if _terrain_instance == null:
		return
	var behavior: Resource = _card_data.get("InteractionBehavior") as Resource
	if behavior is ReusableGatheringInteraction:
		if _interaction_disabled:
			var time: Node = get_node_or_null("/root/TimeSystem")
			var now: int = int(time.get("TotalTimePassed")) if time != null else 0
			var remaining: int = maxi(0, int(_terrain_instance.get("RefreshReadyTotalTime")) - now)
			_state_label.text = "恢复中"
			_status.text = str(remaining)
		else:
			var count: int = int(_terrain_instance.get("RemainingGatheringCount"))
			var maximum: int = int(behavior.get("MaxHarvestCount"))
			_state_label.text = "可采集"
			_status.text = "%d/%d" % [maximum if count < 0 else count, maximum]
		_status.visible = true
	else:
		_status.visible = false
		_state_label.text = "不可用" if _interaction_disabled else "可采集" if behavior is GatheringInteraction else "可交互"


## 切换「正在被长按破坏」的抖动表现；重复调用同一状态不产生额外影响。
##
## 抖的是整张卡牌（`Visuals` 及其子节点）的本地 position，卡框、卡名与卡内图标一起动；
## 不改变根节点位置、旋转、碰撞形状与鼠标命中区域，因此挂在根节点下、位于被抖子树之外的
## 进度锚点在抖动期间保持逐帧静止。
##
## @param destroying 是否正在被破坏。
## @return 无返回值。
func SetDestroying(destroying: bool) -> void:
	if _shake == null:
		return
	if destroying:
		_shake.Start()
	else:
		_shake.Stop()


## 保留棋盘卡旧高亮入口，进入时播放一次弹跳并转发详情悬停。
## @param highlighted 是否高亮。
## @return 无返回值。
func SetHighlighted(highlighted: bool) -> void:
	if highlighted:
		_on_mouse_entered()
	else:
		_on_mouse_exited()


## 接收地形卡的左键输入并转发为稳定的控制器信号。
## @param viewport 当前视口。
## @param event 鼠标事件。
## @param _shape_index 命中的碰撞形状索引。
## @return 无返回值。
func _on_interaction_input(viewport: Viewport, event: InputEvent, _shape_index: int) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if _interaction_disabled:
		return
	if button.pressed:
		Pressed.emit(self)
		if not _interaction_disabled:
			Clicked.emit(self)
	else:
		Released.emit(self)
	viewport.set_input_as_handled()


func _on_mouse_entered() -> void:
	if _hovered:
		return
	_hovered = true
	CARD_STYLE.PlayHoverBounce(_animation_player, _base_visual_scale * (0.72 if _interaction_disabled else 1.0), MotionConfig)
	HoverStarted.emit(self)


func _on_mouse_exited() -> void:
	if not _hovered:
		return
	_hovered = false
	_animation_player.stop()
	_visuals.scale = _base_visual_scale * (0.72 if _interaction_disabled else 1.0)
	HoverEnded.emit(self)


func _update_pickable() -> void:
	if is_node_ready():
		_interaction.input_pickable = true


func _motion_float(field: StringName, fallback: float) -> float:
	if MotionConfig == null:
		return fallback
	var value: Variant = MotionConfig.get(field)
	return float(value) if value is float or value is int else fallback


func _configure_motion() -> void:
	# 不启动Idle；悬停进入时由公共排版脚本播放一次Hover，结束后精确复位。
	_animation_player.stop()
	_animation_player.active = false
	_visuals.modulate = Color.WHITE
