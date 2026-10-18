extends Node

## **通用"发射子弹"行为**：按植物自己声明的"发射形式"开枪
## （路线图 D4；第 17 轮按新的子弹模型重做；第 21 轮改为**完全由数据驱动发射形式**）。
##
## ── 为什么只有一个模块（两种形态都在这里）──────────────────
##   业主第 21 轮："我希望的是，植物自己定义自己发射什么子弹……子弹发射的形式。"
##   发射形式已经由 `attack_form` + `projectile_attack`（都在 `PlantData` 上）**声明**了，
##   行为层再分两个**开关**就是多余的（`.tres` 里多写一个名字，而该走哪条路数据已经说清）。
##   因此本模块按 `attack_form` 分派：平射走 `_tick_straight()`，
##   投掷走 `_tick_lobbed()`（**第 22 轮实现**：卷心菜投手）。
##
## ── 这个文件为什么通用 ──────────────────────────────────────
##   它**不认植物 id**，也**不碰伤害**：伤害与命中效应全在子弹里
##   （业主第 17 轮："寒冰射手只负责射出子弹本身"）。
##   因此双向射手与星星果**不需要各自的专用脚本**，只是 `.tres` 里写的配置不同；
##   卷心菜投手同理 —— 它只是"一份把 `projectile_attack` 写成投掷的 `.tres`"。
##
## ── 平射的发射形式（`projectile_attack` 的键，缺省值都最朴素）──
##   `directions`            朝哪几个方向（+1 = 右/前、-1 = 左/后）
##   `detect_per_direction`  是否**分别**为每个方向侦测敌人（缺省 true）
##       true  = 双向射手：前面有敌人就向前打、后面有敌人就向后打，互不牵连
##       false = 星星果：任意一个方向能打到敌人，就**同时**朝所有方向发射
##   `shots_per_direction`   每个方向每次发射几颗
##   `shot_gap_cs`           每个方向每颗之间的间隔
##   `speed_px_per_cs`       子弹速度（**一次发射的所有子弹共用一个速度**，业主规定）
##
##   ⚠ 本期只实现**水平**两个方向（+1 / -1）。`0`（上）/ `2`（下）/ 斜向需要给子弹
##     加"飞行角度"，属于未实现（见设计文档 16.20 的待办）。写了不支持的 dir 会被
##     跳过并在调试读数里看出来，不会静默乱飞。
##
## ── 投掷的发射形式（第 22 轮实现，第 24 轮整理）──────────────
##   `target_mode`         0 = 锁定**敌人**（缺省）、1 = 落在**地面**的一点
##   `locks_per_throw`     一次锁定几个落点（缺省 1）
##   `shots_per_lock` / `shot_gap_cs`  每个落点几颗 / 每颗之间的间隔
##   `impact_haste`        **命中快慢**（缺省 1.0）：> 1 更快、< 1 更慢，落点始终精确
##   `lead_moving_target`  是否**预判**运动中的目标（缺省 true；两个取值都不是追踪）
##   `throw_when_no_target` 没有敌人时要不要也扔一颗（缺省 false）
##
##   落点与两个初速度的**算式**不在这里，而在 `core/projectile_ballistics.gd`
##   （那是原版公式换算的唯一实现）。本模块只负责：
##   **什么时候扔、朝谁扔、扔几颗、从哪扔**。
##
## ── 它在什么条件下才发射（原版行为）──────────────────────────
##   只在"某个方向上有敌人"时才动。每步问 `ZombieManager` 那一行最靠左的敌人 x。
##   敌人走光后**重置节奏**，这样不会攒着一个"已经转好的冷却"。
##   投掷与平射**同一条规则**（"前方有敌人才出手"）：业主第 22 轮对卷心菜投手的
##   要求就是"朝**前方的第一个敌人**投掷卷心菜"。
##
##   ⚠ **"检测到敌人之后多久打第一下"由数据决定**（第 25 轮新增）：
##   `PlantData.first_attack_delay_cycles`（缺省 **0.5**，单位 = 攻击周期的个数）。
##   业主原话：*"用来控制所有射手、投手等「周期性发动攻击」的植物在检测到敌人进入
##   攻击范围后要间隔多久个攻击周期才会攻击这个敌人。卷心菜投手和豌豆射手都使用这个缺省值。"*
##   于是卷心菜投手是"检测到敌人后 150 厘秒（0.5 × 300）扔第一颗"，
##   豌豆射手是 75 厘秒；之后各轮照旧间隔一整个 `attack_interval_cs`。
##   ⚠ 第 21~24 轮这里装的是**一整个**周期，所以第一下要等 300 / 150 厘秒 —— 已改。
##
## ── 状态的影响（第 17 轮规则）───────────────────────────────
##   **寒冷让攻击间隔 ×2**（业主规则），由 `core/entity_condition.gd` 统一提供倍率。
##   而**冻结直接禁止一切常规行为**（`can_act()` 为 false），本模块整块跳过。
##
## ── 一轮齐射的结构 ──────────────────────────────────────────
##   "一轮"= 每个方向各自把自己那次要发的几颗打完，然后进入 `attack_interval_cs`
##   的冷却，再开始下一轮。
##   实现用"每个方向一个待发计数 + 一个整数计时器"（数组下标 = 方向下标），
##   不用协程：物理步驱动的游戏里这样最稳、也最好做断言。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const EntityCondition = preload("res://core/entity_condition.gd")
const AttackForm = preload("res://core/attack_form.gd")
## 投掷的弹道算式（原版公式换算的唯一实现，第 22 轮）
const ProjectileBallistics = preload("res://core/projectile_ballistics.gd")
const GameConstants = preload("res://core/game_constants.gd")
## 方向的唯一表达（第 26 轮）：数据里可以写 "right" / Vector2 / 旧的整数代号
const Directions = preload("res://core/directions.gd")
## 只为了复用它的"线段 vs 矩形"几何（`segment_reaches_rect`）——
## 让"这一发打不打得到东西"与"子弹实际怎么判命中"用**同一套**数学，不会两处打架
const Projectile = preload("res://gameplay/entities/projectile.gd")
## 投掷的"落点怎么来"（`&"enemy"` / `&"ground"`）那份清单住在植物数据里（第 28 轮）
const PlantData = preload("res://core/data/plant_data.gd")

