extends Node2D

## **被投掷出去的物体（"地雷土豆"）**（第 50 轮新增；土豆地雷的叶绿素效果）。
##
## ── 业主第 50 轮的规格（原文，土豆地雷那一段）────────────────
##   *"……并立即朝那个格子的正中心投掷一颗地雷土豆（暂时使用一个直径 10 像素的，
##   和子弹一样带有黑色描边的，颜色为 `#d7c18b` 的圆形去代替地雷土豆的美术素材）
##   （地雷土豆不是子弹，它不会击中僵尸）。……一颗地雷土豆在落地后会立即消失，
##   并在延迟 25 秒后在那个格子上生成……一个新的土豆地雷（如果那个格子届时已经
##   变得不合法，那就不生成新的土豆地雷）。"*
##
## ── 为什么它不是 `Projectile`（业主明确说"不是子弹"）──────────
##   `gameplay/entities/projectile.gd` 每步都会做**命中判定**、命中后调
##   `Effects.resolve_hit_effects()` 结算伤害。地雷土豆**不会击中任何僵尸**，
##   它只是一段"从 A 飞到 B、然后等一会儿、再生成一株植物"的演出 + 计时。
##   硬塞给 `Projectile` 会需要给它加一个"什么都别打"的开关，
##   而那个开关与子弹的全部语义（伤害 / 穿透 / 命中效应）都无关。
##
## ── 它自己就是那个"延迟 25 秒"的计时器 ──────────────────────
##   落地后**不销毁**，而是隐藏起来、继续躺在子弹层里倒数
##   `plant_food_spawn_delay_cs`（土豆地雷 = 2500 厘秒）。
##   这样"25 秒后生成"不需要一个战斗级的调度器，也不会因为
##   **丢出它的那株土豆地雷已经死了**而丢失（业主的规格里没有"植物死了就不生成"
##   这个条件 —— 地雷土豆是扔出去的东西，不是植物的延续）。
##
## ── 谁推进它 ────────────────────────────────────────────────
##   `ProjectileManager.register_extra()`（见那边的说明）：它活在子弹层、
##   需要逐厘秒推进、但不是子弹。管理器顺带负责"网格平移时一起挪"与"清场时清掉"。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const PlaceholderVisual = preload("res://gameplay/placeholder_visual.gd")

## 落地了（参数：自己）。供调试读数与自测使用。
signal landed(tossed_object)
## 在目标格上生成了新的植物（参数：自己、新植物节点）。
signal plant_spawned(tossed_object, plant)

## 地雷土豆的占位美术（业主给的三个数字，集中在这里）
const MINE_POTATO_DIAMETER_PX := 10.0
const MINE_POTATO_COLOR := Color("#d7c18b")
const MINE_POTATO_OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 1.0)

## 三个状态：飞行中 / 落地后等待生成 / 已完成
const STATE_FLYING := 0
const STATE_WAITING := 1
const STATE_DONE := 2

## 目标格（生成新植物用）
var target_cell := Vector2i(-1, -1)
## 要生成的那株植物的数据（土豆地雷自己的 PlantData）
var plant_data: Resource = null
## 落地后等多少厘秒再生成（业主：25 秒 = 2500 厘秒）
var spawn_delay_cs: int = 0
## 种植管理器（生成植物唯一入口；为 null 时只做演出）
var planting = null
## 网格宿主（只为调试与兜底保留）
var grid_host = null
## 已经生成出来的植物（自测用）
var spawned_plant = null

var _state: int = STATE_DONE
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _velocity := Vector2.ZERO
var _gravity: float = 0.0
var _flight_time_cs: int = 1
var _elapsed_cs: int = 0
var _wait_left_cs: int = 0
var _visual = null


## 在 `add_child()` **之前**调用（与 `Projectile.setup()` 同一个约定）。
##
## `toss_spec` 来自 `core/projectile_ballistics.gd` 的 `lobbed_spec()`：
## `velocity_px_per_cs` / `gravity_px_per_cs2` / `flight_time_cs`。
## 因此弹道与投手类子弹**完全是同一套数学**（包括"落点精确"这一条）。
func setup(from_point: Vector2, to_point: Vector2, toss_spec: Dictionary,
		p_plant_data: Resource, p_target_cell: Vector2i, p_spawn_delay_cs: int,
		p_planting = null, p_grid_host = null) -> void:
	_from = from_point
	_to = to_point
	_velocity = toss_spec.get("velocity_px_per_cs", Vector2.ZERO)
	_gravity = float(toss_spec.get("gravity_px_per_cs2", 0.0))
	_flight_time_cs = maxi(1, int(toss_spec.get("flight_time_cs", 1)))
	target_cell = p_target_cell
	plant_data = p_plant_data
	spawn_delay_cs = maxi(0, p_spawn_delay_cs)
	planting = p_planting
	grid_host = p_grid_host
	_elapsed_cs = 0
	_wait_left_cs = 0
	_state = STATE_FLYING
	position = _from
	_build_visual()


