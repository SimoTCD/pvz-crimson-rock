extends Node

## 僵尸的生成与推进（路线图 D1）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 生成僵尸（`spawn()`），把它们挂进战斗场景的僵尸层；
##   2. 每个物理步推进场上所有僵尸（`tick()`，1 物理步 = 1 厘秒，见 4.8）；
##   3. 维护"场上活着的僵尸"列表，供子弹找目标；
##   4. 接住 `Zombie.reached_left_edge`（= 走进**小推车区域**），顺手把小推车派出去；
##      **真正的失败判定**接的是 `Zombie.reached_house`（= 整个身体走过小推车区中线，
##      第 32 轮改判据，见 7.2 / 16.32）。
##
## ── 明确不做的事 ────────────────────────────────────────────
##   - 不认识具体僵尸：要生成哪个僵尸一律由调用方给出 `ZombieData`；
##   - 不管波次（那是路线图 E 阶段的事）：本类只提供 "按数据生成一只" 这一个入口；
##   - 不实现失败流程本身（那是 E4），只把"问了小推车、它说不管"这个信息**上报出去**
##     （`zombie_reached_house` 信号），由将来的胜负判定决定怎么用。
##
## ── 小推车 / 失败判定（13 节的预留要求；第 32 轮按业主裁定改写）──────
##   僵尸的时间线上有**两件事**，分别在两个信号里报告（第 31 轮起分开，第 32 轮定稿）：
##
##     1. `Zombie.reached_left_edge`（前缘越过草坪左边缘 = **走进小推车区域**）
##        -> **不会导致失败**。这里只顺手问一句小推车（`mower_handler`），
##           它有车就把它派出去（`request_mower`），然后**什么都不做** ——
##           这正是业主"小推车区域对僵尸可通行、无阻挡"的落点。
##     2. `Zombie.reached_house`（**整个身体走过小推车区域的中线**）
##        -> 转成 `zombie_reached_house` 上报，由战斗流程判负。
##
##   ⚠ **第 32 轮修掉的真 bug**：第 31 轮是"走到草坪左边缘 -> 先问小推车 -> 车管不了
##     就直接判负"，于是**同时有两只僵尸走进小推车区**时，第二只会在刚踏进区域的那一帧
##     就判负（车已经用掉了），玩家看到的是"僵尸一碰到小推车区、小推车都来不及开动，
##     游戏就直接结束"。现在失败判据只由几何决定（业主给的"走过一半"那条），
##     与小推车在不在**完全无关**。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Zombie = preload("res://gameplay/entities/zombie.gd")
const GameConstants = preload("res://core/game_constants.gd")

## 生成了一只僵尸（参数：僵尸节点、它的数据）
signal spawned(zombie, data)
## 僵尸死亡并被移除（参数：僵尸节点）
signal removed(zombie)
## **僵尸到达了房屋**（整个身体走过小推车区域的中线，第 32 轮改判据）。
##
## 战斗流程接到它就判负（`Battle._on_zombie_reached_house`）。参数是**那一只僵尸** ——
## 业主明确要求"游戏要告诉玩家是哪个僵尸成功走到了房屋跟前"。
signal zombie_reached_house(zombie)

var grid_manager = null
var zombie_layer: Node2D = null
## 阳光系统：冰冻生菜之类的"僵尸被冻住"不直接需要它，但僵尸死亡后的奖励类效果将来会用到；
## 目前只作为可选依赖保存（可为 null）。
var sun_energy = null

## 小推车占位（见文件头）：任何提供 `has_mower_for_row(row)` 与 `request_mower(row)`
## 的对象都可以注册进来。第一版为 null。
var mower_handler = null

var _zombies: Array[Node] = []
## 生成序号，只用于给节点起一个可读且唯一的名字
var _spawn_counter: int = 0
## 上一次见到的草坪原点。用来算"这次布局变了多少"，见 `reflow_to_layout()`。
## 初始值在 `setup()` 里取当时的实际原点（而不是 (0,0)），否则第一次重排会莫名平移。
var _last_lawn_origin := Vector2.ZERO


