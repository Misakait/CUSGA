extends Node

## 在独立游戏进程运行内容套件，避免编辑器 preload 缓存掩盖依赖变动。

## 无参数，无返回值；打印每项结果并留在场景，供 MCP 读取日志后停止游戏。
func _ready() -> void:
	call_deferred("_run_suite")

func _run_suite() -> void:
	await get_tree().process_frame
	var suite: RefCounted = load("res://tests/godot/test_five_biome_content.gd").new()
	var passed: int = 0
	var failed: int = 0
	for method: Dictionary in suite.get_method_list():
		var method_name: String = method.name
		if not method_name.begins_with("test_"):
			continue
		suite.call("_reset")
		suite.call(method_name)
		if bool(suite.get("_failed")):
			failed += 1
			push_error("内容测试失败：%s：%s" % [method_name, suite.get("_message")])
		else:
			passed += 1
			print("内容测试通过：%s（%d项断言）" % [method_name, suite.get("_assertion_count")])
		suite.call("_free_tracked")
	print("FIVE_BIOME_RESULT passed=%d failed=%d" % [passed, failed])