## 每个"单位"这一轮还剩几颗没打出去（下标 = 单位下标；单位 = 行 × 方向 / 预期行）
var _burst_left: Array[int] = []
## 每个"单位"距离下一颗还有多少厘秒
var _gap_cs: Array[int] = []
## 距离**下一轮**开始还有多少厘秒
var _cooldown_cs: int = 0
## 本模块一共发射了几颗（调试 / 自测用）
var shots_fired: int = 0
## 最近一次齐射里，实际发射了哪几个单位（调试 / 自测用；投掷不用它）。
## 第 26 轮起记的是**可读的方向名 + 目标行**（形如 `right@+0`、`up_right@-1`）。
var last_volley_directions: Array[String] = []
## 最近一次齐射里，实际锁定了哪几个落点（调试 / 自测用）
var last_throw_targets: Array = []

var _plant = null


func _ready() -> void:
	_ensure_plant()
	_reset_volley()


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
	if not EntityCondition.can_act(_plant.conditions):
		return

	match data.attack_form:
		AttackForm.STRAIGHT:
			_tick_straight(cs)
		AttackForm.LOB:
			_tick_lobbed(cs)
		_:
			# 范围穿透 / 近战：不是"子弹"形态，由别的行为负责
			pass


# ---------------------------------------------------------------------------
# 平射（straight）
# ---------------------------------------------------------------------------

## 平射形态的每步推进
func _tick_straight(cs: int) -> void:
	var units: Array = _straight_units(_plant.data)
	var firing := _units_to_fire(units)
	if firing.is_empty():
		# 没有可打的单位 -> 重置节奏（下次一有敌人就能马上开枪）
		_reset_volley()
		return

	_sync_volley_arrays(units)
	_tick_volley(cs, units, firing)


## 平射的"单位"列表 = **目标行 × 方向** 的**笛卡尔积**（第 26 轮）。
##
## 每一项形如 `{"row": 行偏移, "dir": 单位向量}`：
##   · **三线射手**= `target_rows = [-1, 0, 1]` + `directions = ["right"]`
##     -> 三个单位 = 三发横向子弹，分别沿三行飞；
##   · **星星果**= `target_rows = [0]` + `directions = ["up","down","left","right",…]`
##     -> 五个单位 = 五发都从自己这一行射向五个不同方向。
##
## 顺序是"**先行后方向**"，它同时就是 `shots_per_direction` / `shot_gap_cs` 的**下标含义**
## （见 `PlantData.line_shots_for()`）。只写 `directions`、不写 `target_rows` 时
## 行只有一行，于是单位下标 = 方向下标 —— 既有数据完全不受影响。
func _straight_units(data) -> Array:
	var units: Array = []
	# `declared_index` 是"数据里声明的单位下标"（= 行 × 方向的笛卡尔积，先行后方向），
	# 它是 `shots_per_direction` / `shot_gap_cs` 的下标；`units` 则是**合并之后**的运行时列表，
	# 两者在"边路补偿把两行夹到同一行"时**数量不同**（见 `_merge_unit()`）。
	var declared_index := 0
	for row_delta in data.target_row_offsets():
		var effective := _effective_row_offset(row_delta)
		for direction in data.line_directions():
			var shots: int = data.line_shots_for(declared_index)
			var gap: int = data.line_shot_gap_for(declared_index)
			declared_index += 1
			# 显式写 0 = 这个单位这一轮不发射（第 26 轮保留的表达方式）
			if shots <= 0:
				continue
			_merge_unit(units, effective, direction, shots, gap, effective != row_delta)
	return units


## 把一个"数据里声明的发射单位"并进运行时的单位列表。
##
## ── 为什么要合并（第 28 轮，业主的要求）──────────────────────
##   业主：*"边路补偿的两颗豌豆要错开（秉着相同功能不要重复实现的原则，
##   建议调用和双发射手的规则）。"*
##
##   边路补偿会把**越界的目标行夹到最近的一行**，于是"上一行"与"自己这一行"
##   两个单位落在同一行同一方向上。第 27 轮是各发各的，两颗豌豆**完全重叠**
##   （同一帧、同一行、同一速度），屏幕上看只有一颗。
##
##   现在把它们**合成一个连发单位**：颗数相加、间隔照用 ——
##   这与双发射手（`shots_per_direction = [2]` + `shot_gap_cs = [15]`）用的是
##   **同一条规则**，没有第二套实现。
##
## ── 间隔取谁声明的 ──────────────────────────────────────────
##   取"**本来就在这一行**的那个单位"声明的间隔（`was_clamped == false`）——
##   它才是这一行的主人。于是在最上面一行（第 0 行）与最下面一行（第 4 行）
##   都读**同一个下标**的间隔，数据里不必为上下两条边各写一份。
func _merge_unit(units: Array, row: int, direction: Vector2, shots: int, gap: int,
		was_clamped: bool) -> void:
	for unit in units:
		if int(unit["row"]) != row:
			continue
		if not (unit["dir"] as Vector2).is_equal_approx(direction):
			continue
		unit["shots"] = int(unit["shots"]) + shots
		if not was_clamped:
			unit["gap"] = gap
		return
	units.append({"row": row, "dir": direction, "shots": shots, "gap": gap})


