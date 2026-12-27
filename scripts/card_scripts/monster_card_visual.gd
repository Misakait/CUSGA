extends Sprite2D

## 怪物卡面的独立展示组件，只根据五行选择 SVG，不持有战斗数值。

## 外框与立绘分开索引，同五行的怪物也能使用各自的像素造型。
const PORTRAIT_INDEX = preload("res://scripts/card_scripts/monster_portrait_index.gd")

## 枚举顺序与怪物数据的无、木、金、水、土、火保持一致。
const FRAMES: Dictionary = {
	0: preload("res://res/monstercard/universal_monster.svg"),
	1: preload("res://res/monstercard/wood_monster.svg"),
	2: preload("res://res/monstercard/metal_monster.svg"),
	3: preload("res://res/monstercard/water_monster.svg"),
	4: preload("res://res/monstercard/earth_monster.svg"),
	5: preload("res://res/monstercard/fire_monster.svg"),
}


## 应用真实怪物五行对应的边框和信息底板。
## 参数 element：怪物五行枚举整数，未知取值使用通用紫色版本。
## 返回值：无。
func ApplyElement(element: int) -> void:
	texture = FRAMES.get(element, FRAMES[0]) as Texture2D


## 刷新当前实例的立绘。参数 data 为怪物资源，可为空；返回值为无。
## 只改子精灵的帧号，避免改写共享纹理后同场所有怪物一起换脸。
func apply_portrait(data: Resource) -> void:
	$Portrait.frame = PORTRAIT_INDEX.frame_for(data)
