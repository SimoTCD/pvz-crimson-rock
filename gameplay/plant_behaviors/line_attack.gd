extends Node

## **通用平射行为**（路线图 D4）：按固定间隔、朝自己所在行的右侧发射子弹。
##
## ── 这个文件为什么通用 ──────────────────────────────────────
##   它**不认植物 id**：伤害、类型、间隔、连发数、子弹尺寸与附加状态全部从
##   `PlantData` 读。因此"再加一株会平射的植物"只改 `.tres`（12.4 的架构要求）。
##   当前用到它的植物：豌豆射手、寒冰射手（附加寒冷）、双发射手（连发 2 发）。
##
## ── 它在什么条件下才发射（原版行为）──────────────────────────
##   原版平射植物只在"自己这一行、前方有敌人"时才动（有敌人的行才吐豌豆）。
##   本实现照做：每步问 `ZombieManager.leftmost_x_in_row(row)`，
##   只有"最靠左的敌人还在自己右边"才进入发射节奏；否则**重置计时器**，
##   这样敌人一走光它不会攒着一个"已经转好的冷却"、下个敌人一出现就立刻开火。
##
##   ⚠ 这里的"重置计时器"是本实现的选择（文档没规定），已登记为待业主确认（16.15）。
##   另一种做法是"冷却照走、敌人一出现就开火"（原版更接近这一种）。
##   要改成后者，把下面 `_ticks_ready()` 里的 `_cooldown_cs = 0` 那两行删掉即可。
##
## ── 连发 ────────────────────────────────────────────────────
##   `attack_burst_count > 1` 时，一轮攻击里连打若干发，发与发之间隔
##   `attack_burst_gap_cs`。实现用"待发队列"而不是协程：物理步驱动的游戏里
##   用整数计时器最稳（不受帧率与暂停影响，也不怕节点在连发中途被摧毁）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 一轮攻击里"还剩几发没打出去"
var _burst_left: int = 0
## 距离下一次"该发一发"还有多少厘秒
var _cooldown_cs: int = 0
## 场上活着的僵尸数量（只在变化时打日志，避免每帧刷屏）
var _last_logged_targets: int = -1

var _plant = null


func _ready() -> void:
	_ensure_plant()
	_reset_cooldown()


## 父节点就是植物实体（`gameplay/entities/plant.gd` 用延迟的 `add_child` 装配本节点）。
##
## 为什么每个 tick 都要调一次：`Plant.setup()` 在本节点真正入树**之前**就返回了，
## 因此调用方可能紧接着调 `plant.tick()`（无头自测正是如此），此时 `_ready()`
## 还没跑、`_plant` 还是 null，行为会**安静地什么都不做**。这里每次兜一次底，
## 代价是一次 `get_parent()`，换来"不依赖调用方的时序"。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## 由植物每个物理步调用一次
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _plant == null or not is_instance_valid(_plant):
		return
	var data = _plant.data
	if data == null or not data.has_attack():
		return

	if not _has_target_ahead():
		# 这一行前方暂时没有敌人：先不发射，并让节奏回到"下一次立刻可发"
		_burst_left = 0
		_reset_cooldown()
		return

	_cooldown_cs = maxi(0, _cooldown_cs - cs)
	if _cooldown_cs > 0:
		return
	_fire_one()
	_burst_left -= 1
	if _burst_left > 0:
		# 同一轮里还有子弹没打完 -> 用"连发间隔"
		_cooldown_cs = maxi(0, data.attack_burst_gap_cs)
	else:
		# 一轮打完 -> 回到正常的攻击间隔，并备好下一轮的连发数
		_reset_cooldown()


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

func _reset_cooldown() -> void:
	var data = _plant.data if _plant != null else null
	if data == null:
		return
	_cooldown_cs = maxi(0, data.attack_interval_cs)
	_burst_left = maxi(1, data.attack_burst_count)


## 自己这一行、自己右边，有没有活着的僵尸
func _has_target_ahead() -> bool:
	var manager = _plant.find_zombie_manager()
	if manager == null:
		# 没有僵尸管理器（无头单测）时**视为有目标**，这样平射行为可以被独立测试。
		return true
	var leftmost: float = manager.leftmost_x_in_row(_plant.cell.y)
	if leftmost == INF:
		return false
	# "前方" = 僵尸的中心在自己右边（子弹朝右飞）
	return leftmost > _plant.position.x


## 发射一发。子弹的各项参数全部来自发射者的数据。
func _fire_one() -> void:
	var data = _plant.data
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return
	var spec := {
		"damage": data.damage,
		"damage_type": data.damage_type,
		"resistance_penetration": data.resistance_penetration,
		"speed_px_per_cs": data.projectile_speed_px_per_cs,
		"box_size": data.projectile_size,
		"status_kind": data.projectile_status,
		"status_duration_cs": data.projectile_status_duration_cs,
	}
	# 从植物右边缘稍微外面发出，避免子弹一出生就压在植物身上
	var half_width: float = data.box_size().x * 0.5
	manager.fire(_plant.cell.y, _plant.position.x + half_width, _plant.position.y, spec)


## 调试显示用
func describe() -> String:
	return "line_attack cd=%d burst=%d" % [_cooldown_cs, _burst_left]
