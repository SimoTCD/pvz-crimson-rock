extends Node2D

## 平射子弹（路线图 D4）。
##
## ── 设计取向：子弹是一个"会飞的伤害包" ────────────────────────
##   子弹**不认识植物，也不认识僵尸的类**。它只知道自己要送出去的是：
##     damage / damage_type / resistance_penetration / 附加状态
##   以及"打中之后做什么"。目标那边只要提供 `take_damage()` 就算合格
##   （与 `gameplay/entities/plant.gd` 被啃时的约定一致）。
##
##   这样做的好处：12.4 要求攻击形态可复用。将来做"投掷"（cabbage-pult）时，
##   可以复用同一个子弹（只改飞行方式），而不必新写一个"卷心菜专用子弹"；
##   "打中之后做什么"（范围伤害、附加状态、穿透多目标）也都能靠数据表达。
##
## ── 飞行与命中 ──────────────────────────────────────────────
##   - 沿**所在行**向右飞（僵尸从右边来，植物朝右打）；
##   - 每个物理步按 `speed_px_per_cs` × 厘秒数前进；
##   - 命中判定用**矩形相交**（子弹的 box 与僵尸的 `box_size()`），
##     而不是"x 谁大谁小"：僵尸比一格高、子弹也有自己的宽度，
##     用矩形相交才能在同一个物理步里跨过多格时也不漏判。
##   - 飞出草坪右边缘即自行销毁。
##
## ── 命中的选取顺序（一处实现细节，文档没规定）────────────────
##   同一物理步里可能与多个僵尸相交（例如两个僵尸挨在一起）。
##   取**最靠左的那个**（即最深入草坪、最接近植物的那个）——这与"子弹从右往左
##   依次撞上"的直觉一致，也让"一发子弹只打一个目标"的行为可以预测。
##   已登记为待业主确认（见 16.15）；要做"穿透多个目标"时把 `_consume_on_hit`
##   改成计数即可。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const EntityStatus = preload("res://core/entity_status.gd")

## 打中了某个目标（参数：自己、目标）。供调试读数使用。
signal hit(projectile, target)

## 命中的缺省飞行速度（**虚拟像素 / 厘秒**）。约 3 格/秒。
## 由 `PlantData.projectile_speed_px_per_cs` 覆写（0 = 用本值）。
const DEFAULT_SPEED_PX_PER_CS := 0.96

## 弹体尺寸的缺省值（虚拟像素）。由 `PlantData.projectile_size` 覆写。
const DEFAULT_SIZE := Vector2(6, 6)

## 每次命中只打一个目标（见文件头"命中的选取顺序"）
const PIERCE_COUNT := 1

var damage: int = 0
var damage_type: StringName = &""
var resistance_penetration: int = 0
var speed_px_per_cs: float = DEFAULT_SPEED_PX_PER_CS
var box_size: Vector2 = DEFAULT_SIZE

## 附加状态（`core/entity_status.gd` 的取值）与持续厘秒。0 / 0 = 不附加。
var status_kind: int = EntityStatus.NONE
var status_duration_cs: int = 0

var row: int = -1
var _x: float = 0.0
## 剩余可命中次数（由 PIERCE_COUNT 初始化）
var _pierce_left: int = PIERCE_COUNT
var _dead: bool = false
var _visual = null


## 在 `add_child()` **之前**调用：把"这一发是什么"一次说清。
##
## `spec` 是一张小字典（由发射者按 `PlantData` 组装），键：
##   damage / damage_type / resistance_penetration / speed_px_per_cs /
##   box_size / status_kind / status_duration_cs
## 缺哪个就用本类的缺省值，因此调用方可以只给关心的字段。
func setup(row_index: int, spec: Dictionary) -> void:
	row = row_index
	damage = int(spec.get("damage", 0))
	damage_type = spec.get("damage_type", &"")
	resistance_penetration = int(spec.get("resistance_penetration", 0))
	var speed := float(spec.get("speed_px_per_cs", 0.0))
	speed_px_per_cs = speed if speed > 0.0 else DEFAULT_SPEED_PX_PER_CS
	var size: Vector2 = spec.get("box_size", DEFAULT_SIZE)
	box_size = size if size != Vector2.ZERO else DEFAULT_SIZE
	status_kind = int(spec.get("status_kind", EntityStatus.NONE))
	status_duration_cs = int(spec.get("status_duration_cs", 0))
	_pierce_left = PIERCE_COUNT
	_build_visual()


## 在 `add_child()` **之后**调用：定坐标（理由见 `gameplay/entities/zombie.gd` 的
## `configure_after_add()` 注释：`add_child()` 会立刻触发 `_ready()`）。
func configure_after_add(x: float, y: float) -> void:
	_x = x
	position = Vector2(x, y)


func x() -> float:
	return _x


func is_alive() -> bool:
	return not _dead


## 这一发是否还应该继续飞
func _is_spent() -> bool:
	return _dead or _pierce_left <= 0