## **边路补偿**（第 27 轮）：把一个"目标行偏移"换算成**实际要打的那一行**的偏移。
##
## 业主对三线射手的规格见 `PlantData.edge_compensation`：种在最上面/最下面一行时
## "不会少发射一颗豌豆，而是把那颗豌豆发射在同一行"。落地方式就是这里
## **把越界的行夹回最近的一条合法行** —— 于是"打三行"这个声明不变、**单位数也不变**，
## 只是其中两颗落在同一行（第 0 行 -> `[0, 0, 1]`：同一行两颗 + 下面一行一颗）。
##
## ⚠ **单位数必须保持不变**：`shots_per_direction` / `shot_gap_cs` 的下标含义、
##   以及 `--verify` 的"单位数 = 行数 × 方向数"那条检查都绑定在它上面。
##   因此这里是"把行换掉"，**不是**把越界的那一项删掉。
##
## 关了 `edge_compensation`（缺省）时原样返回 —— 越界的行留着，
## 那一行上没有敌人，于是那一发自然什么都不打。
func _effective_row_offset(row_delta: int) -> int:
	var data = _plant.data if _plant != null else null
	if data == null or not data.edge_compensation:
		return row_delta
	var rows: int = GameConstants.LAWN_ROWS_DEFAULT
	var grid_host = _plant.find_grid_host()
	if grid_host != null and grid_host.grid != null:
		rows = maxi(1, int(grid_host.grid.rows))
	var self_row: int = _plant.cell.y
	return clampi(self_row + row_delta, 0, rows - 1) - self_row


# ---------------------------------------------------------------------------
# 齐射推进
# ---------------------------------------------------------------------------

## 这一轮要不要出手、出手的是哪几个单位（`firing` 里放的是 `units` 的**下标**）。
##
## 两种侦测模式（`detect_per_direction`）：
##   true  —— 每个单位各自判断"我这一发打得到东西吗"（双向射手的正确行为）
##   false —— 只要**任意**单位打得到，就把**所有**单位都算进来（星星果的行为：
##            "任意方向能打到敌人，就同时朝所有方向发射"）
func _units_to_fire(units: Array) -> Array:
	var data = _plant.data
	if not data.line_detect_per_direction():
		for unit in units:
			if _shot_would_hit(unit):
				var all: Array = []
				for i in units.size():
					all.append(i)
				return all
		return []
	var result: Array = []
	for i in units.size():
		if _shot_would_hit(units[i]):
			result.append(i)
	return result


## **这一发打出去会不会碰到东西**（第 26 轮重写，取代第 21~25 轮的
## "这一行里有没有敌人位于我那个方向"）。
##
## 判据 = "从**出弹点**沿这个方向射一条射线，有没有敌人的碰撞箱挡在路上"。
## 之所以改成这样，有三个理由：
##   1. **与真正的命中判定用同一套几何**（线段 vs 矩形），因此不会出现
##      "判定说能打到、子弹却飞过去了"这种两套规则打架的情况；
##   2. **上下与斜向自动正确**：向上的射线只会碰到上面几行的敌人；
##      而第 21~25 轮根子里没有"方向"这个概念（只认 ±1），写了上下就只能"从不发射"；
##   3. **双向射手仍然正确**：前方的射线只碰得到前方的敌人、后方只碰得到后方的，
##      两者互不牵连 —— 正是 `detect_per_direction = true` 想要的语义。
##
## ⚠ 第 21 轮那个真 bug（对"+1"误用 `leftmost_x_in_row()`，导致"身后有敌人就不开枪"）
##   在这里**不可能复现**：现在的判据里根本没有"这一行最靠左的是谁"这个说法。
func _shot_would_hit(unit: Dictionary) -> bool:
	var manager = _plant.find_zombie_manager()
	if manager == null:
		# 没有僵尸管理器（无头单测）时**视为有目标**，这样平射行为可以被独立测试。
		return true
	var direction: Vector2 = unit["dir"]
	var from := _spawn_point(direction, int(unit["row"]))
	var delta := direction * _ray_reach_px()
	var half := _bullet_half_size()
	for enemy in manager.zombies():
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.has_method("is_alive") and not enemy.is_alive():
			continue
		var box: Vector2 = enemy.box_size()
		var padded := Rect2(enemy.position - box * 0.5, box) \
			.grow_individual(half.x, half.y, half.x, half.y)
		if Projectile.segment_reaches_rect(from, delta, padded):
			return true
	return false


## 平射：**出弹点**（世界坐标）。
##
## 两步（第 26 轮起方向是向量，"让开体型"的偏移也从"沿 ±x"变成"沿方向"）：
##   1. 先按**目标行**纵向偏移（`row_delta × 一格`）—— 这就是三线射手的实现方式：
##      子弹从目标那一行的高度射出，于是它沿那一行飞；
##   2. 再沿方向向外让开 `shot_offset_px()` —— 免得子弹一出生就压在植物身上。
##
## 因此**向下的子弹从植物下方出膛**、斜向的从斜角出膛，与直觉一致。
func _spawn_point(direction: Vector2, row_delta: int = 0) -> Vector2:
	var origin: Vector2 = _plant.position + Vector2(
		0.0, float(row_delta) * float(GameConstants.CELL_SIZE))
	return origin + direction * _plant.data.shot_offset_px()


