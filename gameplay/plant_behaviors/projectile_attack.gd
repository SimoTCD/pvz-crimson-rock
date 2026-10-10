extends Node

## **通用"发射子弹"行为**：按植物自己声明的"发射形式"开枪
## （路线图 D4；第 17 轮按新的子弹模型重做；第 21 轮改为**完全由数据驱动发射形式**）。
##
## ── 为什么只有一个模块（两种形态都在这里）──────────────────
##   业主第 21 轮："我希望的是，植物自己定义自己发射什么子弹……子弹发射的形式。"
##   发射形式已经由 `attack_form` + `projectile_attack`（都在 `PlantData` 上）**声明**了，
##   行为层再分两个**开关**就是多余的（`.tres` 里多写一个名字，而该走哪条路数据已经说清）。
##   因此本模块按 `attack_form` 分派：平射走 `_tick_straight()`，
##   投掷走 `_tick_lobbed()`（**本期只声明、未实现功能**，业主明确允许）。
##
## ── 这个文件为什么通用 ──────────────────────────────────────
##   它**不认植物 id**，也**不碰伤害**：伤害与命中效应全在子弹里
##   （业主第 17 轮："寒冰射手只负责射出子弹本身"）。
##   因此双向射手与星星果**不需要各自的专用脚本**，只是 `.tres` 里写的配置不同。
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
## ── 它在什么条件下才发射（原版行为）──────────────────────────
##   只在"某个方向上有敌人"时才动。每步问 `ZombieManager` 那一行最靠左的敌人 x。
##   敌人走光后**重置节奏**，这样不会攒着一个"已经转好的冷却"。
##    ⚠ 这是本实现的选择（文档没规定），已登记为待确认（见 16.15 ⑩）。
##
## ── 状态的影响（第 17 轮规则）───────────────────────────────
##   **寒冷让攻击间隔 ×2**（业主规则），由 `core/entity_status.gd` 统一提供倍率。
##   而**冻结直接禁止一切常规行为**（`can_act()` 为 false），本模块整块跳过。
##
## ── 一轮齐射的结构 ──────────────────────────────────────────
##   "一轮"= 每个方向各自把自己那次要发的几颗打完，然后进入 `attack_interval_cs`
##   的冷却，再开始下一轮。
##   实现用"每个方向一个待发计数 + 一个整数计时器"（数组下标 = 方向下标），
##   不用协程：物理步驱动的游戏里这样最稳、也最好做断言。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const EntityStatus = preload("res://core/entity_status.gd")
const AttackForm = preload("res://core/attack_form.gd")

## 每个方向"这一轮还剩几颗没打出去"
var _burst_left: Array[int] = []
## 每个方向"距离下一颗还有多少厘秒"
var _gap_cs: Array[int] = []
## 距离**下一轮**开始还有多少厘秒
var _cooldown_cs: int = 0
## 本模块一共发射了几颗（调试 / 自测用）
var shots_fired: int = 0
## 最近一次齐射里，实际发射了哪几个方向（调试 / 自测用）
var last_volley_directions: Array[int] = []
## 投掷形态是否已经提醒过"未实现"（免得每帧刷屏）
var _lob_warned: bool = false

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
	if not EntityStatus.can_act(_plant.status):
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
	var data = _plant.data
	var directions: Array = data.line_directions()
	var firing := _directions_to_fire(directions)
	if firing.is_empty():
		# 没有可打的方向 -> 重置节奏（下次一有敌人就能马上开枪）
		_reset_volley()
		return

	_sync_volley_arrays(directions)
	_tick_volley(cs, directions, firing)


# ---------------------------------------------------------------------------
# 齐射推进
# ---------------------------------------------------------------------------

## 这一轮要不要开枪、朝哪些方向开枪。`firing` 里放的是 `directions` 的**下标**。
##
## 两种侦测模式（`detect_per_direction`）：
##   true  —— 每个方向各自判断（双向射手的正确行为）
##   false —— 只要**任意**方向有敌人，就把**所有**方向都算进来（星星果的行为）
func _directions_to_fire(directions: Array) -> Array:
	var data = _plant.data
	if not data.line_detect_per_direction():
		for direction in directions:
			if _has_target(direction):
				# 任意方向有敌人 -> 全部方向一起打
				var all: Array = []
				for i in directions.size():
					all.append(i)
				return all
		return []
	var result: Array = []
	for i in directions.size():
		if _has_target(directions[i]):
			result.append(i)
	return result


