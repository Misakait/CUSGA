@tool
extends McpTestSuite

## 核对生产地图外观覆盖与资源点、掉落物的尺寸边界。

## 无参数；返回供编辑器筛选的测试套件名称。
func suite_name() -> String:
	return "resource_node_visuals"


## 无参数，无返回值；每类材料在所有地图中应使用一致的外观且不污染背包图标。
func test_all_production_nodes_have_consistent_appearance() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/content/content_manifest.json"))
	var appearances: Dictionary = {}
	for map: Dictionary in manifest.maps:
		var profile: Resource = load("res://" + map.profile)
		for entry: Resource in profile.get("TerrainPool"):
			var data: Resource = entry.get("TerrainData")
			var icon: Texture2D = data.get("CardIcon")
			var scale: float = float(data.get("WorldVisualScale"))
			var tint: Color = data.get("WorldTint")
			assert_true(tint != Color.WHITE, "生产资源点必须明确配置材质色：" + String(data.get("CardName")))
			assert_true(scale >= 0.88 and scale <= 1.24, "植物丛和大型资源点应在已设计的尺寸范围内。")
			var behavior: Resource = data.get("InteractionBehavior")
			var item: Resource = behavior.get("DropTable").get("Drops")[0].get("Item")
			var key: String = String(item.get("CardId"))
			var appearance: Array = [tint, scale, icon.resource_path]
			if appearances.has(key):
				assert_eq(appearance, appearances[key], "同种资源不能因房间不同而换色或变大。")
			appearances[key] = appearance
			assert_true(item.get("CardIcon") == icon, "资源点必须沿用原有物品图标，不能重新绘制。")
	assert_eq(appearances.size(), 45, "全部45类可采材料都应有外观。")


## 无参数，无返回值；掉落物应比最小资源点小且始终不阻挡角色。
func test_loot_and_node_footprints_are_distinct() -> void:
	# 棋盘可能已预加载旧场景；这里只读取磁盘上的节点尺寸，不依赖编辑器预载缓存。
	var loot: Node2D = ResourceLoader.load("res://scenes/Loot/Loot.tscn", "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var terrain: Node2D = ResourceLoader.load("res://scenes/ItemTerrian/Item.tscn", "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	track(loot)
	track(terrain)
	var loot_size: Vector2 = loot.get_node("Visuals/PlayerView").custom_minimum_size * 0.26
	var node_size: Vector2 = terrain.get_node("Visuals/PlayerView").custom_minimum_size * terrain.scale * 0.88
	assert_true(loot_size.x < node_size.x and loot_size.y < node_size.y, "掉落卡的宽高必须均小于最小资源点。")
	for card: Node2D in [loot, terrain]:
		var style: StyleBoxTexture = card.get_node("Visuals/PlayerView").get_theme_stylebox("normal")
		assert_eq(style.texture.resource_path, "res://res/content/resource_cards/resource_frame.png", "两种视图共用用户认可的圆角模板。")
		assert_eq(style.texture.get_size(), Vector2(124, 170), "模板保持已认可的原稿尺寸。")
		assert_true(card.has_node("Visuals/PlayerView/StateLabel"), "状态必须独立于图像和数量显示。")
	assert_eq(loot.get("collision_layer"), 0, "掉落物不应产生实体阻挡。")
	assert_eq(loot.get("collision_mask"), 0, "掉落物不应检测实体碰撞。")
	var hit: Vector2 = loot.get_node("Interaction/CollisionShape2D").shape.size
	assert_true(hit.is_equal_approx(Vector2(124, 170) * 0.26), "命中区域按新模板同步缩小。")
