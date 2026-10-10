extends Node

## **通用"有敌人进入爆炸范围就出手"行为**（土豆地雷 / 冰冻生菜）。
##
## ── 它做的事很少，这是有意的 ────────────────────────────────
##   本模块只回答一个问题："**现在算不算被触发了**？"
##   触发之后发生什么（前摇、自爆、亡语炸开）由植物自己与数据决定 ——
##   于是"被敌人靠近触发"与"被啃死触发"共用同一条后续流程
##   （植物的 `request_pre_cast()`），不会出现两套略有差异的自爆逻辑。
##
## ── 判据用的是**爆炸的覆盖范围**（第 17 轮重做，第 18 轮归位）──
##   业主给了爆炸的正式定义：瞬发、圆形（半径）或矩形（宽 × 高）、要指定中心。
##   因此本模块直接拿**那场爆炸的覆盖范围**去判定"敌人是否进入爆炸范围"。
##
##   ⚠ 第 16 轮用的是"同行前方 N 格的格子近似"，它曾经因为语义歧义让土豆地雷
##     完全失效（见 16.15 ④）。
##   ⚠ 第 18 轮业主进一步裁定：**触发范围由"可以产生爆炸的效应本身"决定**，
##     "触发范围 == 爆炸覆盖范围"只是土豆地雷 / 冰冻生菜这两个特例；
##     多场爆炸时按**并集**判定，且可以被覆写。
##     那些规则现在都住在 `Plant.is_enemy_in_effect_range()` ——
##     本模块只负责"问植物一句，然后启动前摇"，几何一行都不重复实现。
##
##   `PlantData.contact_cells` 仅作为**兜底**保留：当植物还没有配置爆炸效应时
##   （数据尚未写全），用"同行前方 N 格内有敌人"也能让它工作，不至于完全无效。
##
## ── 准备（武装）────────────────────────────────────────────
##   土豆地雷必须先"准备好"（`activation_delay_cs` = 15 秒）才会被触发。
##   未准备好的地雷**照常有生命值、照常会被啃死**（3.1）。
##   ⚠ 第 18 轮业主收紧了它的**亡语**：没准备好时死亡**不会**爆炸
##     （见 `PlantData.deathrattle_requires_ready`，土豆地雷已设为 true）。
##     所以"未准备好 -> 不触发"与"未准备好 -> 死了也不炸"现在是**两条**守卫，
##     一条在这里、一条在亡语里，两者都是业主的要求。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Effects = preload("res://core/effects.gd")

## 已经被触发过（避免同一个植物重复启动前摇）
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
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	# 还没准备好 -> 不触发（业主第 18 轮：地雷的功能只在准备好之后生效）
	if not _plant.armed:
		return
	if not has_enemy_in_range():
		return
	_triggered = true
	# 出手：启动前摇（前摇结束会自爆 -> 亡语炸开）
	_plant.request_pre_cast()


## 有没有敌人落在"能产生爆炸的效应的覆盖范围"里。
##
## 有配置爆炸效应时代理给植物（几何规则唯一一份，见
## `Plant.is_enemy_in_effect_range()`）；没有配置时退回格子近似。
func has_enemy_in_range() -> bool:
	if _plant == null or not is_instance_valid(_plant):
		return false
	var enemy_manager = _plant.find_zombie_manager()
	var enemies: Array = enemy_manager.zombies() if enemy_manager != null else []
	if enemies.is_empty():
		return false
	if _plant.data != null and _plant.data.has_on_death_effects():
		return _plant.is_enemy_in_effect_range()
	return _any_enemy_in_contact_cells(enemies)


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