## 某个方向上有没有活着的敌人。
##
## 只看**水平**方向（+1 = 自己右边、-1 = 自己左边）：本期子弹只能水平飞
## （见文件头"只实现水平方向"）。上下与斜向一律返回 false，
## 因此写了那些方向的植物在调试读数里表现为"从不发射"，而不是乱飞。
func _has_target(direction: int) -> bool:
	if direction != 1 and direction != -1:
		return false
	var manager = _plant.find_zombie_manager()
	if manager == null:
		# 没有僵尸管理器（无头单测）时**视为有目标**，这样平射行为可以被独立测试。
		return true
	var self_x: float = _plant.position.x
	# ⚠ 这里曾经有一个**真 bug**（第 21 轮自测抓到的）：
	#   第一版对 "+1（前）"用 `leftmost_x_in_row()` —— **最靠左**的那只敌人。
	#   那在"敌人只会从右边来"的单向时代是对的，双向射手一出现就错了：
	#   只要**身后**有一只敌人（它就是这一行最靠左的），`leftmost > self_x` 就是 false，
	#   于是"前方明明有敌人却不开枪"。
	#   正确判据是"**这一行有没有任意一只敌人位于我那个方向**"，所以遍历整行。
	for enemy in manager.zombies_in_row(_plant.cell.y):
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.has_method("is_alive") and not enemy.is_alive():
			continue
		var enemy_x: float = enemy.position.x
		if direction > 0 and enemy_x > self_x:
			return true
		if direction < 0 and enemy_x < self_x:
			return true
	return false


## 让 `_burst_left` / `_gap_cs` 的长度跟上方向数量（方向列表在运行期可变）
func _sync_volley_arrays(directions: Array) -> void:
	while _burst_left.size() < directions.size():
		_burst_left.append(0)
		_gap_cs.append(0)


## 推进一轮齐射。返回是否发生了发射（调试用）。
func _tick_volley(cs: int, directions: Array, firing: Array) -> void:
	var data = _plant.data
	# 还有子弹没打完 -> 先按各方向的间隔把它们打完
	var launched := false
	for i in firing:
		if _burst_left[i] <= 0:
			continue
		_gap_cs[i] = maxi(0, _gap_cs[i] - cs)
		if _gap_cs[i] <= 0:
			_fire(i, directions[i])
			_burst_left[i] -= 1
			# 还有下一颗 -> 装上间隔；打完了 -> 清掉计时器
			_gap_cs[i] = data.line_shot_gap_for(i) if _burst_left[i] > 0 else 0
			launched = true
	if launched:
		return

	# 本轮已经全部打完 -> 走冷却，冷却结束就开始下一轮
	if not _volley_finished(directions):
		return
	_cooldown_cs = maxi(0, _cooldown_cs - cs)
	if _cooldown_cs > 0:
		return
	_start_volley(directions, firing)


## 这一轮是不是已经打完了（所有方向的待发计数都已清零）
func _volley_finished(directions: Array) -> bool:
	for i in directions.size():
		if i < _burst_left.size() and _burst_left[i] > 0:
			return false
	return true


## 开始一轮：给**要打的方向**装上待发计数与首个间隔。
##
## ⚠ 不在 `firing` 里的方向计数保持 0 —— 这正是"前面有敌人而后面没有时，
## 他只向前面发射豌豆，不会向后也发射"的实现方式（双向射手的要点）。
func _start_volley(directions: Array, firing: Array) -> void:
	var data = _plant.data
	last_volley_directions.clear()
	for i in directions.size():
		_burst_left[i] = 0
		_gap_cs[i] = 0
	for i in firing:
		var shots: int = data.line_shots_for(i)
		if shots <= 0:
			continue
		_burst_left[i] = shots
		_gap_cs[i] = 0            # 第一颗立刻发
		last_volley_directions.append(directions[i])
	# ⚠ **必须在这里把冷却装上**（第 21 轮实测抓到的真 bug）：
	#   冷却的含义是"这一轮结束之后到下一轮开始之间的间隔"。
	#   第一版只在 `_reset_volley()` 里装冷却，而"这一轮打完"时冷却早就是 0 了 ——
	#   于是下一帧又满足"冷却 <= 0"，**每一帧都开一轮**、子弹无限（自测里表现为
	#   "打出来的子弹数远超预期、冷却恒为 0"）。
	_arm_cooldown()


## 重置整轮节奏（并**按状态放大攻击间隔**：寒冷 ×2，业主规则）。
func _reset_volley() -> void:
	var data = _plant.data if _plant != null else null
	if data == null:
		return
	_arm_cooldown()
	var directions: Array = data.line_directions()
	_burst_left.resize(directions.size())
	_gap_cs.resize(directions.size())
	for i in directions.size():
		_burst_left[i] = 0
		_gap_cs[i] = 0


## 装载"下一轮之前的冷却"（**攻击间隔会被状态放大**：寒冷 ×2，业主规则）。
##
## 抽成一个函数是因为它有两个调用点：出生 / 重置（`_reset_volley`）与
## **一轮打完**（`_start_volley` 的末尾）。两处必须是同一个算式，
## 否则就会出现"某一处忘了装冷却 -> 每帧一轮"这种 bug。
func _arm_cooldown() -> void:
	var data = _plant.data if _plant != null else null
	if data == null:
		return
	var interval: int = maxi(1, data.attack_interval_cs)
	var multiplier := EntityStatus.attack_interval_multiplier(_plant.status)
	if is_finite(multiplier):
		interval = maxi(1, int(round(float(data.attack_interval_cs) * multiplier)))
	_cooldown_cs = interval


