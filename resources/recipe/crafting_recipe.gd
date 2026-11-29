extends Resource

## 描述一张完整的合成配方图纸。
##
## Inputs 刻意使用通用 Resource 数组，避免在 C# 程序集刷新前绑定到某一种语言
## 的全局类型；每个条目仍需符合 crafting_ingredient.gd 的 RequiredItem/Amount 协议。

## 配方在 UI 中显示的名称。
@export var RecipeName: String = ""

## 单次合成所需的材料条目，顺序与原资源保持一致。
@export var Inputs: Array[Resource] = []

## 合成产出的物品资源，可继续接收旧 C# ItemData。
@export var OutputItem: Resource

## 单次合成产出数量，沿用旧 C# 默认值 1。
@export_range(1, 2147483647, 1, "or_greater") var OutputAmount: int = 1

## 所需制作设施标识；空值表示可以徒手制作。
@export var RequiredStation: StringName = &""
## 配方分类，供制作界面检索；不改变材料和产物身份。
@export var Category: String = "其他"
## 完成一次配方消耗的局外游戏时间；默认零保留旧配方语义。
@export_range(0, 1000) var ActionCost: int = 0
