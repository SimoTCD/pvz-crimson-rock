extends Node2D

## 僵尸实体（路线图 D1 + D2）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 记住自己用的是哪份 `ZombieData`、在哪一行、当前 x 坐标；
##   2. **沿所在行向左移动**（速度 = `move_speed_px_per_cs` × 状态倍率 × 厘秒数）；
##   3. **啃食**正前方的植物：停下、按 `eat_interval_cs` 反复造成 `eat_damage`；
##   4. 持有生命值，用 `core/damage.gd` 结算受到的伤害（3.1 / 3.3）；
##   5. 持有**状态**（寒冷 / 冻结，见 `core/entity_status.gd`）；
##   6. 走到草坪最左侧时先问**小推车**，再由管理器判定失败（7.2 / 13 节的预留接口）。
##
## ── 明确不做的事 ────────────────────────────────────────────
##   - 不认识植物**数据**与 UI；它只跟"格位上的一个能 `take_damage()` 的节点"打交道；
##   - 不生成自己（生成由 `gameplay/battle/zombie_manager.gd` 负责）；
##   - 不处理防具（路线图 D6，防具是下一轮的事；`ZombieData.armors` 字段已经在了）。
##
## ── 表现层 ──────────────────────────────────────────────────
##   一个 `gameplay/placeholder_visual.gd` 占位图形（12.6），尺寸取自 `data.box_size()`。
##   真实美术接入时只换这一个子节点（G1）。
##
## ── 碰撞箱与"当前 x 坐标"的关系 ─────────────────────────────
##   `position` 是僵尸的**中心**（与植物一致，便于占位图形居中）。
##   `_x` 也存中心 x，因为"向左走"是中心在走。
##   判定"啃到哪一格"用的是**前缘（左边缘）**：前缘进到某个格子才啃得到那格的植物
##   （见 `_blocking_cell()`）。这与玩家的直觉一致：僵尸的嘴在它身体前头。
##
## ── 关于 `configure_after_add()`（一处必须写清的坑）─────────
##   Godot 里 `add_child()` 会**立刻**触发子节点的 `_ready()`，而 `_ready()` 里要
##   按数据设置 `position`（占位图形尺寸也来自数据）。工程既有约定是
##   "`setup()` 必须在 `add_child()` 之前调用"（见 planting.gd 的注释），
##   那条约定对植物成立（植物的坐标由调用方算好再传进来），但僵尸的初始 x
##   只能由管理器按"网格右边缘"算出来，而管理器在 `_ready()` 之前拿不到
##   `position`。因此僵尸提供**两个入口**：
##     - `setup(data, row)`：在 `add_child()` **之前**调用，只记数据；
##     - `configure_after_add(x, row)`：在 `add_child()` **之后**调用，定坐标。
##   这样 `_ready()` 无论先后都不会把僵尸摆到 0 号格。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Damage = preload("res://core/damage.gd")
const EntityStatus = preload("res://core/entity_status.gd")

## 死亡（参数是自己）。管理器收到后从列表里移除。
signal died(zombie)

## 啃食了一口植物（参数：僵尸、被啃的植物节点）。供调试读数与将来的音效用。
signal ate(zombie, plant)

## 走到了草坪最左侧（参数：自己）。管理器收到后先问小推车，再判定失败。
##
## 这就是 7.2 / 13 节要求的"**僵尸触发最左侧 → 先询问小推车是否处理 → 再判定失败**"
## 的接入点：僵尸只负责"报告我过线了"，做什么决定由管理器（战斗流程）来做。
signal reached_left_edge(zombie)

## 这一株僵尸用的数据（ZombieData）
var data: Resource = null
## 所在行（地格坐标的 y，见 1.1.1）。僵尸整行只走这一行。
var row: int = -1

var health: int = 0
var max_health: int = 0

## 状态表（`core/entity_status.gd`）：冻结 / 寒冷各自的剩余厘秒
var status: Dictionary = EntityStatus.new_status()

## 已经过线的僵尸不再移动、不再重复发信号（但还站着，直到被打死或被清场）
var crossed_left_edge: bool = false

