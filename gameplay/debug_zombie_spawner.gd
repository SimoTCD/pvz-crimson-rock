extends Node

## **临时调试**：僵尸与攻击链的实机开关（第 16 轮，路线图 D1 / D4 的调试开关）。
##
## ── 按键 ────────────────────────────────────────────────────
##   `F6`：在每一行各放一只僵尸（放第二次则**清掉**场上所有僵尸与子弹）。
##   `F7`：放一只**普通僵尸 + 一只路障僵尸**到最上面两行（对照用）。
##
## ── 启动参数（放在 `--` 之后，便于无头 / 截图验证）──────────
##   `-- --spawn-zombies`      立即在每行放一只僵尸
##   `-- --attack-demo`        摆好"豌豆射手 + 僵尸"的对照场景（见 `_attack_demo()`）
##   `-- --lob-demo`           摆好"卷心菜投手 + 远处僵尸"的投掷场景（第 22 轮，见 `_lob_demo()`）
##   `-- --bite-demo`          摆好"坚果墙正在被啃"的场景（第 23 轮，见 `_bite_demo()`）
##
## `--lob-demo` 还会把每一发的**真实弹道参数**打到控制台（第 24 轮），
## 业主调 `ARC_APEX_PX`（弧高）时用它对照。
##
## ── 这个文件为什么属于临时调试 ───────────────────────────────
##   路线图 E 阶段的波次系统会接管"什么时候出什么僵尸"，那时本文件整体删除（G4）。
##   现在它存在的唯一理由是：**没有波次系统时也要能实机看到僵尸走路、啃食、被打死**。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const GameConstants = preload("res://core/game_constants.gd")
const BattleScene = preload("res://gameplay/battle_scene.gd")
## `--lob-demo` 的弹道读数要问它（第 24 轮）
const ProjectileBallistics = preload("res://core/projectile_ballistics.gd")
## `--stage-demo` 直接生成植物实体时要用（绕开种植规则，见 `_stage_plant`）
const Plant = preload("res://gameplay/entities/plant.gd")
const Planting = preload("res://gameplay/battle/planting.gd")

## 调试里默认生成的僵尸数据文件（按 2.1 的命名：文件名 = ID）
const ZOMBIE_DIR := "res://data/zombies/"
const ZOMBIE_ID := "zombie"
const CONEHEAD_ID := "coneheadzombie"

var _grid_manager = null
var _zombie_manager = null
var _level: Resource = null
var _spawned: bool = false


## 由 Battle 在 add_child() 之前调用
func setup(grid_manager, zombie_manager, level: Resource) -> void:
	_grid_manager = grid_manager
	_zombie_manager = zombie_manager
	_level = level


## 由 Battle 在**网格配置完成之后**调用（与占位样例同一个理由：
## 网格没配好时 cell_center() 会按 origin=(0,0) 算出错位）。
func auto_spawn_if_requested() -> void:
	if _arg_present("--spawn-zombies"):
		spawn_one_per_row()
	elif _arg_present("--stage-demo"):
		_stage_demo()
	elif _arg_present("--lob-demo"):
		_lob_demo()
	elif _arg_present("--bite-demo"):
		_bite_demo()
	elif _arg_present("--attack-demo"):
		_attack_demo()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	if key_event.physical_keycode == KEY_F6:
		toggle()
		get_viewport().set_input_as_handled()
	elif key_event.physical_keycode == KEY_F7:
		spawn_pair()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if _spawned:
		clear()
	else:
		spawn_one_per_row()


func is_spawned() -> bool:
	return _spawned


# ---------------------------------------------------------------------------
# 生成
# ---------------------------------------------------------------------------

