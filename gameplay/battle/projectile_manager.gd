extends Node

## 子弹的生成与推进（路线图 D4）。
##
## ── 职责 ────────────────────────────────────────────────────
##   1. 按"发射者给出的参数"生成子弹（`fire()`）；
##   2. 每个物理步推进场上所有子弹（`tick()`，1 物理步 = 1 厘秒，见 4.8）；
##   3. 为每发子弹筛出**它可能打到的敌人**交给它做命中判定（子弹自己不查网格）。
##      **平射**给的是"同一行"的活僵尸（第 16 轮起如此）；
##      **投掷（第 22 轮）**给的是"场上全部"活僵尸 —— 因为抛物线会跨行，
##      该由子弹自己按纵向位置筛（见 `Projectile.is_lobbed()`）。
##
## ── 为什么目标由管理器筛，而不是让子弹自己找 ─────────────────
##   子弹因此不需要持有 GridManager / 僵尸管理器，可测性最好（无头测试里可以
##   直接喂一个假的僵尸数组）。同一行的筛选只做一次，也比每发子弹各查一遍省。
##
## ── 明确不做的事 ────────────────────────────────────────────
##   不认识具体植物（数据由调用方组装成 spec 字典）、不管攻击节奏（那是
##   `gameplay/plant_behaviors/projectile_attack.gd` 的事）、不处理范围形态。
##   投掷的**弹道**也不在这里算：调用方把两个初速度与重力放进 spec（算法在
##   `core/projectile_ballistics.gd`），本类只负责"把 spec 交给子弹"。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const Projectile = preload("res://gameplay/entities/projectile.gd")
## 换算"相对列坐标"时要用格子尺寸（运行时是常量，见 core/grid.gd）
const GameConstants = preload("res://core/game_constants.gd")

## 发射了一发子弹（参数：子弹节点、它所在的行）
signal fired(projectile, row)

var grid_manager = null
var projectile_layer: Node2D = null
## 目标来源：需要提供 `zombies_in_row(row) -> Array`
var zombie_manager = null

var _projectiles: Array[Node] = []
var _counter: int = 0
## 上一次见到的草坪原点（与 ZombieManager 同一套做法，见 `reflow_to_layout()`）
var _last_lawn_origin := Vector2.ZERO


func setup(grid_manager_ref, layer: Node2D, zombie_manager_ref) -> void:
	grid_manager = grid_manager_ref
	projectile_layer = layer
	zombie_manager = zombie_manager_ref
	if grid_manager != null and grid_manager.grid != null:
		_last_lawn_origin = grid_manager.grid.origin
	# ⚠ 网格平移 / 缩放时飞行中的子弹必须跟着走（第 19 轮修的 bug）。
	#   与僵尸管理器同一个理由：子弹的 x 是自己飞出来的绝对像素值。
	if not grid_manager.layout_changed.is_connected(_on_layout_changed):
		grid_manager.layout_changed.connect(_on_layout_changed)


## 网格布局变化：把飞行中的子弹**随草坪一起平移**。
##
## ⚠ 与僵尸管理器用**同一套**做法（"记上一次草坪原点、取差值"），
##   理由见 `ZombieManager.reflow_to_layout()`：`layout_changed` 是网格改完**之后**
##   才发出的，所以"按新原点重算相对列坐标"会退化成恒等变换、什么都不动。
##   两处必须保持一致 —— 以后再有"随布局移动"的实体，请照这个模式写。
func _on_layout_changed() -> void:
	reflow_to_layout()


func reflow_to_layout() -> void:
	if grid_manager == null:
		return
	var origin: Vector2 = grid_manager.grid.origin
	var delta: Vector2 = origin - _last_lawn_origin
	_last_lawn_origin = origin
	if delta == Vector2.ZERO:
		return
	for bullet in _projectiles:
		if is_instance_valid(bullet):
			bullet.translate_with_lawn(delta)


# ---------------------------------------------------------------------------
# 发射
# ---------------------------------------------------------------------------