## 检查"这一发打不打得到东西"时，射线要射多远。
##
## 取**整片草坪的宽度 + 一格**：敌人都在这片草坪里，射得更远没有意义。
## 没有网格的替身植物（无头自测）用一个足够大的常数兜底。
func _ray_reach_px() -> float:
	var grid_host = _plant.find_grid_host()
	var width := float(GameConstants.LAWN_COLS_DEFAULT * GameConstants.CELL_SIZE)
	if grid_host != null and grid_host.grid != null:
		width = maxf(width, grid_host.grid.pixel_size().x)
	return width + float(GameConstants.CELL_SIZE)


## 子弹的**半尺寸**（做"扫掠"判定时把目标向外扩张这么多）。
##
## 第 49 轮：这一株可能"每次发射有概率换成另一颗子弹"（玉米投手 25% 改投黄油），
## 而两颗子弹的体型不同。判"打不打得到"时取**两者较大**的那一颗 ——
## 宁可多算一点点范围，也不要出现"判定说打不到、其实换了大子弹能打到"。
func _bullet_half_size() -> Vector2:
	var bullet: Resource = _plant.data.bullet()
	var alternate: Resource = _plant.data.alternate_bullet()
	var best := Vector2(6, 6)
	if bullet != null:
		best = bullet.box_size()
	if alternate != null:
		var alt: Vector2 = alternate.box_size()
		best = Vector2(maxf(best.x, alt.x), maxf(best.y, alt.y))
	return best * 0.5


## 这一发出膛时算在哪一行（只用于调试读数与将来的伤害归属）。
##
## ⚠ 第 26 轮起它**不再限制命中**：平射的命中只由弹道决定（可以跨行），
##   投掷则由"预期行"（`ground_y`）决定 —— 但那个人子弹自己带着，不看这个行号。
func _row_of(row_delta: int) -> int:
	return _plant.cell.y + row_delta


## 让 `_burst_left` / `_gap_cs` 的长度跟上**单位数量**（行数 × 方向数在运行期可变）
func _sync_volley_arrays(units: Array) -> void:
	while _burst_left.size() < units.size():
		_burst_left.append(0)
		_gap_cs.append(0)


## 推进一轮齐射。返回是否发生了发射（调试用）。
##
## `units` 是"这一轮要处理的对象"（平射时是方向列表，投掷时是落点列表），
## `firing` 是其中**本轮真的要打**的那些的**下标**。
## 两种形态共用本函数：它们的一轮结构完全一样（每个单位若干颗 + 间隔 + 整轮冷却）。
func _tick_volley(cs: int, units: Array, firing: Array) -> void:
	# 还有子弹没打完 -> 先按各单位的间隔把它们打完
	var launched := false
	for i in firing:
		if _burst_left[i] <= 0:
			continue
		_gap_cs[i] = maxi(0, _gap_cs[i] - cs)
		if _gap_cs[i] <= 0:
			_fire_unit(i, units[i])
			_burst_left[i] -= 1
			# 还有下一颗 -> 装上间隔；打完了 -> 清掉计时器
			_gap_cs[i] = _shot_gap_for(units[i]) if _burst_left[i] > 0 else 0
			launched = true
	if launched:
		return

	# 本轮已经全部打完 -> 走冷却，冷却结束就开始下一轮
	if not _volley_finished(units):
		return
	_cooldown_cs = maxi(0, _cooldown_cs - cs)
	if _cooldown_cs > 0:
		return
	_start_volley(units, firing)


## 这一轮是不是已经打完了（所有单位的待发计数都已清零）
func _volley_finished(units: Array) -> bool:
	for i in units.size():
		if i < _burst_left.size() and _burst_left[i] > 0:
			return false
	return true


## 开始一轮：给**要打的单位**装上待发计数与首个间隔。
##
## ⚠ 不在 `firing` 里的单位计数保持 0 —— 这正是"前面有敌人而后面没有时，
## 他只向前面发射豌豆，不会向后也发射"的实现方式（双向射手的要点）。
func _start_volley(units: Array, firing: Array) -> void:
	last_volley_directions.clear()
	last_throw_targets.clear()
	for i in units.size():
		_burst_left[i] = 0
		_gap_cs[i] = 0
	for i in firing:
		var shots: int = _shots_for(units[i])
		if shots <= 0:
			continue
		_burst_left[i] = shots
		_gap_cs[i] = 0            # 第一颗立刻发
		_note_started_unit(units[i])
	# ⚠ **必须在这里把冷却装上**（第 21 轮实测抓到的真 bug）：
	#   冷却的含义是"这一轮结束之后到下一轮开始之间的间隔"。
	#   第一版只在 `_reset_volley()` 里装冷却，而"这一轮打完"时冷却早就是 0 了 ——
	#   于是下一帧又满足"冷却 <= 0"，**每一帧都开一轮**、子弹无限（自测里表现为
	#   "打出来的子弹数远超预期、冷却恒为 0"）。
	_arm_cooldown()


