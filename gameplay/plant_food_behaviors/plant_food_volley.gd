extends Node

## **叶绿素齐射**（第 34 轮新增；业主为豌豆射手指定的那一种叶绿素效果）。
##
## ── 业主第 34 轮的规格（原文）────────────────────────────────
##   *"把叶绿素喂给豌豆射手，会让豌豆射手进入持续 1.5 秒的叶绿素时间，
##   期间豌豆射手会匀速地在本行射出共计 30 个豌豆（这些豌豆应当被赋予一个随机的
##   上下方向上的很小的像素偏移量，比如可能是 ±2 个像素，使得这些豌豆不会完全
##   连成一条直线，而是有一定的错落，但不应当实际上或看上去足以飘到其他行去）。"*
##
## ── 本模块怎么实现"匀速"────────────────────────────────────
##   不用"每 N 厘秒发一颗"的除法（1.5 秒 30 颗 = 每 5 厘秒一颗，除得尽；
##   但换个时长就会出现"余数怎么摊"的问题）。改成**按时间比例算累计应发数**：
##
##     到此刻为止应发数 = round(总颗数 × 已过时间 / 总时长)
##
##   于是**任意**时长与颗数都不会漏发、不会多打，最后一厘秒必然补满 30 颗，
##   而每一颗之间的间隔自动尽量均匀（业主说的"匀速"）。
##
## ── 它自己定义"从哪发、往哪发、发什么" ──────────────────────
##   · **哪一行**：自己那一行（`_plant.cell.y`）—— 业主："在本行射出"；
##   · **方向**：植物自己声明的**第一个**平射方向（缺省 `right`），
##     因此右射的植物朝右齐射，将来若是左射的植物也自动正确；
##   · **子弹**：植物自己那份（`PlantData.bullet()`）—— 与普通攻击用的是同一颗，
##     所以"齐射打出来的豌豆"与"平时打出来的豌豆"伤害完全一致；
##   · **有几颗 / 偏移多大**：`PlantData.plant_food_shot_count` / `plant_food_spread_px`。
##
## ── 乱数：确定性 ────────────────────────────────────────────
##   纵向偏移是**表现**（业主："不应当实际上或看上去足以飘到其他行去"），
##   但它用的是固定种子（由植物所在格位算出），因此同一格、同一局里
##   "第几颗偏多少"是可复现的 —— 自测才能对它写断言
##   （工程里所有乱数都走固定种子，见 `core/sun_energy.gd` 的说明）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 方向清单（植物没声明方向时用它的缺省：向右）
const Directions = preload("res://core/directions.gd")

## `PlantData.plant_food_shot_count` 没写时用几颗
const DEFAULT_SHOTS := 30
## 乱数种子的固定盐（保证"种子非 0"，Godot 把 0 当作未初始化）
const RNG_SALT := 20240501

## 本次叶绿素效果一共发射了几颗（调试 / 自测用）
var shots_fired: int = 0

var _plant = null
## 已经过去了多少厘秒（封顶 = 总时长）
var _elapsed_cs: int = 0
## 本次效果的总时长（厘秒）
var _duration_cs: int = 0
## 本次效果一共要打几颗
var _total_shots: int = 0
## 已经打了几颗
var _fired: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_ensure_plant()


## 父节点就是植物实体。每次 tick 都兜一次底，理由见 `projectile_attack.gd` 的同名函数。
func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**（见 `Plant.start_plant_food()`）。
##
## 每次被喂都重来一遍（颗数、计时、乱数序列全部复位），
## 因此"两次叶绿素时间"不会把上一次的余数带过来。
func begin() -> void:
	_ensure_plant()
	_elapsed_cs = 0
	_fired = 0
	shots_fired = 0
	if _plant == null or not is_instance_valid(_plant) or _plant.data == null:
		_duration_cs = 1
		_total_shots = 0
		return
	_duration_cs = maxi(1, int(_plant.data.plant_food_duration_cs))
	_total_shots = maxi(0, int(_plant.data.plant_food_shots(DEFAULT_SHOTS)))
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed_for_plant()


## **由植物每个物理步调用一次**（只在叶绿素时间里 —— `Plant.tick()` 负责那件事）。
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _total_shots <= 0:
		return
	if _plant == null or not is_instance_valid(_plant) or not _plant.is_alive():
		return
	_elapsed_cs = mini(_duration_cs, _elapsed_cs + cs)
	var due := int(round(float(_total_shots) * float(_elapsed_cs) / float(_duration_cs)))
	while _fired < due:
		_fire_one()
		_fired += 1


## 发射一颗（真正的发射）。没有子弹管理器 / 没有子弹数据时安静地什么都不做
## （无头单测里没有战斗场景，这一条让"计时与颗数"仍然可以被独立断言）。
func _fire_one() -> void:
	if _plant == null or not is_instance_valid(_plant) or _plant.data == null:
		return
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return
	var data = _plant.data
	var bullet: Resource = data.bullet()
	if bullet == null:
		return
	var direction: Vector2 = _fire_direction()
	var speed: float = data.shot_speed_px_per_cs()
	var origin: Vector2 = _plant.position + direction * data.shot_offset_px()
	var spec := {
		"speed_px_per_cs": speed,
		# 飞行方向 = 初速度向量（与 `projectile_attack.gd` 完全同一套写法）
		"velocity_px_per_cs": direction * speed,
		"source": _plant,
	}
	manager.fire(_plant.cell.y, origin.x, origin.y + _spread_offset_px(), bullet, spec)
	shots_fired += 1


## **每一颗该往哪个方向飞**：植物自己声明的第一个平射方向；没声明就向右。
##
## ⚠ 用 `line_directions()`（它已经处理了"没写 = 向右"），因此这里不必再判空 ——
##   但为保险仍然判一次：万一将来那个函数改成返回空数组，齐射不该变成"原地不动"。
func _fire_direction() -> Vector2:
	var declared: Array = _plant.data.line_directions()
	if declared.is_empty():
		return Directions.RIGHT
	return declared[0]


## **这一颗的纵向随机偏移**（虚拟像素；业主："±2 个像素"）。
##
## 业主：*"不应当实际上或看上去足以飘到其他行去"* ——
## 一行的半高是 16 像素，缺省 2 像素远小于它，因此不可能起到换行的效果。
func _spread_offset_px() -> float:
	var spread := maxf(0.0, float(_plant.data.plant_food_spread_px))
	if spread <= 0.0:
		return 0.0
	return _rng.randf_range(-spread, spread)


## 由**植物所在格位**算出的固定种子（同一格的齐射每次都一样，见文件头"确定性"）。
func _seed_for_plant() -> int:
	var value := absi(int(_plant.cell.x) * 73856093 ^ int(_plant.cell.y) * 19349663)
	value = value ^ RNG_SALT
	return value if value != 0 else RNG_SALT


## 调试显示用
func describe() -> String:
	return "volley %d/%d in %dcs shots=%d" % [
		_fired, _total_shots, _duration_cs, shots_fired]
