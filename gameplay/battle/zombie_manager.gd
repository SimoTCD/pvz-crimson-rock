extends Node

## 僵尸的生成与推进（路线图 D1）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 生成僵尸（`spawn()`），把它们挂进战斗场景的僵尸层；
##   2. 每个物理步推进场上所有僵尸（`tick()`，1 物理步 = 1 厘秒，见 4.8）；
##   3. 维护"场上活着的僵尸"列表，供子弹找目标；
##   4. 接住 `Zombie.reached_left_edge`，**先问小推车、再判定失败**（7.2 / 13 节）。
##
## ── 明确不做的事 ────────────────────────────────────────────
##   - 不认识具体僵尸：要生成哪个僵尸一律由调用方给出 `ZombieData`；
##   - 不管波次（那是路线图 E 阶段的事）：本类只提供 "按数据生成一只" 这一个入口；
##   - 不实现失败流程本身（那是 E4），只把"问了小推车、它说不管"这个信息**上报出去**
##     （`zombie_reached_house` 信号），由将来的胜负判定决定怎么用。
##
## ── 小推车接口（13 节的预留要求）────────────────────────────
##   僵尸走到草坪最左侧时，本类按这个顺序处理（**这就是文档要求的接入点**）：
##     1. 如果注册了 `mower_handler`，调用它的 `has_mower_for_row(row)`；
##     2. 有 -> 调 `request_mower(row)`（小推车出动的具体行为将来由那个对象实现）
##        并**不上报失败**；
##     3. 没有（或没有注册 handler）-> 发出 `zombie_reached_house`，并把那只僵尸
##        标记为"已停止"（它已经不会再往前走，见 `Zombie.crossed_left_edge`）。
##   第一版没有小推车，因此 `mower_handler` 为 null，行为等价于"直接失败"（7.2）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Zombie = preload("res://gameplay/entities/zombie.gd")
const GameConstants = preload("res://core/game_constants.gd")

## 生成了一只僵尸（参数：僵尸节点、它的数据）
signal spawned(zombie, data)
## 僵尸死亡并被移除（参数：僵尸节点）
signal removed(zombie)
## **僵尸到达了房屋一侧**（草坪最左侧），且小推车没有处理它。
##
## 第一版的失败判定就用这个信号（7.2：僵尸走到草坪最左侧即失败）。
## 这里**不直接结束战斗**，因为胜负流程属于 E4；本类只负责"报告事实"。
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


func setup(grid_manager_ref, layer: Node2D, sun_energy_ref = null) -> void:
	grid_manager = grid_manager_ref
	zombie_layer = layer
	sun_energy = sun_energy_ref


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


# ---------------------------------------------------------------------------
# 回调
# ---------------------------------------------------------------------------

func _on_zombie_died(zombie) -> void:
	_zombies.erase(zombie)
	removed.emit(zombie)


## 僵尸到达草坪最左侧：**先问小推车，再决定是否上报失败**（13 节的预留接入点）。
func _on_zombie_reached_left_edge(zombie) -> void:
	if mower_handler != null and is_instance_valid(mower_handler):
		var row: int = zombie.row
		var has: bool = false
		if mower_handler.has_method("has_mower_for_row"):
			has = mower_handler.has_mower_for_row(row)
		if has:
			if mower_handler.has_method("request_mower"):
				mower_handler.request_mower(row)
			return
	# 没有小推车（或它说管不了这一行）-> 报告"僵尸进家了"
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