## 每一行放一只普通僵尸（僵尸会从右侧迷雾区走进草坪）
func spawn_one_per_row() -> int:
	if _grid_manager == null or _zombie_manager == null:
		return 0
	clear()
	var data := _load_zombie(ZOMBIE_ID)
	if data == null:
		push_error("调试生成器：找不到僵尸数据 %s" % ZOMBIE_ID)
		return 0
	var spawned := 0
	var grid = _grid_manager.grid
	for row in grid.rows:
		if _zombie_manager.spawn(data, row) != null:
			spawned += 1
	_spawned = true
	print("[debug] spawned %d zombies (one per row: %d rows)" % [spawned, grid.rows])
	return spawned


## 放一只普通僵尸 + 一只路障僵尸（对照两者外观与（将来的）防具）
func spawn_pair() -> void:
	if _grid_manager == null or _zombie_manager == null:
		return
	var plain := _load_zombie(ZOMBIE_ID)
	var cone := _load_zombie(CONEHEAD_ID)
	if plain != null:
		_zombie_manager.spawn(plain, 0)
	if cone != null:
		_zombie_manager.spawn(cone, 1)
	_spawned = true
	print("[debug] spawned pair: %s row0, %s row1" % [ZOMBIE_ID, CONEHEAD_ID])


func clear() -> void:
	if _zombie_manager != null:
		_zombie_manager.clear_all()
	_spawned = false
	print("[debug] zombies cleared")


# ---------------------------------------------------------------------------
# 场景演示：一屏之内看到本轮所有新表现
# ---------------------------------------------------------------------------

