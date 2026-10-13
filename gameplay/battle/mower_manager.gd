extends Node2D

## **小推车的管理者**（第 31 轮新增）：把业主给的"三个模式 + 触发规则"串起来。
##
## ── 规则（业主要点的实现落点）──────────────────────────────
##
## | 业主的话 | 落在这里 |
## |---|---|
## | 开局待机、位于区域正中间 | `_ready()` -> `mower.reset()`（纵向 = 整条草坪的中点，**不是某一行**） |
## | 最左 3 竖列内有僵尸 -> 警戒 | `_nearest_threat()`：找"前缘进了最左 3 列"里最靠左的那只 |
## | 警戒时实时跟随"离房屋最近"的僵尸所在行 | 每步都重算（"实时"= 每物理步），调 `mower.go_alert(row)` |
## | 那些僵尸没了 -> 解除警戒、极快回正中 | 找不到威胁 -> `mower.go_idle()` |
## | 有僵尸走进小推车区域 -> 立即触发（无论什么模式） | `_first_intruder()`：前缘越过草坪左边缘的那一只 |
## | 启动后沿这一行向右冲、压死沿途僵尸、出屏消失 | `LawnMower.tick()` 的冲刺分支 |
## | 一经使用不再恢复、每关只有一个 | `used` 之后不再 `launch()`；`reset()` 是"将来解锁恢复手段"的接口 |
##
## ── 为什么"警戒"与"启动"要分成两个查询 ──────────────────────
##   两者的判据不同（一个是"进了最左 3 列"、一个是"进了小推车通道"），
##   而且**启动的优先级更高**：僵尸已经走进通道时，即使它还没进最左 3 列
##   （通道在草坪之外，严格说不属于"列"），也必须立即启动。
##
## ── 它也负责"小推车区域可通行"这件事的**另一半** ──────────────
##   僵尸侧只管"走到草坪左边缘就上报"（`Zombie.reached_left_edge`），
##   本类收到后**什么都不做**（不拦人、不杀它）—— 这正是"可通行、无阻挡"。
##   真正拦人的是**房屋边缘**（`Zombie.reached_house`），那由战斗流程判负。
##
## 实现约定：不使用 class_name，一律通过
##   const MowerManager = preload("res://gameplay/battle/mower_manager.gd")
## 引用。

const GameConstants = preload("res://core/game_constants.gd")
const LawnMower = preload("res://gameplay/entities/lawn_mower.gd")

## 小推车进入了警戒模式（参数：目标行）
signal alerted(row: int)
## 小推车启动了（参数：目标行）
signal launched(row: int)
## 小推车压死了一只僵尸（参数：僵尸节点）
signal zombie_crushed(zombie)
## 本关的小推车已经用掉并且冲出了屏幕
signal mower_used_up()

## **警戒范围**：最接近房屋的**这么多竖列**（业主："最接近房屋的（也就是最左边的）3 竖列范围"）
const ALERT_COLUMNS := 3

## 当前的小推车（本作每关只有一辆）
var mower = null
## 它所在的容器（由 `setup()` 传入）
var _layer: Node2D = null
var _grid_host = null
## 僵尸管理器（要实时问它"场上有哪些僵尸"）
var _zombie_manager = null