var _x: float = 0.0
## 当前正在啃的植物（null = 没在啃，正常前进）
var _target = null
## 距离下次啃食还有多少厘秒
var _eat_timer_cs: int = 0
var _visual = null
## 上一次打印过的状态（只在状态变化时打日志，避免每帧刷屏）
var _last_status_kind: int = EntityStatus.NONE


## 在 `add_child()` **之前**调用：只记数据与行。
func setup(zombie_data: Resource, row_index: int) -> void:
	data = zombie_data
	row = row_index
	max_health = data.health if data != null else 0
	health = max_health
	status = EntityStatus.new_status()
	_build_visual()


## 在 `add_child()` **之后**调用：确定初始 x。
func configure_after_add(x: float, row_index: int) -> void:
	row = row_index
	_x = x
	position = Vector2(x, position.y)


func is_alive() -> bool:
	return health > 0


func health_ratio() -> float:
	if max_health <= 0:
		return 0.0
	return clampf(float(health) / float(max_health), 0.0, 1.0)


## 当前中心 x
func x() -> float:
	return _x


## 碰撞箱（占位图形尺寸也用它）。僵尸的尺寸来自数据（体型枚举或覆写）。
func box_size() -> Vector2:
	if data == null:
		return Vector2.ZERO
	return data.box_size()


## 前缘（左边缘）的 x
func front_x() -> float:
	return _x - box_size().x * 0.5


# ---------------------------------------------------------------------------
# 伤害
# ---------------------------------------------------------------------------

## 受到一次伤害，返回**结算出的伤害**（已过抗性 / 易伤 / 免疫，见 core/damage.gd）。
## 与 `gameplay/entities/plant.gd` 的同名函数语义完全一致（超杀会返回大于剩余血量的值）。
func take_damage(raw_damage: int, damage_type: StringName, resistance_penetration: int = 0) -> int:
	if not is_alive():
		return 0
	var actual := Damage.resolve(raw_damage, damage_type, resistance_penetration, data)
	if actual <= 0:
		return 0
	health = maxi(0, health - actual)   # 3.1：降至 0 或以下即死亡
	if health <= 0:
		_die()
	return actual


## 施加状态（寒冷 / 冻结）。由子弹、范围效果调用。
func apply_status(kind: int, duration_cs: int) -> void:
	EntityStatus.apply(status, kind, duration_cs)


## 当前生效的状态
func status_kind() -> int:
	return EntityStatus.active(status)


## 调试用：直接杀死
func kill() -> void:
	if not is_alive():
		return
	health = 0
	_die()


# ---------------------------------------------------------------------------
# 推进（由 zombie_manager 每个物理步调用一次，参数是 1 厘秒）
# ---------------------------------------------------------------------------

## 推进 `cs` 厘秒。参数里带上"能不能走/能不能啃"的两个回调，僵尸自己不认识网格。
##
## `grid_host` 需要提供（都是 `gameplay/battle/grid_manager.gd` 已有的接口）：
##   - `grid.cell_center(x, y)` / `grid.is_valid_cell(x, y)`（坐标换算）
##   - `get_occupant(x, y)`（某一格的植物，没有则 null）
##
## 之所以把"环境"作为参数传进来，而不是让僵尸持有 GridManager：这样僵尸可以在
## 无头测试里用最小的假环境驱动，不必建整个战斗场景（工程既有做法，见 15 轮自测）。
func advance(cs: int, grid_host) -> void:
	if cs <= 0 or not is_alive() or grid_host == null:
		return

	# ⚠ **顺序很重要**（第 16 轮实测出的 bug）：先读"本步生效的状态倍率"，
	# 再倒数状态计时器。
	#
	# 曾经的写法是"先 tick 再读倍率"，结果是**状态总会少生效 1 厘秒**：
	# 一个 500 厘秒的冻结，在第 500 步先把剩余打到 0、于是那一步按正常速度走，
	# 实测多走了 6.8 像素（= 100 厘秒的解冻后移动量对不上同样根源）。
	# 现在读倍率在前，冻结期间每一步的倍率都是 0，500 厘秒就是 500 厘秒。
	var multiplier := EntityStatus.speed_multiplier(status)
	var eat_scale := multiplier   # 寒冷让"啃食"和"移动"一样变慢（原版行为）

	# 1) 先看正前方有没有能啃的植物
	var target = _blocking_cell_occupant(grid_host)
	if target != _target:
		# 换目标（或目标消失）时重置啃食计时：新目标要重新咬第一口，
		# 而不是继承上一株的进度。原版行为，也让"刚啃死一株就秒咬下一株"不会发生。
		_target = target
		_eat_timer_cs = 0

	if _target != null:
		_eat(cs, eat_scale)
	else:
		# 2) 没有目标就向左走
		if not crossed_left_edge:
			var step := 0.0
			if data != null:
				step = float(data.move_speed_px_per_cs) * multiplier * float(cs)
			_x -= step
			_apply_position()
			_check_left_edge(grid_host)

	# 3) 最后才倒数状态（本步已经按上面的倍率结算过了）
	EntityStatus.tick(status, cs)
	_report_status_change()