## 摆一个"一眼能验证第 17 轮全部改动"的场景（`-- --stage-demo`）。
##
## 摆什么（都在同一屏里，便于截图核对）：
##   第 0 行：豌豆射手（0,0）              + 一只僵尸从右侧走来（验证子弹与伤害数字）
##   第 1 行：土豆地雷（0,1）              + 一只僵尸在相邻格（验证 15 秒准备倒计时）
##   第 2 行：冰冻生菜（0,2）              + 一只僵尸紧挨着（验证前摇 + 亡语爆炸 + 冻结染色）
##   第 3 行：寒冰射手（0,3）              + 一只僵尸（验证冰豌豆的寒冷染色 #639bff）
##   第 4 行：向日葵（0,4）                （验证 7.5 秒后第一次产阳光）
##
## 为什么需要这个入口：`--attack-demo` 只摆平射那一行，而本轮新增的
## "准备倒计时""冻结/寒冷染色""亡语爆炸"都需要**特定距离**的敌人才看得出来。
func _stage_demo() -> void:
	if _grid_manager == null or _zombie_manager == null:
		return
	clear()
	var planting = _find_planting()
	if planting == null:
		push_error("场景演示：找不到 planting（战斗场景接线有问题），植物不会被种下")
		return
	var grid = _grid_manager.grid
	# 先给足阳光，免得演示因买不起而少摆东西（纯调试，不走真实产出流程）。
	#
	# ⚠ 第 17 轮实测的坑：以前写的是"补到 40 就够"（`while sun.sun < 40`），
	#   但它假定了"`sun.sun` 在开始时很小"。实际是**这一局已经花掉了不少**，
	#   于是补到 40 之后又被一株株扣掉，后面的植物就报 `not_enough_sun`
	#   —— 而且 `planting.plant()` 失败时只返回 null、**不打印任何东西**，
	#   截图里看起来就像"植物没渲染出来"（真实原因是根本没种下）。
	#   现在按"本场景要花的总额"补足，并且每次种植都报告结果（见 `_stage_plant`）。
	#
	# ⚠ 第 18 轮起植物是**直接生成**的（见 `_stage_plant`），不再走阳光系统，
	#   因此"拿不到 sun_energy"已经不影响布景 —— 这里只打印一条提示，
	#   不再 `push_error`（那会让人以为演示坏了）。
	var sun = _find_sun_energy(planting)
	var budget := 60
	if sun != null:
		if sun.sun < budget:
			sun.gain(budget - sun.sun)
		print("[debug-stage] sun topped up to %d (budget %d)" % [sun.sun, budget])
	else:
		print("[debug-stage] sun_energy not reachable (fine: plants are spawned directly)")

	# 0 行：豌豆射手 + 远处来敌
	_stage_plant(planting, "peashooter", Vector2i(0, 0))
	# 1 行：土豆地雷
	_stage_plant(planting, "potatomine", Vector2i(0, 1))
	# 2 行：冰冻生菜
	_stage_plant(planting, "iceberglettuce", Vector2i(0, 2))
	# 3 行：寒冰射手
	_stage_plant(planting, "snowpea", Vector2i(0, 3))
	# 4 行：向日葵
	_stage_plant(planting, "sunflower", Vector2i(0, 4))

	# 纯调试：让地雷立刻准备好，这样开局几秒就能看到"爆炸 + 冻结"。
	# 传 `--stage-demo-slow` 则保留业主规格里的 15 秒准备时间（用来核对倒计时显示）。
	if not _arg_present("--stage-demo-slow"):
		var forced := _force_ready_mines(planting)
		print("[debug] stage demo: forced %d mine(s) ready (skip the 15s arming)" % forced)
	# 诊断（临时，随本文件一起删除）：把关键实例的状态打出来，
	# 便于在"实机看到的"与"无头测试断言的"之间对上账。
	for plant in planting.plants():
		print("[debug-stage] plant=%s cell=%s armed=%s hp=%d deathrattle=%s" % [
			str(plant.data.id), str(plant.cell), str(plant.armed), plant.health,
			str(plant.data.has_on_death_effects())])

	var zombie_data := _load_zombie(ZOMBIE_ID)
	if zombie_data != null:
		# 第 0 行：放在第 4 格（离豌豆射手几格，子弹要飞一会儿 -> 看得到伤害数字）
		_zombie_manager.spawn(zombie_data, 0, grid.cell_center(4, 0).x)
		# 第 1 行：**路障僵尸**，放在相邻格（1,1）。
		#   ⚠ 第 20 轮改成路障：业主的验收点是"土豆地雷的 1800 应当秒杀路障僵尸
		#   （防具 300 + 本体 200）"，用普通僵尸看不到"防具溢出"与"伤害数字显示 1800"。
		#   地雷的爆炸覆盖范围与它重叠 -> 引爆 -> 前摇 -> 亡语炸开。
		var cone := _load_zombie(CONEHEAD_ID)
		if cone != null:
			_zombie_manager.spawn(cone, 1, grid.cell_center(1, 1).x)
		else:
			_zombie_manager.spawn(zombie_data, 1, grid.cell_center(1, 1).x)
		# 第 2 行：放在**相邻格**（1,2）。陷阱的触发范围就是那 64x32 的爆炸覆盖范围，
		#   敌人走进来才会引爆（前摇 0.5 秒 -> 亡语炸开），因此必须放得够近，
		#   否则演示里只会看到"僵尸一直往前走、生菜没炸"。
		_zombie_manager.spawn(zombie_data, 2, grid.cell_center(1, 2).x)
		# 第 3 行：放远一点，让冰豌豆飞过去命中（看到寒冷染色）
		_zombie_manager.spawn(zombie_data, 3, grid.cell_center(3, 3).x)
	_spawned = true
	print("[debug] stage demo ready: peashooter/mine/lettuce/snowpea/sunflower + 4 zombies (row1=conehead)")
	if _arg_present("--demo-report"):
		print("[debug] stage plant report: %s" % planting_report(planting))


