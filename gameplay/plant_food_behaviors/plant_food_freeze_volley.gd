extends Node

## **叶绿素效果：矩形冰冻爆炸 + 延迟齐射**（第 50 轮新增；寒冰射手）。
##
## ── 业主第 50 轮的规格（原文）────────────────────────────────
##   *"当它被给予 plant food 时，它进入持续 200 厘秒的叶绿素时间。在叶绿素时间的
##   第 25 厘秒，寒冰射手会制造一场矩形的爆炸，爆炸覆盖{它所在的当格（宽和高都是
##   32 像素）}以及{它所在的那一整行的在它前面的部分（高度 32 像素，长及正前方
##   500-32 个像素的范围）}的并集（不要将其拆分成两个不同的爆炸，而是合并成一次
##   爆炸；你可以调用「行爆炸」这个「预制爆炸范围」，然后调整它的中心，使这个行爆炸
##   的最左端刚好严丝合缝地覆盖它所在的当格），且只影响与它处于同一行的敌人。
##   这次爆炸会对覆盖到的所有敌人造成 20 点 cold 伤害、持续 2 秒的 frozen 状态、
##   和持续 6 秒的 chilled 状态。此外，从叶绿素时间的第 50 厘秒起直至叶绿素时间
##   结束的这段时间内，寒冰射手会在本行匀速射出 30 颗冰豌豆（像豌豆射手的叶绿素
##   效果一样有 ±2 像素的纵向随机偏移，不足以换行）。"*
##
## ── 三件事各自落在哪 ────────────────────────────────────────
##   1. **第 25 厘秒的爆炸**：数据里是 `plant_food_effects` 的一条 spec
##      （`range = &"row"` + 20 冰霜伤害 + 冻结 2 秒 + 寒冷 6 秒），
##      本模块只负责"什么时候、以哪个中心结算它"；
##   2. **中心怎么挪**：见 `_shifted_cell_center()`。`row` 是 500×32 的预制范围，
##      把它的中心右移 `500/2 − 32/2 = 234` 像素，它的**最左端就正好落在自己
##      那一格的左边缘** —— 于是这一场爆炸覆盖的就是业主写的那两个区域的**并集**
##      （而不是两场爆炸）；
##   3. **第 50 厘秒起的齐射**：`VolleyRunner`（与豌豆射手**同一份**实现），
##      起点读 `plant_food_volley_start_cs`，颗数读 `plant_food_shot_count`，
##      偏移读 `plant_food_spread_px`（这条线上三株植物的参数写法完全一致）。
##
## ⚠ 「只影响同一行」不在本模块里判：`row` 这份预制范围的 `row_scope = same`
##   （见 `data/explosions/row.tres`），由 `core/effects.gd` 统一过滤 ——
##   于是"覆盖范围"与"波及行"仍然是**同一条数据**，不在这里抄第二遍。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const VolleyRunner = preload("res://gameplay/plant_food_behaviors/volley_runner.gd")
const Effects = preload("res://core/effects.gd")
const GameConstants = preload("res://core/game_constants.gd")

## 已经过去了多少厘秒（从叶绿素时间开始算）
var _elapsed_cs: int = 0
## 爆炸做过了没有（只做一次）
var _burst_done: bool = false
## 爆炸的结算结果（调试 / 自测用）
var burst_result: Dictionary = {}

var _runner = VolleyRunner.new()
var _plant = null


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**
func begin() -> void:
	_ensure_plant()
	_elapsed_cs = 0
	_burst_done = false
	burst_result = {}
	_runner.configure(_plant)
	_runner.begin()


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _plant == null or not is_instance_valid(_plant):
		return
	_elapsed_cs += cs
	if not _burst_done and _plant.is_alive():
		var action_cs: int = int(_plant.data.plant_food_action_cs)
		if _elapsed_cs >= action_cs:
			_burst_done = true
			_resolve_burst()
	_runner.tick(cs)


## **结算那场"行爆炸 + 当格"的并集爆炸**（业主："合并成一次爆炸"）。
func _resolve_burst() -> void:
	var specs: Array = _plant.data.plant_food_effects
	if specs.is_empty():
		return
	var offset: Vector2 = _shifted_cell_center()
	for raw in specs:
		if not (raw is Dictionary):
			continue
		var spec: Dictionary = (raw as Dictionary).duplicate()
		# 只覆盖"中心在哪"，不覆盖任何几何 / 伤害 / 状态 —— 那些仍然全在数据里。
		spec["cell_center"] = offset
		# `Plant.resolve_effects()` 会自动补齐 center_point / enemies / exclude，
		# 并走 `core/effects.gd` 的唯一结算入口（伤害数字、调试框、行过滤都在那边）。
		var results: Array = _plant.resolve_effects([spec])
		if not results.is_empty() and results[0] is Dictionary:
			burst_result = results[0]


## **这一场行爆炸的中心**（世界坐标）。
##
## ── 算式的来历（业主给的那句话的直接翻译）────────────────────
##   预制范围 `row` 是**矩形 500×32、中心在 `cell_center`**：
##       左端 = center.x − 250，右端 = center.x + 250
##   要让它**最左端刚好覆盖自己那一格的左边缘**（= 自己格中心 − 16）：
##       center.x − 250 = cell_center.x − 16
##       -> center.x = cell_center.x + 234 = cell_center.x + (500/2 − 32/2)
##
##   ⚠ 宽度**从预制范围自己读**（`Effects.resolved_range()`），不写死 500：
##     将来把 `row.tres` 改成"600 宽"时，这里自动跟着对。
##   ⚠ 植物朝左时镜像（右端对齐自己那一格的右边缘）—— 本作现有植物都朝右，
##     但"方向来自 `line_directions()`"这条约定与齐射完全一致。
func _shifted_cell_center() -> Vector2:
	var cell_center: Vector2 = _plant.cell_center()
	var specs: Array = _plant.data.plant_food_effects
	if specs.is_empty() or not (specs[0] is Dictionary):
		return cell_center
	var geometry := Effects.resolved_range(specs[0])
	var width_px := float(geometry["width_px"])
	if width_px <= 0.0:
		return cell_center
	var shift: float = width_px * 0.5 - float(GameConstants.CELL_SIZE) * 0.5
	var sign: float = 1.0
	var declared: Array = _plant.data.line_directions()
	if not declared.is_empty() and declared[0].x < 0.0:
		sign = -1.0
	return cell_center + Vector2(shift * sign, 0.0)


## 本次叶绿素效果一共发射了几颗（调试 / 自测用）
func shots_fired() -> int:
	return _runner.shots_fired


## 调试显示用
func describe() -> String:
	return "freeze_volley burst=%s fx=%d %s" % [
		str(_burst_done), int(burst_result.get("hit", 0)), _runner.describe()]