## 由 Battle 调用。`layer` 是小推车层的容器（传 null 时**用自己**当容器，见下）。
func setup(grid_host, layer: Node2D, zombie_manager) -> void:
	_grid_host = grid_host
	# ⚠ `layer` 传 null 时**用自己当容器**（本类本身就是 Node2D）。
	#
	#   为什么要有这条兜底：第 31 轮的自测里就踩过 —— 当初传 null 之后
	#   `setup()` 直接 `return`，于是"小推车根本没被创建"，而所有断言
	#   都在对一个 null 取属性（Godot 对 null 的属性访问**不崩**、
	#   只打印一条 SCRIPT ERROR，于是**测试看起来是绿的**）。
	#   宁可"退化但仍能用"，也不要"安静地什么都不做"（第 4.8 条的同类教训）。
	_layer = layer if layer != null else self
	_zombie_manager = zombie_manager
	if _grid_host == null:
		push_error("[mower] setup() 没拿到 grid_host，小推车不会创建")
		return
	if mower == null:
		mower = LawnMower.new()
		mower.name = "LawnMower"
		mower.setup(_grid_host)
		mower.zombie_crushed.connect(_on_zombie_crushed)
		mower.exited.connect(_on_mower_exited)
		_layer.add_child(mower)
		# ⚠ `reset()` 必须在 `add_child()` **之后**：`_ready()` 里才建好占位图形，
		#   而 `reset()` 会写 `_visual` 的颜色（详见 lawn_mower.gd 的 `_ready()`）。
		mower.reset()
	else:
		mower.reset()
	# 草坪尺寸变了（换分辨率 / F5）要重新摆一次 —— 通道位置是从网格算出来的
	if not _grid_host.layout_changed.is_connected(_on_layout_changed):
		_grid_host.layout_changed.connect(_on_layout_changed)


func _on_layout_changed() -> void:
	if mower != null && is_instance_valid(mower) && !mower.used:
		mower.reset()


## **由 Battle 在"布局配置完成之后"调用**（`_apply_layout()` 的末尾）。
##
## ── ⚠ 为什么必须单独有这一步（第 31 轮实机截图抓到的真 bug）────────
##   `setup()` 是在 `Battle._build_nodes()` 里被调的，而**那一刻网格还没有 origin**
##   —— 真正的 origin 由 `_apply_layout()` 里的 `grid_manager.configure()` 写进去。
##   于是 `setup()` 里那次 `reset()` 把车的坐标算成了 `(-16, 0)`：
##   **停在屏幕左上角之外**，实机截图里草坪左侧那一格是空的（看不见车）。
##
##   所以职责拆开：`setup()` 只负责**把车建出来**，位置留到布局配好之后再摆。
##   这是本工程的老教训（第 12 轮"占位样例被摆到屏幕外"是同一个根因）：
##   **凡是要读网格坐标的东西，都不能在 `configure()` 之前定位置。**
##
## ⚠ 它也是"换分辨率 / F5"之后重新摆正的入口（`_on_layout_changed` 处理平移）。
func on_layout_ready() -> void:
	if mower != null && is_instance_valid(mower):
		mower.reset()


## 由 Battle 每个物理步调用一次（参数是厘秒数）。
func tick(cs: int) -> void:
	if mower == null || !is_instance_valid(mower):
		return
	var zombies: Array = _zombies()
	# ── 启动的优先级最高：有僵尸进了通道就立刻触发 ──────────────
	if !mower.used:
		var intruder = _first_intruder(zombies)
		if intruder != null:
			var row: int = intruder.row
			if mower.launch(row):
				launched.emit(row)
				print("[mower] 启动：第 %d 行（僵尸前缘 %.1f，通道右界 %.1f）" % [
					row, intruder.front_x(), _lane_right_x()])
	mower.tick(cs, zombies)
	# ── 警戒 / 待机 ────────────────────────────────────────────
	if mower.used || mower.is_gone():
		return
	var threat = _nearest_threat(zombies)
	if threat != null:
		if mower.mode != LawnMower.MODE_ALERT:
			alerted.emit(threat.row)
		mower.go_alert(threat.row)
	else:
		mower.go_idle()


## 本关的小推车还能用吗（战斗流程判负前会问这个）
func has_mower() -> bool:
	return mower != null && is_instance_valid(mower) && !mower.used && !mower.is_gone()


## **"这一行有小推车吗"**（`ZombieManager` 的接口，7.2 的接入点要问它）。
##
## ⚠ 本作只有**一辆**车、由所有行共用（7.1 已确认，类似 PvZ3），因此这里的判据
## 与行号无关：只要车还在、还没被用掉，它就"管得了任何一行"。
func has_mower_for_row(_row: int) -> bool:
	return has_mower()