## `--stage-demo` 用的种植入口：**直接生成植物实例**，绕开种植规则。
##
## ── 为什么不用 `planting.plant()`（第 17 轮实测的教训）──────────
##   那条路要过五道校验，其中"阳光够不够"取决于这一局已经花掉多少：
##   实测只种下了前两株，后面三株报 `not_enough_sun`，而
##   **`planting.plant()` 失败时只返回 null、不打印任何东西** ——
##   截图里看起来就像"植物没渲染出来"，真正的原因却是根本没能种下。
##
##   而这个入口的目的是"摆出一个特定的、可复现的场景"，不该受经济系统影响。
##   因此这里直接建实体、登记格位、接好信号，与 `planting.plant()` 成功后的
##   结果状态一致（格位已占、`died` 已连、阳光系统已注入）。
##   **这是纯调试手段**（G4 阶段随本文件一起删除）。
func _stage_plant(planting, id: String, cell: Vector2i):
	var data := _load_plant(id)
	if data == null:
		print("[debug-stage] %s: data missing" % id)
		return null
	if _grid_manager.is_occupied(cell.x, cell.y):
		print("[debug-stage] %s at %s -> SKIPPED (cell occupied)" % [id, str(cell)])
		return null
	var plant = Plant.new()
	plant.name = "StagePlant_%s_%d_%d" % [id, cell.x, cell.y]
	plant.position = _grid_manager.grid.cell_center(cell.x, cell.y)
	# ⚠ `setup()` 必须在 `add_child()` 之前（工程既有约定：add_child 会立刻触发 _ready）
	plant.setup(data, cell)
	# 加到**种植管理器自己用的那一层**上（而不是再去场景里找一次 —— 那条路要经过
	# `battle.get("plant_layer")`，第 17 轮实测在这里返回过 null，
	# 导致"植物一株都没加进去"且只有一句日志）。
	var layer = planting.plant_layer() if planting.has_method("plant_layer") else null
	if layer == null:
		print("[debug-stage] %s: no plant layer" % id)
		return null
	layer.add_child(plant)
	plant.attach_sun_energy(_find_sun_energy(planting))
	_grid_manager.occupy(cell.x, cell.y, plant)
	# 与种植管理器一样：把"新植物"登记进 planting 的列表，
	# 这样 `planting.plants()` 能列出它、`_force_ready_mines()` 也能找到它。
	if planting.has_method("register_external_plant"):
		planting.register_external_plant(plant)
	print("[debug-stage] plant %s at %s -> ok (direct, bypassing the economy)" % [id, str(cell)])
	return plant


## 找到植物层（`--stage-demo` 直接加植物时要往它里面加）
func _find_plant_layer():
	var battle = BattleScene.find_battle(self)
	if battle == null:
		return null
	var layer = battle.get("plant_layer")
	if layer is Node:
		return layer
	return null


## 由 `--stage-demo` 用来"跳过准备时间"：把**土豆地雷**直接设为已准备好。
##
## 为什么需要：业主的规格是种下后 15 秒才准备好，而实机截图不能等 15 秒
## （等下去僵尸早就把地雷啃掉了，看到的是"地雷没了"而不是"地雷炸了"）。
## 这是**纯调试**手段，只改这一个实例的运行时状态，不动数据。
func _force_ready_mines(planting) -> int:
	var count := 0
	for plant in planting.plants():
		if plant == null or not is_instance_valid(plant):
			continue
		if plant.data != null and plant.data.has_arming():
			plant.armed = true
			plant.arm_remaining_cs = 0
			count += 1
	return count


# ---------------------------------------------------------------------------
# 攻击演示：一份"一定能看到子弹命中"的最小场景
# ---------------------------------------------------------------------------

