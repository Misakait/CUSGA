extends Resource
## 一个区域对应一处集市。只记录静态货单，不在共享资源上消耗次数。

## 页签使用的区域短名，由地图清单生成，默认空串，重新打开窗口时生效。
@export var region_name: String = ""
## 以斜杠结尾的地图目录，空串不解锁，修改后在下次进房时判定。
@export var region_dir: String = ""
## 唯一可开市的正式房间路径，空串禁用，修改后在下次进房时判定。
@export_file("*.tscn") var market_scene: String = ""
## 该境可采集的普通原料，默认空表不允许交易，更新配置后重新开局。
@export var materials: Array[Resource] = []