## 重置整轮节奏（= "现在没有可打的敌人"）：装上**第一次攻击的延迟**。
##
## ── 为什么不是"一整个攻击间隔"（第 25 轮改）──────────────────
##   第 21~24 轮这里装的是 `attack_interval_cs`，于是
##   **植物要等一整个周期才会打出第一下**（实测：种下卷心菜投手后 300 厘秒才扔第一颗，
##   而敌人从第 0 帧就在射程里）。业主第 25 轮新增了
##   `PlantData.first_attack_delay_cycles`（缺省 0.5）来专门表达这件事：
##   *"在检测到敌人进入攻击范围后要间隔多久个攻击周期才会攻击这个敌人"*。
##
##   ⚠ "没有敌人"这条分支**每帧都会被调到**，于是冷却值被反复钉在
##   `first_attack_delay_cycles × 间隔` 上、不会自己往下走 —— 这正好就是
##   "**等敌人进入范围之后才开始计时**"的正确语义（而不是"种下就开始计时"）。
##   敌人一走光、后来又来一批，也会重新等这半个周期（= "检测到敌人进入"这个事件）。
func _reset_volley() -> void:
	var data = _plant.data if _plant != null else null
	if data == null:
		return
	_arm_first_attack_cooldown()
	var units: Array = _units_for_current_form(data)
	_burst_left.resize(units.size())
	_gap_cs.resize(units.size())
	for i in units.size():
		_burst_left[i] = 0
		_gap_cs[i] = 0


## 装上"**第一次攻击**之前的延迟"（第 25 轮新增）。
##
## 值 = `PlantData.first_attack_delay_cycles`（缺省 0.5）个攻击周期，
## 并且与 `_arm_cooldown()` 一样**受状态影响**（寒冷让攻击间隔 ×2 ->
## "半个周期"也跟着变长一倍，即"出手更慢"这件事在第一次攻击上也成立）。
##
## 倍率为 0 或负数时按 0 处理 = 一进范围就出手（原版 PvZ 的手感）。
func _arm_first_attack_cooldown() -> void:
	var data = _plant.data if _plant != null else null
	if data == null:
		return
	var interval: int = maxi(1, data.attack_interval_cs)
	var multiplier := EntityCondition.attack_interval_multiplier(_plant.conditions)
	if is_finite(multiplier):
		interval = maxi(1, int(round(float(data.attack_interval_cs) * multiplier)))
	var cycles: float = maxf(0.0, data.first_attack_delay_cycles)
	_cooldown_cs = maxi(0, int(round(float(interval) * cycles)))


## 按当前攻击形态给出"一轮里的单位列表"（第 26 轮起两种形态都是**字典**）：
##   平射 -> `{"row": 行偏移, "dir": 单位向量, "shots": 几颗, "gap": 间隔}`；
##   投掷 -> `{"row": 行偏移, "shots": 几颗, "gap": 间隔}`（= **预期行**，每行一个落点）。
##
## ⚠ 投掷的单位数由 `target_rows` 决定（第 26 轮），`locks_per_throw` 退化成兼容字段
##   —— 卷心菜投手缺省 `[0]`，因此仍然是"一次一个落点"，行为不变。
## ⚠ 第 27 轮起行偏移过一遍 `_effective_row_offset()`（**边路补偿**）；
##   第 28 轮起"夹到同一行的两个单位会**合成一个连发单位**"（见 `_merge_unit()`），
##   因此单位个数可能少于"行数 × 方向数"——**颗数不变**。
func _units_for_current_form(data) -> Array:
	if data.attack_form == AttackForm.LOB:
		var locks: Array = []
		var shots: int = data.lob_shots_per_lock()
		var gap: int = data.lob_shot_gap()
		for row_delta in data.target_row_offsets():
			var effective := _effective_row_offset(row_delta)
			# 投掷的单位没有方向，因此用 `Vector2.ZERO` 当"同一种落点"的键
			_merge_unit(locks, effective, Vector2.ZERO, shots, gap, effective != row_delta)
		return locks
	return _straight_units(data)


## 第 `unit` 个单位这一次要打几颗（**读单位自己带的数**，见 `_merge_unit()`）。
func _shots_for(unit: Dictionary) -> int:
	return maxi(0, int(unit.get("shots", 1)))


## 第 `unit` 个单位的"每颗之间的间隔"（同上）。
func _shot_gap_for(unit: Dictionary) -> int:
	return maxi(0, int(unit.get("gap", 0)))


## 记录"这一轮开打时的单位"（调试 / 自测用）。
##
## 平射记**方向名 + 目标行**；投掷记**落点**（落点是现算的，所以在这里取一次快照）。
## ⚠ 第 24 轮修正过投掷记的东西（以前记的是下标，看不出"朝哪扔"）；
##   第 26 轮因为方向变成了向量，平射改记**可读的方向名**（"right" / "up_right" …）。
func _note_started_unit(unit: Dictionary) -> void:
	if _plant.data.attack_form == AttackForm.LOB:
		last_throw_targets.append(_lob_target_point(int(unit["row"])))
		return
	# 连发单位带上 `xN`，这样"边路补偿把两颗并成一次连发"在读数里**看得见**
	# （第 28 轮：合并之前这里会是两条一模一样的记录）
	var shots := _shots_for(unit)
	var suffix := ("x%d" % shots) if shots > 1 else ""
	last_volley_directions.append("%s@%+d%s" % [
		Directions.name_of(unit["dir"]), int(unit["row"]), suffix])


## 发射第 `index` 个单位的这一颗（分派到平射 / 投掷）。
func _fire_unit(index: int, unit) -> void:
	if _plant.data.attack_form == AttackForm.LOB:
		_fire_lobbed(index, unit)
		return
	_fire(index, unit)