# ---------------------------------------------------------------------------
# 发射
# ---------------------------------------------------------------------------

## 朝第 `index` 个方向发射一颗。
##
## 交给子弹的全部信息只有三件：
##   1. **哪份子弹数据**（伤害与命中效应都在里面；缺省是普通豌豆，见 `PlantData.bullet()`）；
##   2. **速度与出生位置**（属于发射者，业主原话）；
##   3. "我是在替谁开枪"（`source`，将来做"伤害归属"时用得上）。
##
## ⚠ 子弹的**飞行方向**目前由 `direction` 只控制出生点偏移（前方偏右、后方偏左），
##   而 `Projectile` 本身只会朝右飞。因此 `-1` 方向的子弹目前会朝右飞出去
##   —— **这是已知的未实现**（见设计文档 16.20 的待办：需要给 Projectile 加 direction）。
##   本期把它做出来是为了让**数据结构与调度**先对，双向射手要能"分别侦测、分别发射"。
func _fire(index: int, direction: int) -> void:
	var data = _plant.data
	var bullet: Resource = data.bullet()
	if bullet == null:
		push_warning("植物 %s 声明了平射但没有可用的子弹数据" % str(data.id))
		return
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return
	var offset: float = data.shot_offset_px() * float(direction)
	var spec := {
		# 子弹自带伤害：这里**不覆写**（业主："尽可能使用子弹默认的伤害"）
		"speed_px_per_cs": data.shot_speed_px_per_cs(),
		"source": _plant,
	}
	manager.fire(_plant.cell.y, _plant.position.x + offset, _plant.position.y,
		bullet, spec)
	shots_fired += 1


# ---------------------------------------------------------------------------
# 投掷（lob）—— 本期**只声明、不实现功能**（业主明确允许）
# ---------------------------------------------------------------------------

## 投掷形态的每步推进。
##
## ── 为什么现在什么都不做 ────────────────────────────────────
##   业主第 21 轮：*"如果是投掷（以下内容可以暂时不用实现具体功能，
##   而是先把变量声明了）：……"*
##   因此本期只把**变量与结构**定下来（`PlantData.projectile_attack` 的
##   `target_mode` / `locks_per_throw` / `detect_per_range` / `shots_per_lock` /
##   `shot_gap_cs` / `speed_x_multiplier` / `speed_y_multiplier`），
##   并在这里留下"接手点"，让下一轮实现时不必再动数据结构。
##
## ── 实现它时需要补的两件事（写给下一轮）──────────────────────
##   1. **落点**：`target_mode` 0 = 锁定敌人（跟踪），1 = 落在某个地面点。
##      前者要"锁定瞬间记下目标位置"，否则追踪弹会一直跟着敌人拐弯；
##      后者需要一个"这一格/这一点的世界坐标"。
##   2. **抛物线的两个初速度**：业主明确"**使用一套相同的公式**去分别计算
##      横坐标初速度和纵坐标初速度"，变量只提供倍率 ——
##      也就是先按"到落点的水平距离 / 垂直落差 + 飞行时间"算出基准速度，
##      再分别乘 `speed_x_multiplier` / `speed_y_multiplier`。
##      因此 `Projectile` 需要支持"两个方向的初速度 + 重力"，**目前它只会水平飞**。
##
## 现在只做一件事：发出**一次**明确的警告，让"配了投掷却没反应"能被看见，
## 而不是安静地什么都不发生（那种情况最难查）。
func _tick_lobbed(_cs: int) -> void:
	if _lob_warned:
		return
	_lob_warned = true
	var id_text := str(_plant.data.id) if _plant != null and _plant.data != null else "?"
	push_warning("植物 %s 配的是投掷形态（lob），但投掷本期只声明了变量、尚未实现功能"
		% id_text)


## 投掷形态的配置摘要（调试 / 自测用；即使未实现也能看出"声明了什么"）
func lobbed_config() -> Dictionary:
	if _plant == null or _plant.data == null:
		return {}
	var config: Dictionary = _plant.data.projectile_attack
	return {
		"target_mode": int(config.get("target_mode", 0)),
		"locks_per_throw": maxi(1, int(config.get("locks_per_throw", 1))),
		"detect_per_range": bool(config.get("detect_per_range", true)),
		"shots_per_lock": maxi(1, int(config.get("shots_per_lock", 1))),
		"shot_gap_cs": maxi(0, int(config.get("shot_gap_cs", 0))),
		"speed_x_multiplier": float(config.get("speed_x_multiplier", 1.0)),
		"speed_y_multiplier": float(config.get("speed_y_multiplier", 1.0)),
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
		return "projectile_attack(lob, declared-only) %s" % str(lobbed_config())
	return "projectile_attack(straight) cd=%d shots=%d dirs=%s" % [
		_cooldown_cs, shots_fired, str(last_volley_directions)]
