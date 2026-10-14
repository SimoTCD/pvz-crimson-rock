extends Node

## **种下即点燃引信**（第 34 轮新增；樱桃炸弹是第一个用户）。
##
## ── 业主第 34 轮的规格（原文）────────────────────────────────
##   *"樱桃炸弹的行为是：在被种植后，立即进入无敌状态和无法被铲除状态……
##   并触发引信，在 0.5 秒前摇后消灭自己（和土豆地雷一样，期间会渐变为黄色，
##   提示即将自爆）。"*
##
## ── 本模块只做一件事：把"该出手了"喊出来 ────────────────────
##   它调 `Plant.request_pre_cast()`，于是"无敌 -> 前摇 -> 自爆 -> 亡语炸开"
##   整条路与土豆地雷**完全共用**（`gameplay/plant_behaviors/pre_cast.gd` 负责计时，
##   `Plant.on_pre_cast_finished()` 负责杀死自身，亡语负责炸）。
##   本文件里**没有一行**和"爆炸"有关 —— 那正是"触发条件"与"触发后做什么"
##   分开写的好处（业主对土豆地雷与冰冻生菜的原始要求）。
##
## ── "立即"到底是哪一刻 ──────────────────────────────────────
##   严格说是**这一株被推进的第一步**（种植管理器每厘秒遍历一次场上植物），
##   也就是种下之后 1 厘秒（10 毫秒）以内 —— 玩家看到的就是"种下即开始闪黄"。
##
##   ⚠ 为什么不在 `Plant.setup()` 里当场触发：那时它**还没进场景树**
##     （`setup()` 在 `add_child()` 之前，见 `gameplay/battle/planting.gd`），
##     而前摇结束会去查网格管理器算爆炸中心（`Plant.resolve_effects()`）。
##     晚一厘秒换来的是"爆炸几何一定是齐的"。
##
## ── 与 `explode_on_contact` 的区别 ──────────────────────────
##   区别只在**触发条件**：那个等"敌人进入爆炸范围"，这个不认识敌人。
##   樱桃炸弹用的是这个（业主："在被种植后，立即……触发引信"）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。
##
## ⚠ 本脚本**没有 preload 任何东西**：它只要求父节点（植物）提供
##   `is_alive()` 与 `request_pre_cast()` 两个方法，与 `explode_on_contact.gd`
##   对植物的依赖程度完全一致。

## 已经喊过一次了（避免每厘秒都喊）
var _triggered: bool = false
var _plant = null


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都兜一次底，理由见 `projectile_attack.gd` 的同名函数。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## 由植物每个物理步调用一次
func tick(cs: int) -> void:
	_ensure_plant()
	if _triggered or cs <= 0:
		return
	if _plant == null or not is_instance_valid(_plant):
		return
	if not _plant.is_alive():
		return
	_triggered = true
	# 出手：启动前摇（无敌与"无法被铲除"都由 `Plant.request_pre_cast()` 按数据挂上，
	# 前摇结束自爆 -> 亡语炸开）
	_plant.request_pre_cast()


## 调试显示用
func describe() -> String:
	return "fuse_on_plant fired=%s" % str(_triggered)