## 摆出：第 0 行最左侧一株豌豆射手 + 第 0 行靠右一只僵尸。
##
## 为什么还要这个（`--spawn-zombies` 不够用）：无头 / 截图验证时，
## 光有僵尸与植物**不能保证**它们在同一行遇上；这个入口把两者摆在同一条线上，
## 因此"子弹飞出 -> 僵尸掉血 -> 僵尸死亡"这条链可以在一次运行里被完整观察到。
func _attack_demo() -> void:
	if _grid_manager == null or _zombie_manager == null:
		return
	clear()

	# 1) 放植物：直接建 Plant 实体（绕开阳光与冷却之外的流程，纯调试）
	#
	# ⚠ 只种**豌豆射手**（消耗 4）。第 16 轮一开始还想顺手种一株向日葵来观察产阳光，
	#   结果踩了两个坑：① 补阳光要拿到 `sun_energy`，而它是 `RefCounted`（不是节点），
	#   无法通过 `BattleScene` 的**场景**查找拿到（那套查找只适用于节点）；
	#   ② 用 `debug_trigger_sun()` 补阳光每次只让阳光数 +1，循环到目标值会长时间空转。
	#   本演示的目的只是"看到子弹打中僵尸"，因此不再依赖阳光系统 —— 
	#   改由 `seed_pack.demo_plant_if_requested()`（`--demo-plant`）负责展示向日葵。
	var peashooter := _load_plant("peashooter")
	var planting = _find_planting()
	if peashooter != null and planting != null:
		# 关卡初始阳光缺省是 5，豌豆射手要 4；不够就先补一点（直接 gain，不走真实产出）
		var sun = _find_sun_energy(planting)
		if sun != null and sun.sun < peashooter.cost:
			sun.gain(peashooter.cost - sun.sun)
		planting.plant(peashooter, Vector2i(0, 0))
		if _arg_present("--demo-report"):
			print("[debug] demo plant report: %s" % planting_report(planting))
	elif planting == null:
		# 第 16 轮实测的坑：以前这里只查 current_scene 的属性，
		# 而属性其实在它下面的 Battle 上，于是植物一株都没种下去、还**没有任何报错**。
		# 现在改走 BattleScene 的统一查找，并且找不到时明确报一次。
		push_error("攻击演示：找不到 planting（战斗场景接线有问题），植物不会被种下")

	# 2) 放僵尸：第 0 行、草坪右侧数第 3 格附近
	var data := _load_zombie(ZOMBIE_ID)
	if data != null:
		var grid = _grid_manager.grid
		var x: float = grid.cell_center(maxi(0, grid.cols - 3), 0).x
		_zombie_manager.spawn(data, 0, x)
		# 第 1 行也放一只，用来观察"没有植物的行"僵尸会一直往左走
		_zombie_manager.spawn(data, 2, x)
	_spawned = true
	print("[debug] attack demo ready: peashooter@(0,0) + zombie row0 @x=%.1f" % [
		_grid_manager.grid.cell_center(maxi(0, _grid_manager.grid.cols - 3), 0).x])


# ---------------------------------------------------------------------------
# 投掷演示（第 22 轮）：一眼看到抛物线
# ---------------------------------------------------------------------------

## 摆出：第 2 行最左侧一株**卷心菜投手** + 同一行**最右侧**一只僵尸。
## （`-- --lob-demo`）
##
## ── 为什么需要它 ────────────────────────────────────────────
##   投掷是"子弹会拐弯"的形态，光看截图很难确认"它到底有没有抛起来"：
##   用**最长的横向距离**（第 0 格 -> 第 8 格）摆，飞行时间最长、弧线最高，
##   于是在实机里能明显看到卷心菜从头顶飞过一道弧线再落到僵尸头上。
##   摆法沿用 `_stage_plant()`（直接生成实体，绕开经济系统）。
##
## ── 验收要点（截图 / 观察）──────────────────────────────────
##   1. 卷心菜在第 2 行**上方**划过（不在僵尸那一行的直线上）；
##   2. 命中后僵尸掉 50 血（普通僵尸 200 -> 150）；
##   3. 投手大约每 3 秒扔一颗（`attack_interval_cs = 300`）；
##   4. 控制台上会打出**这一发的真实弹道参数**（见 `_report_lob_shot()`）——
##      业主调 `core/projectile_ballistics.gd` 的 `ARC_APEX_PX` 时拿它对照。
func _lob_demo() -> void:
	if _grid_manager == null or _zombie_manager == null:
		return
	clear()
	var planting = _find_planting()
	if planting == null:
		push_error("投掷演示：找不到 planting（战斗场景接线有问题），植物不会被种下")
		return
	var grid = _grid_manager.grid
	_stage_plant(planting, "cabbagepult", Vector2i(0, 2))
	var zombie_data := _load_zombie(ZOMBIE_ID)
	if zombie_data != null:
		# 放在**最右列**：横向距离最长 -> 弧线最"扁平"（高度恒定、距离最长），
		# 也是业主最关心的那种"远距离投掷"。
		_zombie_manager.spawn(zombie_data, 2, grid.cell_center(grid.cols - 1, 2).x)
	_spawned = true
	_watch_lob_shots()
	print("[debug] lob demo ready: cabbagepult@(0,2) + zombie row2 @x=%.1f" % [
		grid.cell_center(grid.cols - 1, 2).x])


