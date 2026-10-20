extends Node

## **叶绿素效果：向场上每一个敌人各投掷一颗**（第 56 轮新增；卷心菜投手 / 玉米投手）。
##
## ── 业主第 56 轮的两条规格（原文）───────────────────────────
##   **卷心菜投手**：*"当它被给予 plant food 时，它进入持续 50 厘秒的叶绿素时间。
##   在叶绿素时间的第 25 厘秒，它向全屏中的每个敌人都投掷一颗大卷心菜
##   （big_cabbage）。"*
##
##   **玉米投手**：*"当它被给予 plant food 时，它进入持续 50 厘秒的叶绿素时间。
##   在叶绿素时间的第 25 厘秒，它向全屏中的每个敌人都投掷一块黄油（butter）。"*
##
## ── 为什么两株植物共用本模块 ──────────────────────────────────
##   剥掉植物名字之后它们是**同一句话**：*"在第 N 厘秒，向全屏中的每个敌人投掷一颗
##   这颗东西"*。差别只有"哪颗子弹"（数据）与"命中快慢"（沿用各自 `impact_haste`），
##   因此这里没有任何"玉米投手专用"的分支。
##
## ## 与普通投掷（`projectile_attack`）的三处不同 ───────────────
##   1. **目标是"每一个敌人"**，不是"每一行的第一个敌人"：
##      业主写的是"**每个**敌人都投掷一颗"，因此这里遍历**全场活僵尸**，
##      每只发一颗 —— 一只僵尸吃一颗，不是"一只僵尸吃全场所有"。
##   2. **不管有没有目标都要做那一刻的动作**：本效果到点就跑（与齐射同一条规则）。
##   3. **落点逐个算**：每颗子弹各自瞄准它那只僵尸（与普通投掷的"预判提前量"
##      是同一套 `ProjectileBallistics.lead_point()`）。
##
## ## 弹道为什么逐颗重算，而不是"一套弹道打全场"
##   `Projectile` 的**地面线**（`spec.ground_y`）决定它能打到哪一行 ——
##   投掷只打"预期行"上的敌人（见 `projectile.gd` 的 `_on_ground_line()`）。
##   既然业主要的是"**全屏**中的每个敌人"，就必须逐颗给出**它那只僵尸所在行**的
##   地面线，否则跨行的投掷会打空。这是本模块唯一需要自己算的东西。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const ProjectileBallistics = preload("res://core/projectile_ballistics.gd")
const GameConstants = preload("res://core/game_constants.gd")

## 已经过去了多少厘秒（从叶绿素时间开始算）
var _elapsed_cs: int = 0
## 那一刻的"向每个敌人各投一颗"做过了没有（只做一次）
var _thrown: bool = false
## 本次一共投出了几颗（调试 / 自测用；= 当时场上的活僵尸数）
var throw_count: int = 0

var _plant = null


func _ready() -> void:
	_ensure_plant()


func _ensure_plant() -> void:
	if _plant == null or not is_instance_valid(_plant):
		_plant = get_parent()


## **由植物在"进入叶绿素时间"的那一刻调用**（本效果没有"开始那一刻"要做的事）
func begin() -> void:
	_ensure_plant()
	_elapsed_cs = 0
	_thrown = false
	throw_count = 0


## **由植物每个物理步调用一次**（只在叶绿素时间里）
func tick(cs: int) -> void:
	_ensure_plant()
	if cs <= 0 or _thrown or _plant == null or not is_instance_valid(_plant):
		return
	if not _plant.is_alive():
		return
	_elapsed_cs += cs
	if _elapsed_cs < int(_plant.data.plant_food_action_cs):
		return
	_thrown = true
	_throw_at_everyone()


## **向场上每一个活着的敌人都投掷一颗 `plant_food_bullet`**。
func _throw_at_everyone() -> void:
	var bullet = _plant.data.plant_food_bullet
	if bullet == null:
		return
	var manager = _plant.find_projectile_manager()
	if manager == null:
		return          # 无头单测没有子弹管理器：安静地不投（选目标的规则仍可单独看）
	var launch: Vector2 = _launch_point()
	var haste := float(_plant.data.lob_impact_haste())
	for enemy in _zombies():
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.has_method("is_alive") and not enemy.is_alive():
			continue
		_throw_at(enemy, launch, bullet, haste, manager)
		throw_count += 1


