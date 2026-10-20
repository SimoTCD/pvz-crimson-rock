extends RefCounted

## **叶绿素效果里"打一发"的唯一实现**（第 56 轮新增）。
##
## ── 它合并了两件事 ────────────────────────────────────────────
##   1. **怎么打**（`fire_now()`）：出弹点、方向、速度、纵向随机偏移、调用子弹管理器；
##   2. **什么时候打**（`tick()` + `at_cs`）：在叶绿素时间的第 N 厘秒打那一发。
##
## ── 为什么第 50 轮的 `volley_runner.gd` 要改成调它 ──────────────
##   齐射每一颗要做的"怎么打"与单发效果要做的**完全是同一件事**
##   （同一个出弹点算式、同一个方向读法、同一个速度读法）。
##   业主第 56 轮一口气给了三种"打某颗特定子弹"的叶绿素效果
##   （竹筒炮手的高爆竹筒火箭弹、双发射手的大豌豆），
##   若各写一份就会出现"豌豆射手的齐射与竹筒炮手的单发落点算法不一致"这种分叉。
##   PROJECT_RULES："同一件事只允许有一个实现"。
##
##   因此 `volley_runner.gd` 现在也持有本类的一枚实例，逐颗调 `fire_now()`；
##   **缺省（不传子弹 / 不传速度）时本类完全沿用植物自己那份**
##   （`PlantData.bullet()` / `shot_speed_px_per_cs()`），所以
##   豌豆射手、寒冰射手、卷心菜投手既有行为**逐字不变**。
##
## ── "一次也不能漏" ────────────────────────────────────────────
##   单发只有一发，因此判据极简：`tick()` 把经过的厘秒累加，
##   **第一次 `>= at_cs` 就打**（快进时一步跨过 at_cs 也照样会打）。
##
## ── 缺省时要不要"有敌人才打" ──────────────────────────────────
##   **不看有没有敌人，一到时刻就打** —— 与第 34 轮起就在的
##   `plant_food_volley`（豌豆射手那一种）完全一致：叶绿素效果是"已经付了钱的那一发"，
##   不再走"前方有敌人才出手"的常规规则（那是 `projectile_attack` 的判据）。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

## 方向清单（植物没声明方向时用它的缺省：向右）
const Directions = preload("res://core/directions.gd")
## 乱数种子的固定盐（保证"种子非 0"，Godot 把 0 当作未初始化）
const RNG_SALT := 20240501

## 本次叶绿素效果实际打出去了几发（调试 / 自测用）
var shots_fired: int = 0

var _plant = null
## 已经过去了多少厘秒（从叶绿素时间开始算）
var _elapsed_cs: int = 0
## 在第几厘秒打那一发
var _at_cs: int = 0
## **覆写用**的子弹（null = 用植物自己那份 `PlantData.bullet()`）
var _bullet_override = null
## **覆写用**的速度（虚拟像素 / 厘秒；<= 0 = 用植物平时的 `shot_speed_px_per_cs()`）
var _speed_override: float = 0.0
## 纵向随机偏移上限（虚拟像素；< 0 = 读 `PlantData.plant_food_spread_px`）
var _spread_px: float = 0.0
## 那一发打过了没有
var _done: bool = false
var _rng := RandomNumberGenerator.new()


## **配置这一发**（由叶绿素效果模块在 `begin()` 之前调用）。
##
## 参数留空表示"从植物数据读缺省"：
##   `at_cs`             在第几厘秒打（缺省 0 = 一进入叶绿素时间就打）
##   `bullet`            覆写用的子弹（null = 用植物自己那份）
##   `speed_px_per_cs`   覆写用的速度（<= 0 = 用植物平时的速度）
##   `spread_px`         纵向随机偏移上限（< 0 = 读 `plant_food_spread_px`）
func configure(plant, at_cs: int = 0, bullet = null,
		speed_px_per_cs: float = 0.0, spread_px: float = -1.0) -> void:
	_plant = plant
	_at_cs = maxi(0, at_cs)
	_bullet_override = bullet
	_speed_override = speed_px_per_cs
	if spread_px >= 0.0:
		_spread_px = spread_px
	elif plant == null or not is_instance_valid(plant) or plant.data == null:
		_spread_px = 0.0
	else:
		_spread_px = maxf(0.0, float(plant.data.plant_food_spread_px))


## **开始**（每次被喂叶绿素都重来一遍：计时与乱数序列全部复位）。
func begin() -> void:
	_elapsed_cs = 0
	_done = false
	shots_fired = 0
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed_for_plant()


## **由调用方每个物理步调用一次**（只在叶绿素时间里）。
func tick(cs: int) -> void:
	if cs <= 0 or _done:
		return
	if not _can_fire():
		return
	_elapsed_cs += cs
	if _elapsed_cs < _at_cs:
		return
	_done = true
	if fire_now():
		shots_fired += 1


## **立刻打出那一发**（返回"是不是真的打出去了"）。
##
## ⚠ 这是 `volley_runner.gd` 逐颗调用的那个入口 —— 齐射与单发因此共用同一份
##   出弹点 / 方向 / 速度 / 偏移的实现（见文件头"为什么要抽出来"）。
##
## 没有子弹管理器 / 没有子弹数据时**安静地返回 false**：无头单测里没有战斗场景，
## 这一条让"计时是否踩到那一刻"仍然可以被独立断言（与齐射当年的处理一致）。
func fire_now() -> bool:
	if not _can_fire():
		return false
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return false
	var data = _plant.data
	var bullet: Resource = _bullet_override if _bullet_override != null else data.bullet()
	if bullet == null:
		return false
	var direction: Vector2 = _fire_direction()
	var speed: float = _speed_override if _speed_override > 0.0 \
		else float(data.shot_speed_px_per_cs())
	var origin: Vector2 = _plant.position + direction * float(data.shot_offset_px())
	var spec := {
		"speed_px_per_cs": speed,
		# 飞行方向 = 初速度向量（与 `projectile_attack.gd` 完全同一套写法）
		"velocity_px_per_cs": direction * speed,
		"source": _plant,
	}
	manager.fire(int(_plant.cell.y), origin.x, origin.y + _spread_offset_px(), bullet, spec)
	return true


## 现在打得了这一发吗（植物还活着、数据还在）
func _can_fire() -> bool:
	if _plant == null or not is_instance_valid(_plant) or _plant.data == null:
		return false
	return _plant.is_alive()


## **这一发该往哪个方向飞**：植物自己声明的第一个平射方向；没声明就向右。
func _fire_direction() -> Vector2:
	var declared: Array = _plant.data.line_directions()
	if declared.is_empty():
		return Directions.RIGHT
	return declared[0]


## **这一发的纵向随机偏移**（虚拟像素）。
func _spread_offset_px() -> float:
	if _spread_px <= 0.0:
		return 0.0
	return _rng.randf_range(-_spread_px, _spread_px)


## 由**植物所在格位**算出的固定种子（同一格的单发每次都一样，见"确定性"）。
func _seed_for_plant() -> int:
	if _plant == null:
		return RNG_SALT
	var value := absi(int(_plant.cell.x) * 73856093 ^ int(_plant.cell.y) * 19349663)
	value = value ^ RNG_SALT
	return value if value != 0 else RNG_SALT


## 调试显示用
func describe() -> String:
	var bullet_text := "" if _bullet_override == null \
		else " -> %s" % str(_bullet_override.id)
	return "shot %s at %dcs%s" % [
		"done" if _done else "pending", _at_cs, bullet_text]