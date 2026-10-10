extends Node2D

## 子弹实体（路线图 D4；第 17 轮按业主的模型重做）。
##
## ── 第 17 轮的核心改动：子弹**自己**定义伤害与命中效应 ────────
##   业主原话：
##   > 子弹的伤害可以由子弹本身决定。一颗子弹在被发射时，如果没有被指定伤害，
##   > 那么子弹造成自己原本的伤害（由子弹实例自己去定义）……
##   > 如果有指定，那么覆写。
##
##   落地点：本实体持有一份 `core/data/bullet_data.gd`，
##   伤害、命中状态、命中后做什么全部读它。
##   发射者（植物）只提供 **速度**、**出生位置** 与 **前缘方向**。
##
##   `spec` 字典里可以带 `"damages"` 来**覆写**子弹自带的伤害
##   （业主允许，但原则上不要这么做）。
##
## ── 命中后的顺序（有意如此）─────────────────────────────────
##   1. 先把"被命中的那个目标"的信息交给 `core/effects.gd`；
##   2. 由它先结算伤害、再赋予状态（基础伤害 -> 直接状态 -> 其它效应如爆炸）；
##   3. 最后按 `on_hit` 决定自己是否消失。
##   这样"命中 -> 造成什么"只有一份实现，子弹与爆炸共用。
##
## ── 飞行与命中判定（第 22 轮：加了"飞行方向"与"两个初速度 + 重力"）──
##   两条弹道，由 `spec` 里有没有 `gravity_px_per_cs2` 自动选择：
##
##   **① 平射（没有重力）** —— 默认，行为与第 21 轮**逐字不变**：
##     - 沿**所在行**向右飞（敌人从右边来，植物朝右打）；
##     - 每步按 `speed_px_per_cs` × 厘秒数前进；
##     - 用**扫掠**判定（把目标矩形按自己的半宽向外扩张，再判断本步的 x 位移区间
##       是否与它相交），避免单步位移大于目标宽度时"穿过"敌人而不命中。
##
##   **② 投掷（有重力，第 22 轮新增）** —— 抛物线：
##     - 初速度是**两个方向的向量**（`velocity_px_per_cs`），重力是常量；
##     - 坐标用**闭式解**算（`x = x0 + vx·t`、`y = y0 + vy·t + g·t²/2`），
##       **不逐帧积分** —— 逐帧积分会把每步的小数舍去，几百步之后落点就偏了；
##       闭式解与"物理步 = 1 厘秒"配合，可以让子弹**精确落在落点上**；
##     - 只有**与自己在纵向重叠**的那一行才算命中（否则飞在半空也会打到人）；
##     - 到达规定飞行时间（= 落到落点）时自动消失，不需要"地面"实体。
##
##   ⚠ "飞行方向"是**初速度向量**本身（第 22 轮的统一做法）：
##     平射时 `vx = speed`、`vy = 0`（脚本用 `speed_px_per_cs` 这一个标量表达），
##     投掷时两个分量都由 `core/projectile_ballistics.gd` 算出来。
##     于是"斜向 / 向上发射"将来只需要给一个不同的初速度向量，本文件不用再改。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")
const Effects = preload("res://core/effects.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const BattleScene = preload("res://gameplay/battle_scene.gd")

## 打中了某个目标（参数：自己、目标）
signal hit(projectile, target)
## 命中的**全部结算结果**（参数：自己、`core/effects.gd` 返回的结果数组）。
## 供调试读数与自测使用——自测要能验证"这一发打出了什么"。
signal resolved(projectile, results: Array)

## 缺省飞行速度（**虚拟像素 / 厘秒**）。约 3 格/秒。
## 由 `PlantData.bullet_speed_px_per_cs` 覆写（0 = 用本值）。
const DEFAULT_SPEED_PX_PER_CS := 0.96
## 弹体尺寸的缺省值（虚拟像素）。由 `BulletData.body_size` 覆写。
const DEFAULT_SIZE := Vector2(6, 6)
## 命中判定允许的**纵向容差**（虚拟像素，第 22 轮新增）。
##
## 含义：子弹只有落在"这一行"的纵向范围内才算命中——判据是
## `|子弹的 y - 目标的 y| <= row_tolerance_px`。
##
## 为什么需要它：投掷子弹的 y 是**真的在变**的（抛物线），而僵尸的碰撞箱
## （115 高）比一行（32）高得多，所以"只看横向扫掠 + 碰撞箱重叠"会让飞在半空的
## 子弹打到地面的僵尸（115/2 = 57.5 的容差足够跨到邻行去）。
## ⚠ 因此这里**不看碰撞箱高度**，只用一个小容差：取 12（< 半行 16），
##   于是同行僵尸（y 差 0）在容差内，邻行僵尸（y 差 32）不在。
##   平射子弹的 y 从不变化，而目标本来就由管理器按行筛过，因此本字段对它无影响。
const DEFAULT_ROW_TOLERANCE_PX := 12.0

## 这一发用的子弹数据（`BulletData`）
var bullet_data: Resource = null
## **本发实际使用的伤害列表**（缺省 = 子弹自带的；被 `spec` 覆写时用覆写的）
var damages: Array[Dictionary] = []
## 命中后要赋予**被命中者**的状态（来自子弹数据）
var on_hit_statuses: Array[Dictionary] = []
## 命中后的其它效应（目前只有爆炸；来自子弹数据）
var on_hit_effects: Array[Dictionary] = []

var speed_px_per_cs: float = DEFAULT_SPEED_PX_PER_CS
var box_size: Vector2 = DEFAULT_SIZE

## ── 抛物线（第 22 轮；`gravity_px_per_cs2 <= 0` 时全部不使用）──
## 两个方向的**初速度**（px/厘秒）。平射时 `y` 恒为 0，`x` 就是 `speed_px_per_cs`。
var velocity_px_per_cs := Vector2.ZERO
## 重力加速度（px/厘秒²；正数 = 向下）。0 = 平射。
var gravity_px_per_cs2: float = 0.0
## 预计飞行时间（厘秒）。> 0 表示"到点了就落地消失"（投掷用）。
var flight_time_cs: int = 0
## 已经飞了多少厘秒（闭式解的时间参数）
var _elapsed_cs: int = 0
## 发射点（闭式解的起点）
var _origin := Vector2.ZERO
## 纵向上"算作同一行"的容差（见 `DEFAULT_ROW_TOLERANCE_PX`）
var row_tolerance_px: float = DEFAULT_ROW_TOLERANCE_PX

var row: int = -1
## 谁发射的（将来的"伤害归属"、成就统计之类会用到；现在只用于"不要把发射者自己炸到"）
var source = null
## 已经命中过几次（`on_hit = PIERCE` 时可能多于 1）
var hits: int = 0

var _x: float = 0.0
var _pierce_left: int = 1
var _dead: bool = false
var _visual = null


## 在 `add_child()` **之前**调用：把"这一发是什么"一次说清。
##
## `spec` 里可以带（全部可选）：
##   - `damages`：**覆写**子弹自带的伤害（业主允许，但原则上别用）；
##   - `speed_px_per_cs`：飞行速度（0 或缺失 = 用 `DEFAULT_SPEED_PX_PER_CS`）；
##   - `source`：发射者；
##   - `velocity_px_per_cs`（Vector2，第 22 轮）：**两个方向的初速度**。
##     给了它就以它为准（平射的两个分量由调用方自己写清）；
##   - `gravity_px_per_cs2`（float，第 22 轮）：重力。> 0 时走**抛物线**那条路；
##   - `flight_time_cs`（int，第 22 轮）：飞行时间；到点即"落地"销毁；
##   - `row_tolerance_px`（float，第 22 轮）：纵向命中容差。
##
## ⚠ 读取 `Vector2` / `float` 这类来自 Dictionary 的值时**必须显式标类型**
##   （见本工程的一条硬规则：`Dictionary.get()` 返回 Variant，`:=` 会让整行失效）。
func setup(row_index: int, data: Resource, spec: Dictionary) -> void:
	row = row_index
	bullet_data = data
	if bullet_data != null:
		damages = bullet_data.normalized_damages()
		on_hit_statuses = bullet_data.status_effects()
		on_hit_effects = bullet_data.explosion_effects()
		box_size = bullet_data.body_size
		_pierce_left = maxi(1, bullet_data.pierce_count)
	# 覆写（业主允许："如果有指定，那么覆写"）
	if spec.has("damages"):
		damages = _normalize_overridden_damages(spec["damages"])
	var speed := float(spec.get("speed_px_per_cs", 0.0))
	speed_px_per_cs = speed if speed > 0.0 else DEFAULT_SPEED_PX_PER_CS
	# 初速度向量：调用方给了就用它，否则由"单值速度"推出平射的向量
	var given_velocity: Vector2 = spec.get("velocity_px_per_cs", Vector2.ZERO)
	if given_velocity != Vector2.ZERO:
		velocity_px_per_cs = given_velocity
	else:
		velocity_px_per_cs = Vector2(speed_px_per_cs, 0.0)
	gravity_px_per_cs2 = float(spec.get("gravity_px_per_cs2", 0.0))
	flight_time_cs = int(spec.get("flight_time_cs", 0))
	row_tolerance_px = float(spec.get("row_tolerance_px", DEFAULT_ROW_TOLERANCE_PX))
	source = spec.get("source", null)
	_build_visual()


## 在 `add_child()` **之后**调用：定坐标。
func configure_after_add(x: float, y: float) -> void:
	_x = x
	position = Vector2(x, y)
	# 闭式解的起点就是这里（见 `advance()`）
	_origin = Vector2(x, y)
	_elapsed_cs = 0


## **随草坪一起平移**（第 19 轮）。
##
## 由 `ProjectileManager.reflow_to_layout()` 调用（它监听网格的 `layout_changed`）。
##
## ⚠ 与僵尸同理：子弹的 x 是自己一路飞出来的（`_x += speed * cs`），
##   不重新定位就会**留在旧坐标**上 —— 业主报的现象正是
##   "页面缩放倍率调整时，子弹显示的位置不随页面的缩放而变动到合适的位置"。
##
## ⚠ 第 22 轮补充（抛物线的坑）：**只平移"画在哪"，不动物理状态**。
##   物理坐标是**闭式解**算出来的（`坐标 = _origin + v·t + g·t²/2`，见 `advance()`），
##   所以 `_x` 与 `_origin` 都**不能**在这里改：
##     - 改了 `_origin`：下一步会在"新起点"上**再加一遍已经走过的位移**，
##       表现成"重排之后投掷子弹往前跳一截"；
##     - 改了 `_x`：它会与闭式解算出来的物理位置**对不上**（`position` 与 `_x`
##       不一致），而命中判定用的是 `_x`。
##   因此这里只搬 `position`，让这一帧"看起来跟着草坪走了"；
##   下一个物理步 `advance()` 会用闭式解把 `position` 与 `_x` 重新对齐
##   （布局变化是一次的，最多差一帧的观感，而物理永远正确）。
func translate_with_lawn(delta: Vector2) -> void:
	if delta == Vector2.ZERO:
		return
	if is_lobbed():
		position = Vector2(position.x + delta.x, position.y + delta.y)
		return
	# 平射：`_x` 就是位置，沿用它原来的做法（第 19 轮的行为，不改）
	_x += delta.x
	position = Vector2(_x, position.y + delta.y)


func x() -> float:
	return _x


func is_alive() -> bool:
	return not _dead


## 碰撞箱（占位图形尺寸也用它）
func box_size_or_default() -> Vector2:
	return box_size


## 这一发是不是抛物线（有重力）。管理器据此决定"传哪些目标进来"。
func is_lobbed() -> bool:
	return gravity_px_per_cs2 > 0.0


func _is_spent() -> bool:
	return _dead or _pierce_left <= 0


# ---------------------------------------------------------------------------
# 推进（由 projectile_manager 每个物理步调用一次，参数是 1 厘秒）
# ---------------------------------------------------------------------------

## 推进 `cs` 厘秒，并检测命中。两条弹道（见文件头）：
##
## `targets` 是管理器筛过的敌人列表 —— 平射时是**同一行**的活敌人，
## 投掷时是**场上全部**活敌人（由本文件自己按纵向重叠再筛一次，因为抛物线会跨行）。
## 每个目标需要有：`is_alive()` / `position` / `box_size()` / `take_damage()`，
## 可选 `apply_status()`。
##
## `lawn_right_x` 是草坪右边缘的世界 x：平射飞过它就销毁。
## 投掷不看它（落点由"落点距离"决定，可能落在草坪外一点点），
## 而是在飞行时间走完时**落地销毁**。
func advance(cs: int, targets: Array, lawn_right_x: float) -> void:
	if cs <= 0 or _is_spent():
		return
	if is_lobbed():
		_advance_arc(cs, targets)
		return
	_advance_straight(cs, targets, lawn_right_x)


## 平射：横向扫掠 + 出界销毁（第 21 轮的行为，未改）
func _advance_straight(cs: int, targets: Array, lawn_right_x: float) -> void:
	var x_from := _x
	_x += speed_px_per_cs * float(cs)
	position = Vector2(_x, position.y)

	var victim = _first_hit_swept(targets, x_from)
	if victim != null:
		_apply_hit(victim, targets)
		return

	if _x - box_size.x * 0.5 > lawn_right_x:
		_destroy()


## 投掷：按**闭式解**算这一步的坐标，然后判定命中 / 是否落地。
##
## 闭式解（而不是"每步 v += g 再 x += v"）是这里的关键：
## 物理步是整数厘秒，逐帧积分会把 `v·1` 的小数部分反复舍去，
## 飞上一两百步之后落点就明显偏了；闭式解直接按"已经飞了 t 厘秒"算，
## 因此**一定能精确落在落点上**（这是自测里可以断言的事情）。
##
## 顺序（与 `_advance_straight()` 一致）：先移动，再判定命中。
## 命中也要用**扫掠**（在上一位置与本步位置之间判），否则单步位移大于子弹宽度时
## 会"穿过"敌人。纵向则要求**本步结束时与自己重叠**。
func _advance_arc(cs: int, targets: Array) -> void:
	_elapsed_cs += cs
	var t := float(_elapsed_cs)
	var x_from := _x
	var y_from := position.y
	_x = _origin.x + velocity_px_per_cs.x * t
	var y_to: float = _origin.y + velocity_px_per_cs.y * t \
		+ 0.5 * gravity_px_per_cs2 * t * t
	position = Vector2(_x, y_to)

	var victim = _first_hit_swept(targets, x_from, y_from, y_to)
	if victim != null:
		_apply_hit(victim, targets)
		return

	# 飞行时间走完 = 落到落点（原版："高度 > 80 时拍地"；这里用"时间到"等价表达）
	if flight_time_cs > 0 and _elapsed_cs >= flight_time_cs:
		_destroy()


func describe() -> String:
	var text := "row=%d x=%.1f bullet=%s pierce=%d hits=%d" % [
		row, _x, str(bullet_data.id) if bullet_data != null else "?",
		_pierce_left, hits]
	if is_lobbed():
		text += " arc(y=%.1f vy=%.3f g=%.5f t=%d/%d)" % [
			position.y, velocity_px_per_cs.y, gravity_px_per_cs2,
			_elapsed_cs, flight_time_cs]
	return text


## 抛物线当前的**弧高**（相对发射点向上多少像素；非投掷返回 0）。
## 供调试读数与自测使用（自测要能断言"弧线真的起来了"）。
func arc_height_px() -> float:
	if not is_lobbed():
		return 0.0
	return _origin.y - position.y


## 距离落地还剩多少厘秒（非投掷返回 0）
func flight_remaining_cs() -> int:
	return maxi(0, flight_time_cs - _elapsed_cs)


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 把"覆写用的伤害列表"规范化成内部格式（与 `BulletData.normalized_damages()` 同构）。
func _normalize_overridden_damages(entries) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in entries:
		if entry is Dictionary:
			result.append({
				"amount": int(entry.get("amount", 0)),
				"damage_type": entry.get("damage_type", &""),
				"resistance_penetration": int(entry.get("resistance_penetration", 0)),
			})
	return result


func _rect() -> Rect2:
	return Rect2(Vector2(_x - box_size.x * 0.5, position.y - box_size.y * 0.5), box_size)


func _target_rect(target) -> Rect2:
	var size: Vector2 = target.box_size()
	return Rect2(target.position - size * 0.5, size)


## 找出本步**扫掠**过程中相交的敌人里**最靠左**的那个（最深入草坪、最接近发射者）。
##
## `y_from` / `y_to` 只有投掷会传（平射时省略，两者都取当前的 `position.y`）：
## 抛物体在纵向是真的在动的，因此"命中的那一行"要按**本步结束时的纵坐标**判
## （`_row_overlaps()`），而横向仍然是扫掠区间。
func _first_hit_swept(targets: Array, x_from: float, y_from: float = NAN,
		y_to: float = NAN):
	var best = null
	var best_x := INF
	var travel_min: float = minf(x_from, _x)
	var travel_max: float = maxf(x_from, _x)
	var y_here: float = position.y
	var y_begin: float = y_here if is_nan(y_from) else y_from
	var y_end: float = y_here if is_nan(y_to) else y_to
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not target.is_alive():
			continue
		if not _row_overlaps(target, y_begin, y_end):
			continue
		if _swept_overlaps(target, travel_min, travel_max):
			var tx: float = target.position.x
			if tx < best_x:
				best_x = tx
				best = target
	return best


## 本步的纵向区间是否落在目标所在的那一行（容差 `row_tolerance_px`）。
##
## "这一行"= 目标自己的 y（所有目标都以行中心定位，见 `Zombie.configure_after_add`），
## 因此判据就是"子弹与目标的 y 差在容差内"。取**本步起点与终点**两个纵坐标各判一次，
## 任意一次成立即算命中 —— 这一步跨过了目标所在行时，起点或终点必有一个落在容差内。
func _row_overlaps(target, y_from: float, y_to: float) -> bool:
	var center_y: float = target.position.y
	if absf(y_from - center_y) <= row_tolerance_px:
		return true
	return absf(y_to - center_y) <= row_tolerance_px


## 本步的 x 位移区间是否与目标相交（把目标在 x 方向向外扩张自己的半宽）。
##
## y 方向**不**判：子弹与目标都在同一行、都只做水平移动，
## 因此行内的一维区间判据已经涵盖二维 AABB 扫掠相交。
func _swept_overlaps(target, travel_min: float, travel_max: float) -> bool:
	var target_rect := _target_rect(target)
	var half_width: float = box_size.x * 0.5
	var left: float = target_rect.position.x - half_width
	var right: float = target_rect.position.x + target_rect.size.x + half_width
	return travel_max >= left and travel_min <= right


## 命中一个目标：把结算交给 `core/effects.gd`（伤害 -> 状态 -> 其它效应）。
func _apply_hit(target, targets: Array) -> void:
	var results := Effects.resolve_hit_effects(
		target, target.position, damages, on_hit_statuses, on_hit_effects, targets)
	hits += 1
	hit.emit(self, target)
	resolved.emit(self, results)
	_pierce_left -= 1
	if _should_vanish_on_hit():
		_destroy()


## 命中后是否消失。第 17 轮只有 `VANISH` 一种在用的行为
## （`PIERCE` / `EXPLODE` 留给将来：前者靠 `pierce_count` 已经能表达，
##  后者应当写成子弹的一个命中效应而不是新行为）。
func _should_vanish_on_hit() -> bool:
	if bullet_data == null:
		return true
	return bullet_data.on_hit == bullet_data.OnHit.VANISH or _pierce_left <= 0


func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 子弹不显示名字（12.6 的子弹类别预设 show_text = false）
	_visual.configure(PlaceholderVisual.CATEGORY_PROJECTILE, "", box_size)
	# 颜色来自**子弹数据**（业主已确认：子弹的外观色与伤害类型的颜色是两件事）
	if bullet_data != null:
		_visual.fill_color = bullet_data.display_color
	add_child(_visual)


func _destroy() -> void:
	if _dead:
		return
	_dead = true
	queue_free()