## **"把这一行的小推车派出去"**（`ZombieManager` 的接口）。
##
## 正常流程里车早就因为"僵尸进入通道"而自己启动了（见 `tick()`），
## 本函数是**兜底**：万一有僵尸因为某种原因直接走到了左边缘
## （例如启动判定被跳过、或将来加了瞬移类敌人），这里补一脚。
func request_mower(row: int) -> void:
	if !has_mower():
		return
	if mower.launch(row):
		launched.emit(row)


## 强制让僵尸通行（业主："小推车区域对僵尸来说应该是可通行、无阻挡的"）——
## 本管理器**故意什么都不做**：它只观察，不拦人。
##
## 保留这个函数是为了让"可通行"这件事在代码里有一个**看得见的落点**：
## 僵尸上报 `reached_left_edge` 时，战斗场景连到这个空实现上，
## 后人读代码时不会误以为"这里应该做点什么"。
func on_zombie_entered_lane(_zombie) -> void:
	pass


## 重玩本关：把小推车放回去（业主："目前先不做割草机恢复的功能，
## 只是不要写死它" —— 因此恢复与否是**调用方**的决定）。
func reset() -> void:
	if mower != null && is_instance_valid(mower):
		mower.reset()


# ---------------------------------------------------------------------------
# 查询
# ---------------------------------------------------------------------------

func _zombies() -> Array:
	if _zombie_manager == null:
		return []
	return _zombie_manager.zombies()


## 小推车通道的右边界 = 草坪左边缘
func _lane_right_x() -> float:
	if _grid_host == null:
		return 0.0
	return _grid_host.grid.origin.x


## 最左 `ALERT_COLUMNS` 列的"最多到第几列"（含），以及警戒的横向阈值
##
## 判据是**僵尸的前缘**（左边缘）进了最左 3 列 —— 用前缘而不是中心，
## 与"啃到哪一格"用同一个口径（见 zombie.gd 的说明）。
func _alert_right_x() -> float:
	if _grid_host == null:
		return 0.0
	var origin: Vector2 = _grid_host.grid.origin
	return origin.x + float(ALERT_COLUMNS * GameConstants.CELL_SIZE)


## **离房屋最近**（最靠左）的那只"已经进入最左 3 列"的僵尸；没有则 null。
##
## ⚠ "离房屋最近"= 前缘 x 最小的那一只（与"最靠左"同义，因为房屋在最左边）。
func _nearest_threat(zombies: Array):
	var threshold := _alert_right_x()
	var best = null
	for zombie in zombies:
		if zombie == null || !is_instance_valid(zombie) || !zombie.is_alive():
			continue
		if zombie.front_x() > threshold:
			continue
		if best == null || zombie.front_x() < best.front_x():
			best = zombie
	return best


## **第一只进入小推车区域的僵尸**（前缘越过草坪左边缘）；没有则 null。
##
## 业主："如果有僵尸走到了割草机区域，那么割草机无论处于什么模式，它都会立即被触发"。
## 有多只同时进入时取**前缘最靠左**的那一只（也就是最先进入的那一只）。
func _first_intruder(zombies: Array):
	var lane_right := _lane_right_x()
	var best = null
	for zombie in zombies:
		if zombie == null || !is_instance_valid(zombie) || !zombie.is_alive():
			continue
		if zombie.front_x() > lane_right:
			continue
		if best == null || zombie.front_x() < best.front_x():
			best = zombie
	return best


func _on_zombie_crushed(zombie) -> void:
	zombie_crushed.emit(zombie)


func _on_mower_exited() -> void:
	print("[mower] 已冲出屏幕，本关不再有小推车")
	mower_used_up.emit()


# ---------------------------------------------------------------------------
# 调试读数
# ---------------------------------------------------------------------------

func describe() -> String:
	if mower == null || !is_instance_valid(mower):
		return "mower: (none)"
	return "mower: " + mower.describe()