# ---------------------------------------------------------------------------
# 推进（由 projectile_manager 每个物理步调用一次，参数是 1 厘秒）
# ---------------------------------------------------------------------------

## 推进 `cs` 厘秒，并检测命中。
##
## `targets` 是**同一行**上"活着的僵尸节点"列表（由管理器筛好再传进来，
## 子弹自己不去判断行、也不认识僵尸管理器）。
## 每个目标必须提供：`is_alive()` / `x()` / `box_size()` / `take_damage()` /
## 可选 `apply_status()`。
##
## `lawn_right_x` 是草坪右边缘的世界 x：飞过它就销毁。
##
## ── 命中判定用"扫掠"而不是"步末一次相交"（第 16 轮补的保险）──────
##   本步从 `_x` 飞到 `_x + step`，若只检查**步末**那一个位置，那么当单步位移
##   大于目标宽度时子弹会**直接穿过**僵尸而不命中（术语叫隧穿 / tunneling）。
##   当前数值下不会发生（1 物理步 = 1 厘秒，最快的子弹 0.96 像素/步，远小于
##   僵尸 18 像素的宽度），因此这是**为将来留的保险**：
##     - 业主把子弹速度调大到每步 > 18 像素时；
##     - 或将来出现"加速子弹 / 倍速播放"把多步合并成一步时。
##   做法：把目标矩形在 x 方向**向外扩张子弹半宽**，再判断
##   `[_x, _x + step]` 这段区间是否与扩张后的矩形相交。
##   因为子弹与僵尸都在同一行、都做水平移动，x 方向的一维区间判据就已经等价于
##   二维 AABB 扫掠相交，不必写完整的多边形相交。
func advance(cs: int, targets: Array, lawn_right_x: float) -> void:
	if cs <= 0 or _is_spent():
		return
	var x_from := _x
	_x += speed_px_per_cs * float(cs)
	position = Vector2(_x, position.y)

	var victim = _first_hit_swept(targets, x_from)
	if victim != null:
		_apply_hit(victim)
		return

	if _x - box_size.x * 0.5 > lawn_right_x:
		_destroy()


func describe() -> String:
	return "row=%d x=%.1f dmg=%d/%s pierce=%d" % [
		row, _x, damage, str(damage_type), _pierce_left]


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 命中的碰撞箱：以自身中心为基准（与占位图形一致）
func _rect() -> Rect2:
	return Rect2(Vector2(_x - box_size.x * 0.5, position.y - box_size.y * 0.5), box_size)


func _target_rect(target) -> Rect2:
	var size: Vector2 = target.box_size()
	var center: Vector2 = target.position
	return Rect2(center - size * 0.5, size)


## 找出本步**扫掠**过程中相交的僵尸里**最靠左**的那个（见文件头"命中的选取顺序"）。
##
## `x_from` 是这一步开始前的位置，`_x` 是这一步结束后的位置。
func _first_hit_swept(targets: Array, x_from: float):
	var best = null
	var best_x := INF
	var travel_min: float = minf(x_from, _x)
	var travel_max: float = maxf(x_from, _x)
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if not target.is_alive():
			continue
		if _swept_overlaps(target, travel_min, travel_max):
			var tx: float = target.x()
			if tx < best_x:
				best_x = tx
				best = target
	return best


## 本步的 x 位移区间是否与目标相交（把目标在 x 方向向外扩张子弹半宽）。
##
## y 方向**不**判：子弹与目标都在同一行、都只做水平移动，因此行内的一维区间
## 判据已经涵盖二维 AABB 扫掠相交。目标比自己高很多也不影响（它本来就该被打中）。
func _swept_overlaps(target, travel_min: float, travel_max: float) -> bool:
	var target_rect := _target_rect(target)
	var half_width: float = box_size.x * 0.5
	var left: float = target_rect.position.x - half_width
	var right: float = target_rect.position.x + target_rect.size.x + half_width
	return travel_max >= left and travel_min <= right


func _apply_hit(target) -> void:
	# 1) 伤害（走目标自己的 take_damage，因此抗性 / 易伤 / 免疫在那边结算）
	target.take_damage(damage, damage_type, resistance_penetration)
	# 2) 附加状态（寒冷 / 冻结）
	if status_kind != EntityStatus.NONE and status_duration_cs > 0:
		if target.has_method("apply_status"):
			target.apply_status(status_kind, status_duration_cs)
	_pierce_left -= 1
	hit.emit(self, target)
	if _pierce_left <= 0:
		_destroy()


func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 子弹不显示名字（12.6：`CATEGORY_PROJECTILE` 的预设 show_text = false）
	_visual.configure(PlaceholderVisual.CATEGORY_PROJECTILE, "", box_size)
	if status_kind == EntityStatus.FROZEN:
		_visual.fill_color = PlaceholderVisual.FROZEN_COLOR
	elif status_kind == EntityStatus.CHILLED:
		_visual.fill_color = PlaceholderVisual.CHILLED_COLOR
	add_child(_visual)


func _destroy() -> void:
	if _dead:
		return
	_dead = true
	queue_free()