func setup(grid_manager_ref, layer: Node2D, sun_energy_ref = null) -> void:
	grid_manager = grid_manager_ref
	zombie_layer = layer
	sun_energy = sun_energy_ref
	if grid_manager != null and grid_manager.grid != null:
		_last_lawn_origin = grid_manager.grid.origin
	# ⚠ 网格平移 / 缩放时僵尸必须跟着走（第 19 轮修的 bug）。
	#   与种植管理器连接 `layout_changed` 是同一个理由：僵尸的位置是**绝对像素**，
	#   而草坪的原点会随基准分辨率变化（F5 / 放大倍数）。
	#   以前只有植物做了这件事，于是"页面缩放倍率调整时僵尸的位置会错位"。
	if not grid_manager.layout_changed.is_connected(_on_layout_changed):
		grid_manager.layout_changed.connect(_on_layout_changed)


## 网格布局变化：把所有僵尸**随草坪一起平移**。
##
## ── ⚠ 为什么是"加上原点位移"而不是"重算相对列坐标" ─────────────
##   第 19 轮第一版写的是"记下相对列坐标、再按新原点换算回绝对坐标"。
##   那是**错的，而且错得很隐蔽**：`layout_changed` 是网格**改完之后**才发出的，
##   所以管理器读到的 `grid.origin` 已经是**新值**。
##   于是 `column = (x - 新原点) / 格宽` 算出来的列坐标已经包含了这次位移，
##   再乘回去正好还原成原来的 x —— **重排变成了恒等变换**，
##   屏幕上看起来就是"重排根本没生效"（业主报的正是这个现象）。
##
##   正确做法：记住**上一次见到的草坪原点**，位移 = 当前 − 上一次。
##   草坪是**刚性平移**（格子尺寸是常量），所以僵尸的绝对坐标也应当平移同样的量。
##   这个"记上一次布局"的做法，任何"随布局一起移动"的实体都适用 ——
##   将来加减速带、传送门之类的东西时请照抄这个模式。
func _on_layout_changed() -> void:
	reflow_to_layout()


func reflow_to_layout() -> void:
	if grid_manager == null:
		return
	var grid = grid_manager.grid
	var delta: Vector2 = grid.origin - _last_lawn_origin
	_last_lawn_origin = grid.origin
	if delta == Vector2.ZERO:
		# 第一次调用（还没有"上一次"）或布局没变：什么都不用做
		return
	for zombie in _zombies:
		if not is_instance_valid(zombie):
			continue
		zombie.translate_with_lawn(delta)


## 僵尸当前的"相对列坐标"（以格子为单位，草坪左缘 = 0）。
##
## 保留它是因为**调试读数与自测**需要这个量（"僵尸在草坪的第几格"），
## 但它**不再**用于重排 —— 理由见 `reflow_to_layout()`。
func _column_of(zombie) -> float:
	var grid = grid_manager.grid
	var cell_w := float(GameConstants.CELL_SIZE)
	if cell_w <= 0.0:
		return 0.0
	return (float(zombie.x()) - grid.origin.x) / cell_w


## 把"相对列坐标"换算回世界坐标 x（同上：仅供读数与自测）
func _x_for_column(column: float) -> float:
	var grid = grid_manager.grid
	return grid.origin.x + column * float(GameConstants.CELL_SIZE)


# ---------------------------------------------------------------------------
# 生成
# ---------------------------------------------------------------------------