## 装载"**这一轮打完之后**到下一轮的冷却"（一个完整攻击间隔；**状态会放大它**：
## 寒冷 ×2，业主规则）。
##
## 抽成一个函数是因为它有两个调用点：出生（`_ready()`）与**一轮打完**
## （`_start_volley()` 的末尾）。两处必须是同一个算式，
## 否则就会出现"某一处忘了装冷却 -> 每帧一轮"这种 bug。
##
## ⚠ "**第一次**攻击之前的延迟"不走这里，而是 `_arm_first_attack_cooldown()`
##   （第 25 轮分开的；两者的倍率算法相同，但周期数不同）。
func _arm_cooldown() -> void:
	var data = _plant.data if _plant != null else null
	if data == null:
		return
	var interval: int = maxi(1, data.attack_interval_cs)
	var multiplier := EntityCondition.attack_interval_multiplier(_plant.conditions)
	if is_finite(multiplier):
		interval = maxi(1, int(round(float(data.attack_interval_cs) * multiplier)))
	_cooldown_cs = interval


# ---------------------------------------------------------------------------
# 发射
# ---------------------------------------------------------------------------

## 按第 `index` 个单位（`{"row": 行偏移, "dir": 单位向量}`）发射一颗**平射**子弹。
##
## 交给子弹的全部信息只有三件：
##   1. **哪份子弹数据**（伤害与命中效应都在里面；缺省是普通豌豆，见 `PlantData.bullet()`）；
##   2. **速度与出生位置**（属于发射者，业主原话）；
##   3. "我是在替谁开枪"（`source`，将来做"伤害归属"时用得上）。
##
## ⚠ 第 26 轮起方向是一个**向量**：初速度 = `方向 × 速度`（方向已在解析时归一化，
##   所以"总速度"与方向无关 —— 斜向子弹的横向分量因此比正向小），
##   出弹点 = 目标行的中心 + `方向 × shot_offset_px()`。
##   于是"上下 / 斜向"与"打别的那一行"**都不需要额外代码**。
func _fire(index: int, unit: Dictionary) -> void:
	var data = _plant.data
	# **每次发射都独立掷一次**（第 49 轮）：玉米投手 25% 改投黄油。
	# 规则只有一份（`PlantData.bullet_for_shot()`），既有植物没有这项配置时逐字不变。
	var bullet: Resource = data.bullet_for_shot(randf())
	if bullet == null:
		push_warning("植物 %s 声明了平射但没有可用的子弹数据" % str(data.id))
		return
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return
	var direction: Vector2 = unit["dir"]
	var row_delta := int(unit["row"])
	var speed: float = data.shot_speed_px_per_cs()
	var origin := _spawn_point(direction, row_delta)
	var spec := {
		# 子弹自带伤害：这里**不覆写**（业主："尽可能使用子弹默认的伤害"）
		"speed_px_per_cs": speed,
		# 飞行方向 = 初速度向量（第 22 轮统一的做法；见 Projectile 的文件头）
		"velocity_px_per_cs": direction * speed,
		"source": _plant,
	}
	manager.fire(_row_of(row_delta), origin.x, origin.y, bullet, spec)
	shots_fired += 1


# ---------------------------------------------------------------------------
# 投掷（lob）—— 第 22 轮实现（卷心菜投手）
# ---------------------------------------------------------------------------

## 投掷形态的每步推进。
##
## ── 它做什么（三步，与平射一一对应）──────────────────────────
##   1. **找落点**：`target_mode` 0 = 锁定**前方第一个敌人**（同排、在自己的右边、
##      最靠左的那只 —— 业主对卷心菜投手的要求："朝前方的第一个敌人投掷卷心菜"）；
##      1 = 落在**地面**上的一点（取默认落点距离）。
##   2. **判开火**：有落点才动手；没有就重置节奏（与平射同一条规则）。
##   3. **走齐射**：与平射**共用** `_tick_volley()` —— 投掷的单位是"落点"，
##      每个落点 `shots_per_lock` 颗、每颗间隔 `shot_gap_cs`，整轮之后走攻击间隔。
##
## ── 落点为什么要"锁定"而不是"追踪" ─────────────────────────
##   业主第 21 轮的注释已经写明了理由：追踪弹会一直跟着敌人拐弯，
##   而原版投手的"飞行路径在发出时就确定了"。因此落点在这一颗**发出的那一刻**
##   算一次、存进 `spec`，子弹飞出去之后与目标此后的移动无关。
##   这也是原版会把"僵尸将要走到的位置"算进去（提前量）的原因 ——
##   本工程暂不做那个提前量（见 `core/projectile_ballistics.gd` 的说明）。
func _tick_lobbed(cs: int) -> void:
	var units: Array = _units_for_current_form(_plant.data)
	var firing: Array = _lob_firing_locks(units)
	if firing.is_empty():
		# 没有可打的落点 -> 重置节奏（下次一有敌人就能马上扔）
		_reset_volley()
		return
	_sync_volley_arrays(units)
	_tick_volley(cs, units, firing)


