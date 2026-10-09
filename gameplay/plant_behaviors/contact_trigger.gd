extends Node

## **通用"同行僵尸靠近就触发"行为**（路线图 D8，土豆地雷）。
##
## ── 判据（参照原版 PvZ）────────────────────────────────────
##   同一行、**前方 `contact_cells` 格**内出现活着的僵尸 -> 触发。
##   "前方" = 僵尸在自己右边（僵尸一律向左走，因此植物朝右打、僵尸从右边来）。
##
## ── 本模块负责"武装延迟"（第 16 轮定稿）──────────────────────
##   地雷种下后要先"武装"（`PlantData.activation_delay_cs`，原版土豆地雷的
##   "从土里钻出来"），未武装时即使僵尸踩上来也不炸 —— 它只会被僵尸啃死。
##
##   ⚠ 这个延迟**只在本模块里计时**。第 16 轮曾经让 `area_effect` 也按同一个
##     字段计时，于是地雷有了两条独立触发路径：时间一到就在没有僵尸的情况下自爆。
##     现在的分工是"`contact_trigger` 管时机、`area_effect` 只做种下即生效"。
##
## ── 为什么通用 ──────────────────────────────────────────────
##   射程、伤害、范围、是否自毁全部来自 `PlantData`。将来做"地刺"（僵尸踩上去就受伤、
##   但不消失）只需要一份 `.tres`：`area_effect = damage`、`area_consumes_self = false`、
##   `contact_cells = 0`（自己这一格）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 已经触发过（避免同一个植物重复触发）
var _fired: bool = false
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
	if _fired or cs <= 0:
		return
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	# 未武装（还在"从土里钻出来"）-> 不触发。注意：**不是**"无敌"，
	# 未武装的植物照常有生命值、照常会被啃死（3.1）。
	if not _plant.armed:
		return
	if not _has_zombie_in_range():
		return
	_fired = true
	_plant.trigger_area_effect()


## 同一行前方 `contact_cells` 格内有没有活着的僵尸。
##
## 用**格**而不是像素距离："前方 1 格"就是"它所在格与我相邻"，
## 与玩家的直觉一致（占位图形比格子小，用像素距离会出现"看起来还没踩到就炸了"）。
func _has_zombie_in_range() -> bool:
	var manager = _plant.find_zombie_manager()
	if manager == null:
		# 无头测试里没有僵尸管理器时**视为没有目标**（安全的一侧：
		# 不会因为缺少环境而凭空爆炸）
		return false
	var reach: int = maxi(0, _plant.data.contact_cells)
	for zombie in manager.zombies():
		if zombie == null or not is_instance_valid(zombie):
			continue
		if not zombie.is_alive():
			continue
		if zombie.row != _plant.cell.y:
			continue
		var z_cell: Vector2i = _plant.zombie_cell(zombie)
		if z_cell.x < 0:
			continue
		# 前方 = 列号更大（地格坐标里 x 向右增加，见 1.1.1）
		var distance: int = z_cell.x - _plant.cell.x
		if distance >= 0 and distance <= reach:
			return true
	return false


## 调试显示用
func describe() -> String:
	return "contact_trigger fired=%s" % str(_fired)