## 推进 `cs` 厘秒（由 `ProjectileManager` 每步调用一次）。
func tick(cs: int) -> void:
	if cs <= 0 or _state == STATE_DONE:
		return
	if _state == STATE_FLYING:
		_elapsed_cs += cs
		var t: float = minf(float(_elapsed_cs), float(_flight_time_cs))
		position = _position_at(t)
		if _elapsed_cs >= _flight_time_cs:
			_land()
		return
	# STATE_WAITING：落地后隐藏、只是计时（业主："落地后会立即消失"）
	_wait_left_cs -= cs
	if _wait_left_cs <= 0:
		_try_spawn()


## 还在飞行 / 等待生成吗（`ProjectileManager` 的清理判据）
func is_alive() -> bool:
	return _state != STATE_DONE


## 当前状态记号（调试 / 自测用）
func state_name() -> String:
	match _state:
		STATE_FLYING:
			return "flying"
		STATE_WAITING:
			return "waiting"
	return "done"


## 距离落地还有多少厘秒（非飞行状态返回 0）
func flight_remaining_cs() -> int:
	if _state != STATE_FLYING:
		return 0
	return maxi(0, _flight_time_cs - _elapsed_cs)


## 距离生成新植物还有多少厘秒（只有等待状态有意义；其余返回 0）
func spawn_remaining_cs() -> int:
	if _state != STATE_WAITING:
		return 0
	return maxi(0, _wait_left_cs)


## **随草坪一起平移**（与 `Projectile.translate_with_lawn()` 同一个约定，
## 由 `ProjectileManager.reflow_to_layout()` 调用）。
func translate_with_lawn(delta: Vector2) -> void:
	if delta == Vector2.ZERO or _state == STATE_DONE:
		return
	_from += delta
	_to += delta
	if _state == STATE_FLYING:
		position = _position_at(float(_elapsed_cs))
	else:
		position = _to


## 落地之后的"等待生成"阶段（自测可以把这步单独跑掉）
func start_waiting() -> void:
	if _state != STATE_FLYING:
		return
	_land()


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

## 闭式解：飞到第 `t` 厘秒时在哪（与 `Projectile._arc_position()` 同一个公式）
func _position_at(t: float) -> Vector2:
	return _from + _velocity * t + Vector2(0.0, 0.5 * _gravity * t * t)


## 落地：立刻消失（隐藏图形），然后进入等待 / 直接生成
func _land() -> void:
	position = _to
	if _visual != null:
		_visual.visible = false
	landed.emit(self)
	if spawn_delay_cs <= 0:
		_try_spawn()
		return
	_state = STATE_WAITING
	_wait_left_cs = spawn_delay_cs


## **在目标格上生成一株新植物**（"这个格子届时已经变得不合法"就不生成）。
##
## 判据全部由种植管理器回答（`spawn_free_plant()` 内部再查一次格位规则），
## 本函数只负责"要不要试"与"生成后让它立刻准备好"。
func _try_spawn() -> void:
	var plant_instance = null
	if planting != null and is_instance_valid(planting) \
			and planting.has_method("spawn_free_plant"):
		plant_instance = planting.spawn_free_plant(plant_data, target_cell)
	if plant_instance != null:
		# 业主："以此法生成的土豆地雷在被生成后会立刻准备完毕"（其余与普通土豆地雷相同）
		if plant_instance.has_method("arm_immediately"):
			plant_instance.arm_immediately()
		spawned_plant = plant_instance
		plant_spawned.emit(self, plant_instance)
	_state = STATE_DONE
	queue_free()


func _build_visual() -> void:
	_visual = PlaceholderVisual.new()
	_visual.name = "Visual"
	# 业主给的占位美术：直径 10 的圆、黑色描边、填充色 `#d7c18b`
	_visual.configure(PlaceholderVisual.CATEGORY_PROJECTILE, "",
		Vector2(MINE_POTATO_DIAMETER_PX, MINE_POTATO_DIAMETER_PX),
		PlaceholderVisual.SHAPE_CIRCLE)
	_visual.fill_color = MINE_POTATO_COLOR
	_visual.outline_color = MINE_POTATO_OUTLINE_COLOR
	add_child(_visual)