## 这一轮要朝哪几个落点扔（返回的是 `units` 的**下标**）。
##
## `detect_per_range` 与平射的 `detect_per_direction` 语义完全对应：
##   true  —— 每个落点各自判断"这一个预期行上够不够得到敌人"（缺省；卷心菜投手只有
##            一个预期行，因此它就是"前方有没有敌人"这一个问题）
##   false —— 只要任意一个落点够得到敌人，就**同时**朝所有落点扔（苹果迫击炮那种：
##            三行里任意一行有敌人，三门炮就一起打）
func _lob_firing_locks(units: Array) -> Array:
	var result: Array = []
	if not _plant.data.lob_detect_per_range():
		for unit in units:
			if _lob_target_point(int(unit["row"])) != null:
				var all: Array = []
				for i in units.size():
					all.append(i)
				return all
		return result
	for i in units.size():
		if _lob_target_point(int(units[i]["row"])) != null:
			result.append(i)
	return result


## 第 `row_delta` 个**预期行**上的落点世界坐标；没有可扔的落点时返回 null。
##
## ── "预期行"（第 26 轮业主的规格）────────────────────────────
##   业主：*"投掷默认只能打到预期行的敌人（之后可能会做苹果迫击炮之类的植物……
##   所以投掷不应当限定「同一行」，而是「预期行」。不过对于卷心菜投手来说，
##   预期行就是同一行）。"*
##   因此落点所在的**行**由 `target_rows` 决定（缺省 `[0]` = 自己那一行），
##   而"这一发只能打到那一行"这件事由 `Projectile.ground_y` 落实（见 16.24 ①）。
##
## ── 怎么瞄准（第 24 轮按业主给的原版规则重做）────────────────
##   用**提前量（预判落点）**，不是追踪：
##     1. 先取敌人的**身体中心**作为"名义落点"；
##     2. 若 `lead_moving_target`（缺省 true），把落点往敌人前进的方向挪
##        **"它在这段飞行时间里会走的距离"** —— 因为飞行时间是常量（原版的 120 厘秒），
##        这一次挪动就是**一次乘法**（`ProjectileBallistics.lead_point()`）。
##   落点**只在发出的那一刻算一次**，之后与敌人此后的移动无关
##   （原版："飞行路径在发出时就确定了"，追踪弹会一直跟着敌人拐弯）。
##
##   ⚠ 第 23 轮这里用的是**不动点迭代**，因为当时的飞行时间取决于落点距离
##     （"飞行时间要看落点、落点又要看飞行时间"）。第 24 轮飞行时间变成常量，
##     循环依赖消失，迭代随之删除 —— 更简单、更便宜，也与原版一致。
##
##   "该用敌人多快的速度"完全交给敌人自己回答（见 `_enemy_lead_speed()` 与其被调方
##   `Zombie.lead_speed_px_per_cs()`），规则是原版那三条：
##   冻结/定身 -> 0；**只是被减速**或**正在啃食** -> 仍然用原速。
func _lob_target_point(row_delta: int):
	var data = _plant.data
	var launch := _lob_launch_point()
	if data.lob_target_mode() == PlantData.LOB_TARGET_GROUND:
		# 落在"地面"：本工程的地面就是那一行的行中心，因此只需要一个水平落点
		return ProjectileBallistics.default_target_point(
			launch, float(GameConstants.CELL_SIZE))
	# 锁定预期行上的敌人
	var enemy = _find_lob_enemy(row_delta)
	if enemy == null:
		if data.lob_throws_without_target():
			return ProjectileBallistics.default_target_point(
				launch, float(GameConstants.CELL_SIZE))
		return null
	# 落点 = 敌人的**身体中心**（原版用的是"防御域上边界"，也就是头/上半身；
	# 占位图形阶段所有生物都居中定位，用身体中心是同一件事的等价表达，
	# 而且它与 `Projectile.DEFAULT_ROW_TOLERANCE_PX` 那套"算不算同一行"的判据一致）。
	var aim_point: Vector2 = enemy.position
	if not data.lob_leads_moving_target():
		return aim_point
	return ProjectileBallistics.lead_point(
		aim_point, _enemy_lead_speed(enemy), data.lob_impact_haste())


## 算提前量时该按多快的水平速度算（px/厘秒，**带符号**：向左为负）。
##
## 优先问敌人自己（`lead_speed_px_per_cs()`，它实现了业主给的原版规则：
## 冻结/定身 -> 0，只是被减速或正在啃食 -> 仍然用原速）；
## 没有这个方法的替身对象（自测里的假僵尸）就退化成 0 = 不预判。
## 用 `has_method` 而不是类型判断，保持投掷行为对"敌人是什么"解耦。
func _enemy_lead_speed(enemy) -> float:
	if enemy != null and is_instance_valid(enemy) \
			and enemy.has_method("lead_speed_px_per_cs"):
		var speed: float = enemy.lead_speed_px_per_cs()
		return speed
	return 0.0


## 找出"预期行"上要锁定的敌人：那一行里**前方（自己右边）最靠左**的那只 ——
## 也就是"最先走进草坪的那只"，与平射"打最靠左那只"的选择一致。
##
## 第 26 轮起参数从"第几个落点"变成"**行偏移**"：一个预期行一个落点，
## 各自取那一行自己的最前者。苹果迫击炮因此只需要写 `target_rows = [-1, 0, 1]`。
func _find_lob_enemy(row_delta: int):
	var manager = _plant.find_zombie_manager()
	if manager == null:
		# 没有僵尸管理器（无头单测）：无法锁定敌人，交给调用方走"没有落点"的分支
		return null
	var self_x: float = _plant.position.x
	var lane_row := _row_of(row_delta)
	var best = null
	var best_x := INF
	for enemy in manager.zombies_in_row(lane_row):
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.has_method("is_alive") and not enemy.is_alive():
			continue
		var enemy_x: float = enemy.position.x
		if enemy_x <= self_x:
			continue          # 只朝**前方**扔
		if enemy_x < best_x:
			best_x = enemy_x
			best = enemy
	return best


