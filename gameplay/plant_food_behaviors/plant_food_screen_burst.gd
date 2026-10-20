extends Node

## **叶绿素效果：叶绿素时间结束时炸一次全屏**（第 56 轮新增；冰冻生菜）。
##
## ── 业主第 56 轮的规格（原文）───────────────────────────────
##   *"当它被给予 plant food 时，它进入持续 50 厘秒的叶绿素时间。在叶绿素时间结束的
##   那一刻，它引发一场全屏爆炸，该爆炸对全屏敌人造成 20 点 cold 伤害，
##   4 秒 frozen 状态，8 秒 chilled 状态。"*
##
## ── 与其它效果最不同的一点：**触发时刻是"叶绿素时间结束"** ──────
##   其它效果都是"在第 N 厘秒"（`plant_food_action_cs`）；这一条是"**结束的那一刻**"。
##   它的实现方式值得写清楚，因为**叶绿素时间结束时本模块已经不会被推进了**：
##
##   `Plant.tick()` 的顺序是"先推进效果模块 -> 再推进状态表"（见 `plant.gd`），
##   因此**叶绿素时间那 50 厘秒中的最后一步，本模块仍然会被推进**，
##   此时"已经过去"刚好等于 `plant_food_duration_cs`。判据就是这一句：
##
##       已经过去 >= 叶绿素总时长  ->  那一刻到了
##
##   于是它既不需要"多等一步"，也不会早一厘秒触发；
##   若反过来把顺序写成"先推进状态"，那一步本模块就已经不被调用，爆炸会永远丢一次。
##
## ── 全屏范围 ────────────────────────────────────────────────
##   数据里那条爆炸写 `range = &"screen"`（`data/explosions/screen.tres`：
##   形状 `screen` = 固定覆盖整个虚拟画布 480×270、`row_scope = any`），
##   因此**不需要任何中心计算** —— 全屏与"这一株站在哪"无关。
##   中心仍由 `Plant.resolve_effects()` 正常填上（那份代码会短路掉它，见
##   `core/effects.gd` 的 `footprint_rect()`）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 已经过去了多少厘秒（从叶绿素时间开始算）
var _elapsed_cs: int = 0
## 那场全屏爆炸做过了没有（只做一次）
var _burst_done: bool = false
## 爆炸的结算结果（调试 / 自测用；含 `hit` = 波及了多少只敌人）
var burst_result: Dictionary = {}

var _plant = null


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**（本效果没有"开始那一刻"要做的事）
func begin() -> void:
	_ensure_plant()
	_elapsed_cs = 0
	_burst_done = false
	burst_result = {}


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _burst_done or _plant == null or not is_instance_valid(_plant):
		return
	_elapsed_cs += cs
	# "叶绿素时间结束的那一刻"—— 见文件头关于推进顺序的那段说明。
	if _elapsed_cs < maxi(1, int(_plant.data.plant_food_duration_cs)):
		return
	_burst_done = true
	_resolve_burst()


## **结算那场全屏爆炸**（一次 `resolve_effects()` 就够：范围与状态全在数据里）。
func _resolve_burst() -> void:
	var specs: Array = _plant.data.plant_food_effects
	if specs.is_empty():
		return
	var results: Array = _plant.resolve_effects(specs)
	if not results.is_empty() and results[0] is Dictionary:
		burst_result = results[0]


## 波及了多少只敌人（调试 / 自测用）
func hit_count() -> int:
	return int(burst_result.get("hit", 0))


## 那场全屏爆炸**做过了没有**（调试 / 自测用）。
##
## 之所以给一个公开入口而不是让调用方读私有字段：`_burst_done` 是"只做一次"
## 的内部闸门，而"这一刻到了没有"恰恰是业主那条规格（"在叶绿素时间结束的那一刻"）
## 需要被外部核对的那件事。
func has_burst() -> bool:
	return _burst_done


## 调试显示用
func describe() -> String:
	return "screen_burst done=%s hit=%d" % [str(_burst_done), hit_count()]