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
##
## ── 这个文件为什么属于临时调试 ───────────────────────────────
##   路线图 E 阶段的波次系统会接管"什么时候出什么僵尸"，那时本文件整体删除（G4）。
##   现在它存在的唯一理由是：**没有波次系统时也要能实机看到僵尸走路、啃食、被打死**。
##
## 实现约定：不使用 class_name，一律通过 preload 引用。

const GameConstants = preload("res://core/game_constants.gd")
const BattleScene = preload("res://gameplay/battle_scene.gd")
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
	return BattleScene.find_owner(self, "sun_energy")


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