## 当前 x 属于哪一列（用于调试读数与"进入射程"判定）
func cell_x(grid_host) -> int:
	if grid_host == null:
		return -1
	var cell: Vector2i = grid_host.grid.world_to_cell(Vector2(_x, position.y))
	return cell.x


func describe() -> String:
	var id_text := str(data.id) if data != null else "?"
	return "%s row=%d x=%.1f hp=%d/%d status=%s" % [
		id_text, row, _x, health, max_health, EntityStatus.describe(status)]


# ---------------------------------------------------------------------------
# 内部：移动与边界
# ---------------------------------------------------------------------------

func _apply_position() -> void:
	position = Vector2(_x, position.y)


## 前缘越过草坪左边缘 -> 报告一次，然后**停下**（等战斗流程决定：小推车 or 失败）。
##
## 为什么停下而不是继续往左走出草坪：7.2 的失败判定是"僵尸走到草坪最左侧即失败"，
## 而且 13 节要求这里留一个"先问小推车"的位置。若继续走出去，那个询问点就会
## 在视觉上"已经在屋里了"，小推车将来也来不及处理。停下并只报告一次最合适。
func _check_left_edge(grid_host) -> void:
	if crossed_left_edge:
		return
	var lawn_left: float = grid_host.grid.origin.x
	if front_x() <= lawn_left:
		crossed_left_edge = true
		reached_left_edge.emit(self)


# ---------------------------------------------------------------------------
# 内部：啃食
# ---------------------------------------------------------------------------

## 前缘所在格子上有没有植物。没有则返回 null。
##
## 用"前缘"而不是"中心"：僵尸的身体（18 宽）跨在两格之间时，中心可能还在右边那格，
## 但它已经咬到左边那格的植物了。
func _blocking_cell_occupant(grid_host):
	if grid_host == null or data == null:
		return null
	var cell: Vector2i = grid_host.grid.world_to_cell(Vector2(front_x(), position.y))
	if cell.x < 0:
		return null
	var occupant = grid_host.get_occupant(cell.x, cell.y)
	if occupant == null:
		return null
	# 只认"能被打、而且还活着"的对象（植物）。
	# 用 has_method 而不是类型判断，保持僵尸对植物类解耦。
	if not occupant.has_method("take_damage"):
		return null
	# ⚠ **必须判断还活着**（第 16 轮实测出的 bug）：植物被打死后，格位要到
	# `planting` 收到 `died` 回调才会释放；在那之前 `get_occupant()` 仍会返回
	# 那株**已经死了**的植物。若不判断，僵尸会一直"啃"一具尸体而停在原地，
	# 表现为"植物死后僵尸不动了"。
	if occupant.has_method("is_alive") and not occupant.is_alive():
		return null
	return occupant