## 在 `row` 行生成一只僵尸。`x` 是**中心 x**；不传则取"草坪右边缘 + 半个身位"，
## 这样僵尸的**前缘**正好从草坪右边界外面开始走进来（观感最自然，见 D1 的验收方式）。
##
## 返回生成的僵尸节点；参数非法时返回 null（不产生任何副作用）。
func spawn(data: Resource, row: int, x: float = NAN) -> Node:
	if data == null or grid_manager == null or zombie_layer == null:
		return null
	var grid = grid_manager.grid
	if row < 0 or row >= grid.rows:
		return null

	var zombie := Zombie.new()
	_spawn_counter += 1
	zombie.name = "Zombie_%s_%d" % [str(data.id), _spawn_counter]

	# ⚠ 顺序很重要：`setup()` 必须在本行 add_child() **之前**（add_child 会立刻
	#   触发 _ready()），而坐标只能在 add_child() **之后**设（见 zombie.gd 的注释）。
	zombie.setup(data, row)
	var center_x := x
	if is_nan(center_x):
		center_x = grid.end_point().x + data.box_size().x * 0.5
	var center_y := _row_center_y(row)
	zombie.position = Vector2(center_x, center_y)
	zombie.died.connect(_on_zombie_died)
	zombie.reached_left_edge.connect(_on_zombie_reached_left_edge)
	# ⚠ **第 32 轮补上的接线**：真正的失败判据在 `reached_house` 上。
	#   第 31 轮漏了这条连接（那时失败判据挂在 `reached_left_edge` 上，看起来"能跑"），
	#   于是换成几何判据之后必须显式接上，否则**僵尸走进房屋也不会判负**。
	zombie.reached_house.connect(_on_zombie_reached_house)
	zombie_layer.add_child(zombie)
	zombie.configure_after_add(center_x, row)

	_zombies.append(zombie)
	spawned.emit(zombie, data)
	return zombie


## 某一行的纵向中心（用网格算，因此换关卡行数 / 换基准分辨率都自动跟着走）
func _row_center_y(row: int) -> float:
	var grid = grid_manager.grid
	return grid.cell_center(0, row).y


# ---------------------------------------------------------------------------
# 推进
# ---------------------------------------------------------------------------

## 由 Battle 每个物理步调用一次
func tick(cs: int = 1) -> void:
	if cs <= 0 or _zombies.is_empty():
		return
	# 复制一份再遍历：僵尸死亡时会在回调里改 _zombies
	for zombie in _zombies.duplicate():
		if is_instance_valid(zombie):
			zombie.advance(cs, grid_manager)
	_prune()


## 清掉已经死掉 / 已被释放的引用
func _prune() -> void:
	var alive: Array[Node] = []
	for zombie in _zombies:
		if is_instance_valid(zombie) and zombie.is_alive():
			alive.append(zombie)
	_zombies = alive


# ---------------------------------------------------------------------------
# 查询（子弹找目标用）
# ---------------------------------------------------------------------------

func zombies() -> Array[Node]:
	return _zombies


func count() -> int:
	return _zombies.size()


## 某一行的活僵尸（子弹每步都会问，因此保持简单直接）
func zombies_in_row(row: int) -> Array[Node]:
	var result: Array[Node] = []
	for zombie in _zombies:
		if is_instance_valid(zombie) and zombie.is_alive() and zombie.row == row:
			result.append(zombie)
	return result


## 某一行的活僵尸里**最靠左**的那只的中心 x（没有则返回 INF）。
## 供植物的"这一行前方有没有敌人"判定使用（原版豌豆射手只在有敌人时才动）。
func leftmost_x_in_row(row: int) -> float:
	var best := INF
	for zombie in _zombies:
		if is_instance_valid(zombie) and zombie.is_alive() and zombie.row == row:
			best = minf(best, zombie.x())
	return best


## 调试用：清掉场上所有僵尸
func clear_all() -> void:
	for zombie in _zombies.duplicate():
		if is_instance_valid(zombie):
			zombie.queue_free()
	_zombies.clear()