## 打印每一次投掷的**真实**弹道参数（第 24 轮新增，纯调试）。
##
## ── 为什么要打这个 ──────────────────────────────────────────
##   业主第 24 轮：*"请将其调高一些，并告诉我通过调节位于哪个文件中的哪个数值就可以
##   调节它来看实际效果（我希望我可以自己调节数据来获得想要的效果）。"*
##   所以这里把**代码实际算出来的**几个数直接打出来（而不是另算一遍 ——
##   另算一遍就可能与真正飞的子弹不一致，那种读数会把人带沟里）。
##
##   输出的含义：
##     `launch`  发射点（植物所在格的左上角）
##     `aim`     落点（已含提前量）
##     `dx/dy`   落点相对发射点的位移
##     `T`       飞行时间（厘秒）
##     `vx/vy`   两个方向的初速度（vy 负 = 向上）
##     `g`       重力
##     `apex`    弧线最高点（相对发射点）—— **就是业主调的那个量**
##     `格`       上面那个高度换成一格 = 32 像素
func _watch_lob_shots() -> void:
	var manager = BattleScene.find_owner(self, "projectile_manager")
	if manager == null or not manager.has_signal("fired"):
		print("[debug-lob] projectile_manager 不可达，跳过弹道读数")
		return
	manager.fired.connect(_report_lob_shot)


func _report_lob_shot(projectile, _row) -> void:
	if projectile == null or not is_instance_valid(projectile):
		return
	if not projectile.has_method("is_lobbed") or not projectile.is_lobbed():
		return
	var velocity: Vector2 = projectile.velocity_px_per_cs
	var spec := {
		"velocity_px_per_cs": velocity,
		"gravity_px_per_cs2": projectile.gravity_px_per_cs2,
		"flight_time_cs": projectile.flight_time_cs,
	}
	var apex := ProjectileBallistics.apex_height_px(
		projectile.gravity_px_per_cs2, velocity.y)
	print("[debug-lob] launch=(%.0f,%.0f) %s (弧顶 %.2f 格)" % [
		projectile.x(), projectile.position.y,
		ProjectileBallistics.describe_spec(spec),
		apex / float(GameConstants.CELL_SIZE)])


# ---------------------------------------------------------------------------
# 啃食演示（第 23 轮）：让一株高血量植物长时间处于"正在被啃"的状态
# ---------------------------------------------------------------------------

