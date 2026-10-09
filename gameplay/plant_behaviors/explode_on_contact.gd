extends Node

## **通用"有敌人进入爆炸范围就出手"行为**（土豆地雷 / 冰冻生菜）。
##
## ── 它做的事很少，这是有意的 ────────────────────────────────
##   本模块只回答一个问题："**现在算不算被触发了**？"
##   触发之后发生什么（前摇、自爆、亡语炸开）由植物自己与数据决定 ——
##   于是"被敌人靠近触发"与"被啃死触发"共用同一条后续流程
##   （植物的 `request_pre_cast()`），不会出现两套略有差异的自爆逻辑。
##
## ── 判据用的是**爆炸的几何范围**（第 17 轮重做）──────────────
##   业主给了爆炸的正式定义：瞬发、圆形（半径）或矩形（宽 × 高）、要指定中心。
##   因此本模块直接拿**亡语里那场爆炸的范围**去判定"敌人是否进入爆炸范围"：
##   土豆地雷是 48×32 的矩形（以所在格中心为中心），敌人踩进来就算触发。
##
##   ⚠ 第 16 轮用的是"同行前方 N 格的格子近似"，它曾经因为语义歧义让土豆地雷
##     完全失效（见 16.15 ④）。现在既然有了正式的范围定义，近似没有必要，
##     而且"触发范围 == 伤害范围"这件事本身就更符合直觉
##     （玩家看到的东西与判定完全一致）。
##
##   `PlantData.contact_cells` 仅作为**兜底**保留：当植物还没有配置爆炸效应时
##   （数据尚未写全），用"同行前方 N 格内有敌人"也能让它工作，不至于完全无效。
##
## ── 准备（武装）────────────────────────────────────────────
##   土豆地雷必须先"准备好"（`activation_delay_cs` = 15 秒）才会被触发。
##   未准备好的地雷**照常有生命值、照常会被啃死**（3.1），
##   而死时亡语照样会炸 —— 这是业主明确的"亡语对任何死因都生效"。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Effects = preload("res://core/effects.gd")

## 已经被触发过（避免同一个植物重复启动前摇）
var _triggered: bool = false
var _plant = null


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都兜一次底，理由见 `line_attack.gd` 的同名函数。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## 由植物每个物理步调用一次
func tick(cs: int) -> void:
	_ensure_plant()
	if _triggered or cs <= 0:
		return
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	# 还没准备好 -> 不触发（但可以被啃死，那时亡语照炸）
	if not _plant.armed:
		return
	if not has_enemy_in_range():
		return
	_triggered = true
	# 出手：启动前摇（前摇结束会自爆 -> 亡语炸开）
	_plant.request_pre_cast()


## 有没有敌人落在"爆炸范围"里。
##
## 有配置爆炸效应时用**爆炸自身的几何范围**；没有配置时退回格子近似。
func has_enemy_in_range() -> bool:
	if _plant == null or not is_instance_valid(_plant):
		return false
	var enemies: Array = _plant.find_zombie_manager().zombies() \
		if _plant.find_zombie_manager() != null else []
	if enemies.is_empty():
		return false
	if _plant.data != null and _plant.data.has_on_death_effects():
		return _any_enemy_in_effect_area(enemies)
	return _any_enemy_in_contact_cells(enemies)


## 用**亡语里第一场爆炸的范围**判定。
##
## 只看第一场：业主当前的设计里"触发范围"与"伤害范围"是同一个，
## 而一只植物有多场爆炸时"用哪一场判定触发"没有明确规则。
## ⚠ 已登记为待确认（见设计文档）：多场爆炸时应当用**并集**还是**第一场**。
##
## **判定方式与伤害结算完全一致**（同样用 `contact_by_overlap`）：
## 否则会出现"引爆了但没打到"或"打到了但没引爆"这种玩家看得出来的不一致。
func _any_enemy_in_effect_area(enemies: Array) -> bool:
	var spec: Dictionary = _plant.data.on_death_effects[0]
	var shape: int = int(spec.get("shape", Effects.Shape.RECTANGLE))
	var center_kind: int = int(spec.get("center", Effects.Center.CELL))
	var width_px := float(spec.get("width_px", 0.0))
	var height_px := float(spec.get("height_px", 0.0))
	var radius_px := float(spec.get("radius_px", 0.0))
	var by_overlap := bool(spec.get("contact_by_overlap", true))
	var center_point: Vector2 = _plant.position
	var cell_center: Vector2 = _plant.position
	var grid_host = _plant.find_grid_host()
	if grid_host != null:
		cell_center = grid_host.grid.cell_center(_plant.cell.x, _plant.cell.y)
	var rect := Effects.footprint_rect(shape, center_kind, center_point, cell_center,
		width_px, height_px)
	var origin := cell_center if center_kind == Effects.Center.CELL else center_point
	return not Effects.select_targets(
		shape, rect, origin, radius_px, enemies, by_overlap).is_empty()


## 兜底判据：同行、前方 `contact_cells` 格内有敌人。
func _any_enemy_in_contact_cells(enemies: Array) -> bool:
	var reach: int = maxi(0, _plant.data.contact_cells)
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy):
			continue
		if not enemy.has_method("is_alive") or not enemy.is_alive():
			continue
		if enemy.row != _plant.cell.y:
			continue
		var enemy_cell: Vector2i = _plant.zombie_cell(enemy)
		if enemy_cell.x < 0:
			continue
		var distance: int = enemy_cell.x - _plant.cell.x
		if distance >= 0 and distance <= reach:
			return true
	return false


## 调试显示用
func describe() -> String:
	return "explode_on_contact triggered=%s" % str(_triggered)