## 啃食：每 `eat_interval_cs` 咬一口。寒冷会拉长实际间隔（倍率 < 1 -> 走得更慢）。
func _eat(cs: int, scale: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = null
		return
	var interval := maxi(1, int(data.eat_interval_cs))
	# 累加"有效时间"：寒冷时 1 厘秒只算 0.5 厘秒的啃食进度
	_eat_timer_cs += int(round(float(cs) * maxf(0.0, scale)))
	while _eat_timer_cs >= interval:
		_eat_timer_cs -= interval
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return
		_target.take_damage(data.eat_damage, &"", 0)
		ate.emit(self, _target)
		# **被啃食的植物可以反过来对僵尸做什么**（原版：冰冻生菜被吃掉时冻住僵尸）。
		# 判定条件放在植物数据上（`area_on_eaten`），动作参数放在僵尸数据上
		# （`eaten_status`）——见 core/data/plant_data.gd 与 zombie_data.gd 的注释。
		_take_eaten_reaction(_target)
		if not is_instance_valid(_target) or not _target.is_alive():
			_target = null
			return


## 被啃的植物是否要"反咬一口"（施加状态 / 引爆自己）。
##
## 判定分两半，各自在自己的数据里表达（见 plant_data.gd / zombie_data.gd 的注释）：
##   植物侧：`eaten_trigger` 行为（"我对被啃有反应"）；
##   僵尸侧：`eaten_status` / `eaten_status_duration_cs`
##           （"我吃到冰的东西会怎样"，0 = 没特殊反应）。
##
## 优先级（同一种僵尸吃不同植物时最有用的那一种表达）：
##   1. 僵尸自己声明了 `eaten_status` -> 用**僵尸的**状态与时长
##      （例：将来的"冰系僵尸"填 0 = 完全不怕被冻）；
##   2. 否则交给**植物自己**结算（`Plant.take_eaten()`，用植物的 `area_effect` /
##      `freeze_duration_cs` / `area_consumes_self`）。
##   两条路都保留，是因为"被吃时对僵尸做什么"确实可能从任一侧描述；
##   缺省（`.tres` 不写）时走第 2 条，也就是"植物的效果说了算"。
func _take_eaten_reaction(plant_node) -> void:
	if plant_node == null or data == null:
		return
	var plant_data = plant_node.data
	if plant_data == null:
		return
	if not plant_data.has_behavior(plant_data.BEHAVIOR_EATEN_TRIGGER):
		return
	# 1) 僵尸自己有反应规则 -> 用它
	if data.eaten_status != EntityStatus.NONE and data.eaten_status_duration_cs > 0:
		apply_status(data.eaten_status, data.eaten_status_duration_cs)
		# 植物的效果仍然要结算（它可能还要自毁 / 造成伤害），交给植物走一遍
		if plant_node.has_method("take_eaten"):
			plant_node.take_eaten()
		return
	# 2) 否则植物自己结算（伤害 / 冻结 / 自毁都在那边）
	if plant_node.has_method("take_eaten"):
		plant_node.take_eaten()


# ---------------------------------------------------------------------------
# 内部：表现与生命周期
# ---------------------------------------------------------------------------

func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 名字走国际化键（11.1）；尺寸来自数据（`box_size()`：僵尸按体型枚举 / 覆写）
	if data != null:
		_visual.configure(PlaceholderVisual.CATEGORY_ZOMBIE, tr(data.name_key), data.box_size())
	add_child(_visual)


func _report_status_change() -> void:
	var kind := EntityStatus.active(status)
	if kind == _last_status_kind:
		return
	_last_status_kind = kind
	# 冻结 / 寒冷时把占位图形的颜色换掉，实机截图才看得出状态生效（12.6 的占位思路）
	if _visual == null:
		return
	match kind:
		EntityStatus.FROZEN:
			_visual.fill_color = PlaceholderVisual.FROZEN_COLOR
		EntityStatus.CHILLED:
			_visual.fill_color = PlaceholderVisual.CHILLED_COLOR
		_:
			_visual.fill_color = PlaceholderVisual.style_for(
				PlaceholderVisual.CATEGORY_ZOMBIE)["color"]
	_visual.queue_redraw()


func _die() -> void:
	died.emit(self)
	queue_free()