## 在 `row` 行、从世界坐标 `(x, y)` 处发射一发**指定子弹**。
##
## `bullet_data` 是 `core/data/bullet_data.gd`（伤害与命中效应都在里面）。
## `spec` 是可选覆写，直接透传给 `Projectile.setup()`：
##   damages（覆写子弹自带伤害，业主允许但原则上别用）/ speed_px_per_cs / source。
##
## 第 17 轮把签名从"传一张参数表"改成了"传一份子弹数据"，
## 因为业主明确要求**子弹自己定义伤害与命中效应**（植物只负责发射）。
func fire(row: int, x: float, y: float, bullet_data: Resource, spec: Dictionary = {}) -> Node:
	if grid_manager == null or projectile_layer == null:
		return null
	if bullet_data == null:
		push_warning("发射子弹失败：bullet_data 为 null（row=%d）" % row)
		return null
	var projectile := Projectile.new()
	_counter += 1
	projectile.name = "Projectile_%d" % _counter
	# ⚠ 与僵尸同理：setup() 在 add_child() 之前，定坐标在之后
	projectile.setup(row, bullet_data, spec)
	projectile.position = Vector2(x, y)
	projectile_layer.add_child(projectile)
	projectile.configure_after_add(x, y)
	_projectiles.append(projectile)
	fired.emit(projectile, row)
	return projectile


# ---------------------------------------------------------------------------
# 推进
# ---------------------------------------------------------------------------

func tick(cs: int = 1) -> void:
	if cs <= 0 or _projectiles.is_empty():
		return
	var lawn := Rect2(grid_manager.grid.origin, grid_manager.grid.pixel_size())
	for projectile in _projectiles.duplicate():
		if not is_instance_valid(projectile):
			continue
		projectile.advance(cs, _targets_for(projectile), lawn)
	_prune()


## 这一发子弹可能打到的敌人列表。
##
## ── 第 26 轮起**两条弹道都拿场上全部活僵尸**，不再按行预筛 ──────
##   业主第 26 轮的规格：**平射没有 z 轴**，子弹在屏幕平面上真的斜着飞，
##   所以"向上射的星星果"必须能看到上面几行的僵尸；按行预筛会让它永远打不到。
##   投掷则由子弹自己按"预期行"（`Projectile.ground_line_y()`）筛掉别的行。
##
## ⚠ **性能**（见 PROJECT_RULES 的"低端机流畅"原则）：每发子弹每步都要遍历全部僵尸。
##   单次判定是"线段 vs 矩形"（约 10 次浮点比较），在本作的规模下
##   （≤ 40 只僵尸 × ≤ 20 发子弹 × 100 步/秒）约 0.8 M 次浮点比较/秒 —— 可忽略。
##   如果将来真的成为瓶颈，正确的做法是给管理器加一个"按行分桶"的索引，
##   而**不是**回到按行预筛（那会让斜向子弹失效）。
func _targets_for(_projectile) -> Array:
	if zombie_manager == null:
		return []
	if zombie_manager.has_method("zombies"):
		return zombie_manager.zombies()
	return []


func _prune() -> void:
	var alive: Array[Node] = []
	for projectile in _projectiles:
		if is_instance_valid(projectile) and projectile.is_alive():
			alive.append(projectile)
	_projectiles = alive


# ---------------------------------------------------------------------------
# 查询与调试
# ---------------------------------------------------------------------------

func count() -> int:
	return _projectiles.size()


func projectiles() -> Array[Node]:
	return _projectiles


func clear_all() -> void:
	for projectile in _projectiles.duplicate():
		if is_instance_valid(projectile):
			projectile.queue_free()
	_projectiles.clear()


func describe() -> String:
	var parts := PackedStringArray()
	for projectile in _projectiles:
		if is_instance_valid(projectile):
			parts.append(projectile.describe())
	return "projectiles=%d{%s}" % [_projectiles.size(), "; ".join(parts)]
