extends Node

## **叶绿素效果：回满血 + 一场偏心爆炸（范围内全体糊黄油）**（第 56 轮新增；黄油毛茛）。
##
## ── 业主第 56 轮的规格（原文）───────────────────────────────
##   *"当它被给予 plant food 时，它进入持续 75 厘秒的叶绿素时间。在叶绿素时间开始的
##   那一刻，将它自己的生命值恢复至满。在叶绿素时间的第 50 厘秒，它制造一场爆炸，
##   爆炸的中心在它所在的格子的右侧第二个格子的正中心（也就是它所在格子的正中心的
##   右侧 64 像素处），如果超出战斗区域则改为在同一行的最右侧的格子的正中心。
##   爆炸的范围是樱桃炸弹型，所有处于爆炸范围内的敌人都直接被一块黄油击中面部
##   （如同黄油毛茛被啃食时的反击一样）。"*
##
## ── 三件事各自落在哪 ────────────────────────────────────────
##   1. **回满血**：`Plant.heal_to_full()`（与坚果墙 / 高坚果的护甲效果共用同一个入口）。
##   2. **爆炸的中心**：见 `_burst_center()`。它是"自己所在格中心 + 2 格"，
##      越出草坪时**夹到同一行的最右格**（业主的兜底条款）。
##   3. **范围内的敌人糊黄油**：`Effects.resolve_explosion()` 先按爆炸范围把
##      目标筛出来（**唯一**的范围判定实现），再对每一个目标调
##      `Effects.resolve_direct_hit()` —— 那正是"被啃反击"走的那条路
##      （业主：*"如同黄油毛茛被啃食时的反击一样"*）。
##
## ⚠ **"范围"与"效果"分成两步**而不是把它写成一颗"爆炸子弹"：
##   爆炸在这里**只负责圈出谁被波及**（业主写的是"所有处于爆炸范围内的敌人"，
##   爆炸本身不额外造成伤害），真正打出去的是**黄油**（50 钝击 + 黄油糊脸）。
##   因此数据里的爆炸 spec 写 `damage: 0`；伤害与状态全部来自 `plant_food_bullet`。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Effects = preload("res://core/effects.gd")
const GameConstants = preload("res://core/game_constants.gd")

## **爆炸中心在自己右边几格**（缺省 2）。
##
## ⚠ **它是常量而不是数据字段**：业主只给了黄油毛茛这一条规格，
##   而"偏心爆炸"在本工程里没有第二种用法。把一个只服务单一植物的数值
##   提升成 `@export` 只会让人以为"每株植物都能配"，因此留在代码里。
##   它与"右侧 64 像素"是同一件事（2 × `CELL_SIZE` = 64），见 `_burst_center()`。
const BURST_OFFSET_CELLS := 2

## 已经过去了多少厘秒（从叶绿素时间开始算）
var _elapsed_cs: int = 0
## 那场爆炸做过了没有（只做一次）
var _burst_done: bool = false
## 本次糊了几只敌人（调试 / 自测用）
var buttered_count: int = 0
## 上一场爆炸的结算结果（调试 / 自测用；含 `targets` 与 `hit`）
var burst_result: Dictionary = {}

var _plant = null


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**
## （业主：*"在叶绿素时间开始的那一刻，将它自己的生命值恢复至满。"*）
func begin() -> void:
	_ensure_plant()
	_elapsed_cs = 0
	_burst_done = false
	buttered_count = 0
	burst_result = {}
	if _plant != null and is_instance_valid(_plant) \
			and _plant.has_method("heal_to_full"):
		_plant.heal_to_full()


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _burst_done or _plant == null or not is_instance_valid(_plant):
		return
	if not _plant.is_alive():
		return
	_elapsed_cs += cs
	if _elapsed_cs < int(_plant.data.plant_food_action_cs):
		return
	_burst_done = true
	_resolve_burst()


## **结算那场爆炸，并把范围内的敌人全部糊上黄油**。
func _resolve_burst() -> void:
	var specs: Array = _plant.data.plant_food_effects
	if specs.is_empty():
		return
	var offset: Vector2 = _burst_center()
	for raw in specs:
		if not (raw is Dictionary):
			continue
		var spec: Dictionary = (raw as Dictionary).duplicate()
		# 只覆盖"中心在哪"，不覆盖任何几何 / 伤害 / 状态 —— 那些仍然全在数据里。
		spec["cell_center"] = offset
		var results: Array = _plant.resolve_effects([spec])
		if results.is_empty() or not (results[0] is Dictionary):
			continue
		burst_result = results[0]
		_smear_butter(burst_result.get("targets", []))


## **把范围内的每一个敌人直接糊上一块黄油**（业主：*"所有处于爆炸范围内的敌人
## 都直接被一块黄油击中面部（如同黄油毛茛被啃食时的反击一样）"*）。
##
## ⚠ 用的是 `Effects.resolve_direct_hit()` —— 与"被啃反击"
##   （`gameplay/plant_behaviors/counter_on_bite.gd`）**同一个入口**，
##   因此黄油的伤害 / 绕过非全身防具 / 黄油糊脸状态在这一刻与被啃时逐字相同。
func _smear_butter(targets: Array) -> void:
	var bullet = _plant.data.plant_food_bullet
	if bullet == null:
		return
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not target.is_alive():
			continue
		Effects.resolve_direct_hit(target, bullet)
		buttered_count += 1


## **那场爆炸的中心（世界坐标）**。
##
## ## 算式（业主那句话的直接翻译）
##   *"它所在的格子的右侧第二个格子的正中心（也就是它所在格子的正中心的右侧 64
##   像素处），如果超出战斗区域则改为在同一行的最右侧的格子的正中心。"*
##
##   两格 = 2 × 32 = **64 像素**（`GameConstants.CELL_SIZE`），因此
##   **"第二个格子"与"右侧 64 像素"是同一件事** —— 用**格**表达而不是写死 64，
##   是因为这样"越界时夹到最右格"可以直接用格号比较，不必再换算回像素。
##
##   夹取用的是**网格自己的列数**（`grid.cols`，来自关卡数据），
##   因此将来换一张 6 行 / 12 列的草坪时不需要改这里。
func _burst_center() -> Vector2:
	var cell_center: Vector2 = _plant.cell_center()
	var grid_host = _plant.find_grid_host()
	if grid_host == null or grid_host.grid == null:
		# 无头单测里的替身植物没有网格：退回"自己所在格中心 + 2 格"。
		return cell_center + Vector2(
			float(BURST_OFFSET_CELLS) * float(GameConstants.CELL_SIZE), 0.0)
	var grid = grid_host.grid
	var right_col: int = mini(_plant.cell.x + BURST_OFFSET_CELLS, grid.cols - 1)
	right_col = maxi(0, right_col)
	return grid.cell_center(right_col, _plant.cell.y)


## 调试显示用
func describe() -> String:
	return "butter_burst done=%s hit=%d buttered=%d" % [
		str(_burst_done), int(burst_result.get("hit", 0)), buttered_count]