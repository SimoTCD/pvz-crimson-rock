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
## ── 飞行与命中判定 ──────────────────────────────────────────
##   - 沿**所在行**向右飞（敌人从右边来，植物朝右打）；
##   - 每步按 `speed_px_per_cs` × 厘秒数前进；
##   - 用**扫掠**判定（把目标矩形按自己的半宽向外扩张，再判断本步的 x 位移区间
##     是否与它相交），避免单步位移大于目标宽度时"穿过"敌人而不命中。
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
##   - `source`：发射者。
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
	source = spec.get("source", null)
	_build_visual()


## 在 `add_child()` **之后**调用：定坐标。
func configure_after_add(x: float, y: float) -> void:
	_x = x
	position = Vector2(x, y)


## **随草坪一起平移**（第 19 轮）。
##
## 由 `ProjectileManager.reflow_to_layout()` 调用（它监听网格的 `layout_changed`）。
##
## ⚠ 与僵尸同理：子弹的 x 是自己一路飞出来的（`_x += speed * cs`），
##   不重新定位就会**留在旧坐标**上 —— 业主报的现象正是
##   "页面缩放倍率调整时，子弹显示的位置不随页面的缩放而变动到合适的位置"。
func translate_with_lawn(delta: Vector2) -> void:
	if delta == Vector2.ZERO:
		return
	_x += delta.x
	position = Vector2(_x, position.y + delta.y)


func x() -> float:
	return _x


func is_alive() -> bool:
	return not _dead


## 碰撞箱（占位图形尺寸也用它）
func box_size_or_default() -> Vector2:
	return box_size


func _is_spent() -> bool:
	return _dead or _pierce_left <= 0


# ---------------------------------------------------------------------------
# 推进（由 projectile_manager 每个物理步调用一次，参数是 1 厘秒）
# ---------------------------------------------------------------------------

## 推进 `cs` 厘秒，并检测命中。
##
## `targets` 是**同一行**上"活着的敌人"列表（由管理器筛好再传进来）。
## 每个目标需要有：`is_alive()` / `position` / `box_size()` / `take_damage()`，
## 可选 `apply_status()`。
##
## `lawn_right_x` 是草坪右边缘的世界 x：飞过它就销毁。
func advance(cs: int, targets: Array, lawn_right_x: float) -> void:
	if cs <= 0 or _is_spent():
		return
	var x_from := _x
	_x += speed_px_per_cs * float(cs)
	position = Vector2(_x, position.y)

	var victim = _first_hit_swept(targets, x_from)
	if victim != null:
		_apply_hit(victim, targets)
		return

	if _x - box_size.x * 0.5 > lawn_right_x:
		_destroy()


func describe() -> String:
	return "row=%d x=%.1f bullet=%s pierce=%d hits=%d" % [
		row, _x, str(bullet_data.id) if bullet_data != null else "?",
		_pierce_left, hits]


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
func _first_hit_swept(targets: Array, x_from: float):
	var best = null
	var best_x := INF
	var travel_min: float = minf(x_from, _x)
	var travel_max: float = maxf(x_from, _x)
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		if target.has_method("is_alive") and not target.is_alive():
			continue
		if _swept_overlaps(target, travel_min, travel_max):
			var tx: float = target.position.x
			if tx < best_x:
				best_x = tx
				best = target
	return best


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