## 摆出：第 3 行第 3 格一株**坚果墙**（4000 生命）+ 一只僵尸**已经贴在它跟前**开始啃。
## （`-- --bite-demo`）
##
## ── 为什么需要它 ────────────────────────────────────────────
##   要确认"**生命值文字会不会随啃食刷新**"以及"受击闪烁"，就必须让植物在
##   截图那一刻**正在**挨咬。用 `--stage-demo` 会同时摆五株植物、僵尸还要走一段路，
##   抓不到稳定的时刻；这里把僵尸直接放在"前缘落进植物所在格"的位置，
##   于是它从第 0 帧起就开始啃，而坚果墙 4000 血够啃很久（普通僵尸 10 伤害 / 10 厘秒）。
func _bite_demo() -> void:
	if _grid_manager == null or _zombie_manager == null:
		return
	clear()
	var planting = _find_planting()
	if planting == null:
		push_error("啃食演示：找不到 planting（战斗场景接线有问题），植物不会被种下")
		return
	var grid = _grid_manager.grid
	_stage_plant(planting, "wallnut", Vector2i(3, 2))
	var zombie_data := _load_zombie(ZOMBIE_ID)
	if zombie_data != null:
		# 僵尸的**前缘**（中心 - 半宽）落进 (3,2) 格内，它就立刻开始啃。
		# ⚠ `spawn()` 的 `x` 是**中心**，而判定啃食用的是**前缘**（`front_x()`），
		#   所以要先问数据要半宽，别拿一个拍脑袋的常数（第一版就是这么错的：
		#   前缘落在了**左边那一格**，僵尸停在 (2,2) 啃空气、植物一点血都没掉）。
		var cell_center: Vector2 = grid.cell_center(3, 2)
		var half_width: float = zombie_data.box_size().x * 0.5
		var zombie = _zombie_manager.spawn(zombie_data, 2,
			cell_center.x + half_width * 0.5)
		if zombie != null:
			print("[debug] bite demo: zombie center=%.1f front_x=%.1f cell=%s plant.x=%.1f" % [
				zombie.x(), zombie.front_x(),
				str(grid.world_to_cell(Vector2(zombie.front_x(), zombie.position.y))),
				cell_center.x])
	_spawned = true
	print("[debug] bite demo ready: wallnut@(3,2) + zombie biting it on row 2")


# ---------------------------------------------------------------------------
# 内部
# ---------------------------------------------------------------------------

func _load_zombie(id: String) -> Resource:
	var path := ZOMBIE_DIR + id + ".tres"
	if not ResourceLoader.exists(path):
		return null
	return load(path)


func _load_plant(id: String) -> Resource:
	var path := "res://data/plants/" + id + ".tres"
	if not ResourceLoader.exists(path):
		return null
	return load(path)


## 找到战斗场景里的种植管理器（攻击演示要直接种植物）。
##
## ⚠ 不能只查 `get_tree().current_scene` 上的属性：`main.tscn` 的根节点是 `Main`，
##   而 `planting` / `sun_energy` / `zombie_manager` 都在它下面那层 `Battle` 上。
##   第 16 轮实机验证时踩到过：`current_scene.get("planting")` 返回 null，
##   于是"攻击演示"里的植物一株都没种下去（而僵尸照常生成），
##   表现为"屏幕上有僵尸、没有植物"，但**没有任何报错**。
##   现在改走 `gameplay/battle_scene.gd` 的统一查找（植物那边也用它）。
func _find_planting():
	return BattleScene.find_owner(self, "planting")


func _find_sun_energy(_planting):
	# ⚠ 阳光系统是 **RefCounted**（`core/sun_energy.gd`），不是节点，
	#   所以不能走"按接口在场景树里找节点"那条路（`Battle` 自己并没有
	#   `can_afford()`，它只是**持有**一个具备该方法的对象）。
	#   必须用 `find_value()` 把那个属性的**值**取出来。
	return BattleScene.find_value(self, "sun_energy")


func _arg_present(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)


## **临时调试**（随本文件一起删除）：报告场上每株植物的格位 / 世界坐标 / 是否可见。
##
## 用途：实机截图里"看不见某株植物"时，一次性分清是**没种下去**、
## 还是**种下去了但位置算错 / 被挡住**（第 16 轮排查向日葵时用过这个思路）。
func planting_report(planting) -> String:
	var parts := PackedStringArray()
	for plant in planting.plants():
		if not is_instance_valid(plant):
			continue
		var id_text: String = str(plant.data.id) if plant.data != null else "?"
		parts.append("%s cell=(%d,%d) pos=(%.0f,%.0f) visible=%s hp=%d/%d" % [
			id_text, plant.cell.x, plant.cell.y, plant.position.x, plant.position.y,
			str(plant.visible), plant.health, plant.max_health])
	return "count=%d [%s]" % [planting.plant_count(), "; ".join(parts)]