## 投掷的**发射点**（世界坐标）。
##
## ── 业主第 24 轮的要求 ──────────────────────────────────────
##   *"子弹被投出的位置应当绑定这个投手植物抛出子弹时子弹在植物动画上的位置
##   （但目前阶段不引入美术资源，所以暂时可以不用管，而是统一设定成这个植物的
##   所在的格子的左上角的第一个像素）。"*
##
##   因此现在统一取**植物所在格子的左上角**（`grid.cell_to_world()` 返回的就是它）。
##   将来接入美术时，把这里换成"动画里出弹点的世界坐标"即可 ——
##   调用方只依赖"本函数返回一个世界坐标"，其余一行都不用改。
##
## ⚠ 与平射的 `shot_offset_px()` **有意不同**：平射是从植物外缘沿横向偏出去，
##   而投掷是"从植物头顶上方抛出去"，所以用格子的左上角而不是"中心 + 偏移"。
##   副作用（可以接受、而且更接近原版）：投掷的起点比敌人身体中心高 16 像素，
##   于是"弧顶高度"这个可调常量正好就是相对发射点的真正弧高（见弹道学文件的推导）。
##
##   没有网格时（无头自测里的替身植物）退回植物中心，行为仍然确定、不会崩。
func _lob_launch_point() -> Vector2:
	var grid_host = _plant.find_grid_host()
	if grid_host == null:
		return _plant.position
	return grid_host.grid.cell_to_world(_plant.cell.x, _plant.cell.y)


## 朝第 `row_delta` 个**预期行**扔一颗（真正的发射）。
##
## 弹道的两个初速度与重力全部来自 `core/projectile_ballistics.gd`
## —— 本函数不自己算任何物理，只把"从哪到哪 + 命中快慢"交给它。
func _fire_lobbed(index: int, unit: Dictionary) -> void:
	var data = _plant.data
	# 同上（第 49 轮）：投掷也认"每次有概率换一颗子弹"。
	var bullet: Resource = data.bullet_for_shot(randf())
	if bullet == null:
		push_warning("植物 %s 声明了投掷但没有可用的子弹数据" % str(data.id))
		return
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return
	var row_delta := int(unit["row"])
	var target = _lob_target_point(row_delta)
	if target == null:
		return
	var launch: Vector2 = _lob_launch_point()
	var ballistics: Dictionary = ProjectileBallistics.lobbed_spec(
		launch, target, data.lob_impact_haste())
	var spec: Dictionary = {
		# 子弹自带伤害：这里**不覆写**（业主："尽可能使用子弹默认的伤害"）
		"velocity_px_per_cs": ballistics["velocity_px_per_cs"],
		"gravity_px_per_cs2": ballistics["gravity_px_per_cs2"],
		"flight_time_cs": ballistics["flight_time_cs"],
		# **地面线**（第 25 轮）：抛物线的高度是假想 z 轴，命中判定只看"目标在不在
		# 这条线上"。第 26 轮起它 = **预期行**的行中心（`target_rows` 决定），
		# 因此卷心菜投手仍然只打自己那一行，而将来的苹果迫击炮可以一行一颗。
		"ground_y": _lob_ground_line_y(row_delta),
		"source": _plant,
	}
	manager.fire(_row_of(row_delta), launch.x, launch.y, bullet, spec)
	shots_fired += 1


## 投掷子弹的**地面线** = 第 `row_delta` 个预期行的行中心 y。
##
## 植物定位在格子中心，而"本行的行中心 y"就是它自己的 `position.y`；
## 行与行之间正好相差一格，因此别的行就是 `position.y + 行偏移 × 一格`。
## 见 `gameplay/entities/projectile.gd` 的 `_ground_y`：命中判定只用它，不用视觉高度。
func _lob_ground_line_y(row_delta: int) -> float:
	return _plant.position.y + float(row_delta) * float(GameConstants.CELL_SIZE)


## 投掷形态的配置摘要（调试 / 自测用）
func lobbed_config() -> Dictionary:
	if _plant == null or _plant.data == null:
		return {}
	var data = _plant.data
	return {
		"target_mode": data.lob_target_mode(),
		"target_rows": data.target_row_offsets(),
		"locks_per_throw": data.lob_locks_per_throw(),
		"detect_per_range": data.lob_detect_per_range(),
		"shots_per_lock": data.lob_shots_per_lock(),
		"shot_gap_cs": data.lob_shot_gap(),
		"impact_haste": data.lob_impact_haste(),
		"lead_moving_target": data.lob_leads_moving_target(),
		"throw_when_no_target": data.lob_throws_without_target(),
	}


# ---------------------------------------------------------------------------
# 调试
# ---------------------------------------------------------------------------

## 距离下一轮齐射还有多少厘秒（调试 / 自测用）
func cooldown_remaining_cs() -> int:
	return _cooldown_cs


## 调试显示用
func describe() -> String:
	if _plant != null and _plant.data != null and _plant.data.attack_form == AttackForm.LOB:
		return "projectile_attack(lob) cd=%d shots=%d targets=%s cfg=%s" % [
			_cooldown_cs, shots_fired, str(last_throw_targets), str(lobbed_config())]
	return "projectile_attack(straight) cd=%d shots=%d dirs=%s" % [
		_cooldown_cs, shots_fired, str(last_volley_directions)]