## **朝这一只敌人投出那一颗**（真正的发射）。
##
## 弹道的两个初速度与重力全部来自 `core/projectile_ballistics.gd` ——
## 与卷心菜投手的普通攻击**同一套公式**，本函数不自己算任何物理。
##
## ⚠ `ground_y` = **这只僵尸所在行**的行中心 y（不是投手自己那一行）：
##   那是"这一颗只打这一行"的唯一开关（见文件头"弹道为什么逐颗重算"）。
func _throw_at(enemy, launch: Vector2, bullet: Resource, haste: float, manager) -> void:
	var target: Vector2 = _aim_point(enemy, haste)
	var ballistics: Dictionary = ProjectileBallistics.lobbed_spec(launch, target, haste)
	var spec: Dictionary = {
		# 子弹自带伤害：这里**不覆写**（业主第 17 轮："植物只负责发射"）
		"velocity_px_per_cs": ballistics["velocity_px_per_cs"],
		"gravity_px_per_cs2": ballistics["gravity_px_per_cs2"],
		"flight_time_cs": ballistics["flight_time_cs"],
		"ground_y": _row_center_y(enemy),
		"source": _plant,
	}
	manager.fire(_row_of(enemy), launch.x, launch.y, bullet, spec)


## **这一颗瞄哪里**（业主的数据里 `lead_moving_target = true`，两株投手都是）。
##
## 与普通投掷**同一套**预判规则：`ProjectileBallistics.lead_point()` +
## `Zombie.lead_speed_px_per_cs()`（冻结/定身 -> 0，只是被减速或正在啃食 -> 仍用原速）。
## 敌人没有那个方法时（自测里的假僵尸）退化成 0 = 不预判，与
## `projectile_attack.gd` 的处理完全一致。
func _aim_point(enemy, haste: float) -> Vector2:
	var aim: Vector2 = enemy.position
	if not _plant.data.lob_leads_moving_target():
		return aim
	var speed := 0.0
	if enemy.has_method("lead_speed_px_per_cs"):
		speed = float(enemy.lead_speed_px_per_cs())
	return ProjectileBallistics.lead_point(aim, speed, haste)


## **投掷的发射点**（世界坐标）：与普通投掷**完全同一处**
## （`projectile_attack.gd` 的 `_lob_launch_point()` —— 业主第 24 轮定的
## "植物所在格子的左上角"）。没有网格时退回植物自己的位置。
func _launch_point() -> Vector2:
	var grid_host = _plant.find_grid_host()
	if grid_host == null:
		return _plant.position
	return grid_host.grid.cell_to_world(_plant.cell.x, _plant.cell.y)


## **这只僵尸当前在哪一行**（由它的身体中心换算，与 `Plant.zombie_cell()` 同一口径）
func _row_of(enemy) -> int:
	var cell: Vector2i = _plant.zombie_cell(enemy)
	return _plant.cell.y if cell.x < 0 else cell.y


## **这只僵尸所在行的行中心 y**（= 投掷子弹的"地面线"）。
##
## 僵尸一律以行中心定位（见 `Zombie.configure_after_add`），因此它的
## `position.y` 本身就是行中心；没有网格换算时退回它自己的 y。
func _row_center_y(enemy) -> float:
	return _plant.position.y + float(_row_of(enemy) - _plant.cell.y) \
		* float(GameConstants.CELL_SIZE)


## 场上全部活着的敌人（唯一入口；无头单测没有僵尸管理器时返回空数组）
func _zombies() -> Array:
	var manager = _plant.find_zombie_manager()
	if manager == null:
		return []
	return manager.zombies()


## 调试显示用
func describe() -> String:
	return "screen_lob done=%s thrown=%d" % [str(_thrown), throw_count]