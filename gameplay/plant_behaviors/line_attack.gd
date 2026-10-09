extends Node

## **通用平射行为**：按固定间隔、朝自己所在行的右侧发射 `bullet_data`
## （路线图 D4；第 17 轮按新的子弹模型重做）。
##
## ── 这个文件为什么通用 ──────────────────────────────────────
##   它**不认植物 id**，也**不碰伤害**：伤害与命中效应全在子弹里
##   （业主第 17 轮："寒冰射手只负责射出子弹本身"）。
##   植物这边只有两件事：**什么情况下射击** 与 **子弹的速度/弹道**。
##   因此豌豆射手与寒冰射手的代码路径完全相同，区别只有 `bullet_data`。
##
## ── 它在什么条件下才发射（原版行为）──────────────────────────
##   只在"自己这一行、前方有敌人"时才动。每步问
##   `ZombieManager.leftmost_x_in_row(row)`，敌人还在右边就进入发射节奏；
##   否则**重置计时器**，这样敌人走光后不会攒着一个"已经转好的冷却"。
##
##   ⚠ "重置计时器"是本实现的选择（文档没规定），已登记为待确认（见 16.15 ⑩）。
##   另一种做法是"冷却照走、敌人一出现就开火"（原版更接近这一种）。
##   要改成后者，把 `_tick_ready()` 里的 `_reset_cooldown()` 删掉即可。
##
## ── 状态的影响（第 17 轮规则）───────────────────────────────
##   **寒冷让攻击间隔 ×2**（业主规则），由 `core/entity_status.gd` 统一提供倍率。
##   而**冻结直接禁止一切常规行为**（`can_act()` 为 false），本模块整块跳过。
##
## ── 连发 ────────────────────────────────────────────────────
##   `attack_burst_count > 1` 时一轮打若干发，发与发之间隔 `attack_burst_gap_cs`。
##   实现用"待发计数 + 整数计时器"而不是协程：物理步驱动的游戏里这样最稳。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const EntityStatus = preload("res://core/entity_status.gd")

## 一轮攻击里"还剩几发没打出去"
var _burst_left: int = 0
## 距离下一次"该发一发"还有多少厘秒
var _cooldown_cs: int = 0
## 本模块一共发射了几发（调试 / 自测用）
var shots_fired: int = 0

var _plant = null


func _ready() -> void:
	_ensure_plant()
	_reset_cooldown()


## 父节点就是植物实体（植物用延迟的 `add_child` 装配本节点）。
##
## 为什么每次 tick 都要调一次：`Plant.setup()` 在本节点真正入树**之前**就返回了，
## 调用方可能紧接着调 `plant.tick()`（无头自测正是如此），此时 `_ready()` 还没跑、
## `_plant` 还是 null，行为会**安静地什么都不做**。每次兜一次底，代价是一次
## `get_parent()`，换来"不依赖调用方的时序"。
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
	# 冻结：不能进行任何常规行为（发射子弹属于常规行为）
	if not EntityStatus.can_act(_plant.status):
		return

	if not _has_target_ahead():
		_burst_left = 0
		_reset_cooldown()
		return

	_cooldown_cs = maxi(0, _cooldown_cs - cs)
	if _cooldown_cs > 0:
		return
	_fire_one()
	_burst_left -= 1
	if _burst_left > 0:
		_cooldown_cs = maxi(0, data.attack_burst_gap_cs)
	else:
		_reset_cooldown()


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 重置发射节奏。**攻击间隔会被状态放大**（寒冷 ×2，业主规则）。
func _reset_cooldown() -> void:
	var data = _plant.data if _plant != null else null
	if data == null:
		return
	var multiplier := EntityStatus.attack_interval_multiplier(_plant.status)
	var interval: int = maxi(1, data.attack_interval_cs)
	if is_finite(multiplier):
		interval = maxi(1, int(round(float(data.attack_interval_cs) * multiplier)))
	_cooldown_cs = interval
	_burst_left = maxi(1, data.attack_burst_count)


## 自己这一行、自己右边，有没有活着的敌人
func _has_target_ahead() -> bool:
	var manager = _plant.find_zombie_manager()
	if manager == null:
		# 没有僵尸管理器（无头单测）时**视为有目标**，这样平射行为可以被独立测试。
		return true
	var leftmost: float = manager.leftmost_x_in_row(_plant.cell.y)
	if leftmost == INF:
		return false
	# "前方" = 敌人的中心在自己右边（子弹朝右飞）
	return leftmost > _plant.position.x


## 发射一发。
##
## 交给子弹的全部信息只有两件：
##   1. **哪份子弹数据**（伤害与命中效应都在里面）；
##   2. **速度与出生位置**（属于发射者，业主原话）
##      —— 以及"我是在替谁开枪"（`source`，将来做"伤害归属"时用得上）。
func _fire_one() -> void:
	var data = _plant.data
	if data.bullet_data == null:
		push_warning("植物 %s 声明了 line_attack 但没有配 bullet_data，无法发射" % str(data.id))
		return
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return
	var spec := {
		# 子弹自带伤害：这里**不覆写**（业主："尽可能使用子弹默认的伤害"）
		"speed_px_per_cs": data.bullet_speed_px_per_cs,
		"source": _plant,
	}
	# 从植物右边缘稍微外面发出，避免子弹一出生就压在植物身上
	var half_width: float = data.box_size().x * 0.5
	manager.fire(_plant.cell.y, _plant.position.x + half_width, _plant.position.y,
		data.bullet_data, spec)
	shots_fired += 1


## 距离下一次发射还有多少厘秒（调试 / 自测用）
func cooldown_remaining_cs() -> int:
	return _cooldown_cs


## 调试显示用
func describe() -> String:
	return "line_attack cd=%d burst=%d shots=%d" % [_cooldown_cs, _burst_left, shots_fired]
