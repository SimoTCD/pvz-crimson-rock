extends Node

## **通用"种下即对范围造成效果"行为**（路线图 D8）。
##
## ── 谁用它 ──────────────────────────────────────────────────
##   冰冻生菜：种下（或第一次 tick）就冻结周围 3x3 的僵尸（原版行为）。
##
## ── 与 `contact_trigger` 的分工（第 16 轮定稿，重要）──────────
##   这两个模块**解决的是不同的问题**，不要混用：
##
##     `area_effect`     ：**种下就生效**。生效时机不需要任何外部条件。
##     `contact_trigger`：**等到有僵尸靠近才生效**。它自己也负责"武装延迟"
##                        （未武装时不触发），因此**不需要**再配本模块。
##
##   ⚠ 第 16 轮的实测教训：土豆地雷一度同时挂了这两个模块，于是它有了**两条**
##     独立触发路径——`area_effect` 只按 `activation_delay_cs` 计时，
##     时间一到就在**没有任何僵尸**的情况下自爆了（诊断输出 `zombies=0` 时
##     范围效果已经触发）。现在土豆地雷只挂 `contact_trigger`，
##     武装延迟由那个模块负责，本模块不再参与。
##
## ── 因此本模块**不使用** `activation_delay_cs` ──────────────
##   它的语义是"种下即生效"，所以延迟恒为 0。
##   要"种下后过一会儿再炸"（例如樱桃炸弹的引信），应当用 `contact_trigger`
##   那种自带计时的方式，或者给本模块加一个**独立**的引信字段——
##   但**不要**再共用 `activation_delay_cs`，否则土豆地雷那类植物会同时被两处计时。
##
## ── 为什么通用 ──────────────────────────────────────────────
##   范围、效果类型（伤害 / 冻结 / 两者）、持续时长、是否自毁全部来自 `PlantData`，
##   本文件**不认植物 id**。将来加"樱桃炸弹"只需要一份 `.tres`：
##   `area_effect = damage`、`area_radius_cells = 1`、`area_consumes_self = true`、
##   `damage_type = fire`。
##
## ── 时序兜底（第 16 轮实测的坑）──────────────────────────────
##   `Plant.setup()` 在行为节点真正入树**之前**就返回了，因此调用方可能紧接着调
##   `plant.tick()`（无头自测正是如此），那时 `_ready()` 还没跑。所以
##   `_ensure_plant()` 每次 tick 都兜一次底。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 只触发一次
var _done: bool = false
var _plant = null


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都调一次，代价是一次 `get_parent()`，
## 换来"不依赖调用方的时序"。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## 由植物每个物理步调用一次。**第一次 tick 就生效**。
func tick(cs: int) -> void:
	_ensure_plant()
	if _done or cs <= 0:
		return
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	_done = true
	_plant.trigger_area_effect()


## 调试显示用
func describe() -> String:
	return "area_effect done=%s" % str(_done)