## **调试用：直接杀死场上所有僵尸**（第 63 轮新增，`Backspace` 键用）。
##
## ── 它与 `clear_all()` 的分工 ─────────────────────────────────
##   `clear_all()` 是**直接消失**（`queue_free`）：不播死亡演出、不发 `died`。
##   本函数是**真的杀死**（走 `Zombie.kill()`）：播死亡演出、发 `died` 信号。
##
## ⚠ **为什么"杀死"更重要**：波次管理器靠 `died` 信号把僵尸从"本波名单"里摘掉
##   （见 `WaveDirector.forget_zombie()` 的说明）。用 `clear_all()` 清场的话，
##   名单里会留下一串已释放的引用 —— `is_instance_valid()` 能挡住结果算错，
##   但读数是脏的，而且"剩余生命值"这类统计会被拖偏。
##   业主第 63 轮的要求原文：*"新增 `Backspace`（直接杀死场上所有僵尸）"*。
##
## 返回杀掉的只数。
func kill_all() -> int:
	var killed := 0
	for zombie in _zombies.duplicate():
		if not is_instance_valid(zombie):
			continue
		if not zombie.has_method("kill"):
			continue
		if not bool(zombie.is_alive()):
			continue
		zombie.kill()
		killed += 1
	# ⚠ 不在这里 `_zombies.clear()`：每只僵尸的 `died` 回调会自己把它摘掉
	#   （`_on_zombie_died()` 里 `_zombies.erase(zombie)`）。
	#   这里主动清空反而会让"刚死掉的那只"漏掉 `removed` 信号。
	return killed


## **瞬间移除**一只僵尸（第 43 轮续新增）。
##
## ── 它与 `kill()` / `clear_all()` 的分工 ────────────────────────
##   开场演出要在迷雾区里**真的**摆出这一关会出的僵尸（业主：*"应当在开场动画之前
##   就已经被生成到场上"*），等正式开始游戏、迷雾出现、玩家看不见它们之后再
##   *"被瞬间直接移除"*。
##
##   因此这条路**不播死亡演出、不掉叶绿素、不记账**（它不是一次击杀），只是把它
##   从场上与名单里拿掉 —— 与 `clear_all()` 的唯一区别是它只针对一只、并且会发
##   `removed` 信号（让订阅者知道"这一只没了"）。
func remove_instantly(zombie) -> void:
	if zombie == null:
		return
	_zombies.erase(zombie)
	removed.emit(zombie)
	if is_instance_valid(zombie):
		zombie.queue_free()


# ---------------------------------------------------------------------------
# 回调
# ---------------------------------------------------------------------------

func _on_zombie_died(zombie) -> void:
	_zombies.erase(zombie)
	removed.emit(zombie)


## 僵尸**走进小推车区域**：顺手把小推车派出去，**不判负**（第 32 轮）。
##
## ⚠ 本函数**故意不返回失败**：小推车区域可通行（业主第 31 轮），而"进家"由
##   `_on_zombie_reached_house()` 按几何单独判定（业主第 32 轮）。
##   小推车真的能压死它时，它连中线都走不到。
func _on_zombie_reached_left_edge(zombie) -> void:
	if mower_handler == null or not is_instance_valid(mower_handler):
		return
	var row: int = zombie.row
	var has: bool = false
	if mower_handler.has_method("has_mower_for_row"):
		has = mower_handler.has_mower_for_row(row)
	if has and mower_handler.has_method("request_mower"):
		# 兜底：正常情况下小推车早就因为"僵尸进通道"自己启动了（见 MowerManager.tick）
		mower_handler.request_mower(row)


## 僵尸**成功入侵房屋** -> 上报，由战斗流程判负（参数就是那一只僵尸）。
func _on_zombie_reached_house(zombie) -> void:
	zombie_reached_house.emit(zombie)


# ---------------------------------------------------------------------------
# 调试
# ---------------------------------------------------------------------------

func describe() -> String:
	var parts := PackedStringArray()
	for zombie in _zombies:
		if is_instance_valid(zombie):
			parts.append(zombie.describe())
	return "zombies=%d{%s}" % [_zombies.size(), "; ".join(parts)]
