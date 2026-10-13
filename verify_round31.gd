extends SceneTree

## 第 31 轮自测（**临时脚本**，跑完即删）：小推车 / 倍率与暂停 / 失败流程。
##
## 跑法：
##   Godot_v4.7-stable_win64_console.exe --headless --path <工程> --script res://verify_round31.gd
##
## ⚠ 开头 `await process_frame`（第 4.2 条：`extends SceneTree` 的 `_init()` 跑在场景树之前）。

const GameConstants = preload("res://core/game_constants.gd")
const Grid = preload("res://core/grid.gd")
const GridManager = preload("res://gameplay/battle/grid_manager.gd")
const MowerManager = preload("res://gameplay/battle/mower_manager.gd")
const LawnMower = preload("res://gameplay/entities/lawn_mower.gd")
const Zombie = preload("res://gameplay/entities/zombie.gd")
const GameSettings = preload("res://core/game_settings.gd")
const Difficulty = preload("res://core/difficulty.gd")
const LevelData = preload("res://core/data/level_data.gd")
const SpeedControls = preload("res://ui/speed_controls.gd")
const GameFlowUi = preload("res://ui/game_flow_ui.gd")

## 一个最小的"僵尸管理器替身"（⚠ 必须是**带脚本的类**，裸 Node 放不住属性，见 4.8）
class FakeZombieManager extends Node:
	var _list: Array = []
	func add(zombie) -> void:
		_list.append(zombie)
	func remove(zombie) -> void:
		_list.erase(zombie)
	func zombies() -> Array:
		var alive: Array = []
		for z in _list:
			if is_instance_valid(z):
				alive.append(z)
		return alive

var _passed := 0
var _failed := 0
var _failures: Array[String] = []
var _created: Array = []


func _init() -> void:
	await process_frame
	_check_colors_and_geometry()
	await _check_modes()
	_check_time_scale()
	_check_difficulty_settings()
	_check_translation_keys()
	_cleanup()
	print("")
	if _failed == 0:
		print("[verify31] OK —— %d 项断言全部通过" % _passed)
	else:
		print("[verify31] 失败 %d 项 / 共 %d 项：" % [_failed, _passed + _failed])
		for item in _failures:
			print("   - " + item)
	quit(1 if _failed > 0 else 0)


func _cleanup() -> void:
	for node in _created:
		if is_instance_valid(node):
			node.free()
	_created.clear()


func _ok(condition: bool, what: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		_failures.append(what)
		print("  [FAIL] " + what)


func _eq(actual, expected, what: String) -> void:
	if str(actual) == str(expected):
		_passed += 1
	else:
		_failed += 1
		var line := "%s（实际 %s，期望 %s）" % [what, str(actual), str(expected)]
		_failures.append(line)
		print("  [FAIL] " + line)


# ---------------------------------------------------------------------------
# ① 颜色与几何
# ---------------------------------------------------------------------------

func _check_colors_and_geometry() -> void:
	print("① 小推车的颜色与位置")
	_eq(LawnMower.color_for_mode(LawnMower.MODE_IDLE), Color("#55ddaa"), "待机 = 绿 #55ddaa")
	_eq(LawnMower.color_for_mode(LawnMower.MODE_ALERT), Color("#f0b818"), "警戒 = 橘黄 #f0b818")
	_eq(LawnMower.color_for_mode(LawnMower.MODE_RUNNING), Color("#f42004"), "启动 = 红 #f42004")
	_eq(LawnMower.BODY_SIZE, Vector2(28, 28), "占位面积和普通植物一样（28×28）")

	# 通道位置：草坪左边缘 − 通道宽的一半
	var gm = _make_grid_manager(5, 9)
	var mower = _make_mower(gm)
	_eq(mower.position.x, gm.grid.origin.x - 16.0, "横向在通道中心（草坪左边缘 − 16）")
	# ⚠ 5 行时纵向中点 = 第 3 行（下标 2）的中心
	_eq(mower.position.y, gm.grid.cell_center(0, 2).y, "5 行时在正中（= 第 3 行中心）")
	# ⚠ 6 行时纵向中点是"第 3 与第 4 行之间"，不是任何一行的中心
	var gm6 = _make_grid_manager(6, 9)
	var mower6 = _make_mower(gm6)
	var row3: float = gm6.grid.cell_center(0, 2).y
	var row4: float = gm6.grid.cell_center(0, 3).y
	_eq(mower6.position.y, (row3 + row4) * 0.5, "6 行时在第 3、4 行之间")
	_ok(mower6.position.y != row3 && mower6.position.y != row4,
		"6 行时**不**落在任何一行的中心上（业主明确这一点）")


# ---------------------------------------------------------------------------
# ② 三个模式与触发规则
# ---------------------------------------------------------------------------

func _check_modes() -> void:
	print("② 三个模式与触发规则")
	var gm = _make_grid_manager(5, 9)
	var fake := FakeZombieManager.new()
	fake.name = "FakeZombieManager"
	_created.append(fake)
	root.add_child(fake)
	# ⚠ 传一个**真的** Node2D 当容器（第 31 轮实测：传 null 会让小推车根本没创建，
	#   而断言还在对着 null 取属性 —— 那种"假绿"最费时间）
	var layer := Node2D.new()
	layer.name = "MowerLayer"
	root.add_child(layer)
	_created.append(layer)
	var manager := MowerManager.new()
	manager.name = "MowerManager"
	manager.setup(gm, layer, fake)
	root.add_child(manager)
	_created.append(manager)
	await process_frame
	_ok(manager.mower != null, "小推车已经被创建（setup 拿到了容器）")
	manager.tick(1)

	var lane_left: float = gm.grid.origin.x - GameConstants.MOWER_LANE_WIDTH
	var lane_right: float = gm.grid.origin.x
	var alert_right: float = gm.grid.origin.x + 3 * GameConstants.CELL_SIZE

	_eq(manager.mower.mode, LawnMower.MODE_IDLE, "开局待机")
	_ok(manager.has_mower(), "开局有小推车")

	# ① 僵尸在草坪右侧（远离房屋）-> 仍然待机
	var far = _make_zombie(gm, 2, gm.grid.cell_center(7, 2).x)
	fake.add(far)
	manager.tick(1)
	_eq(manager.mower.mode, LawnMower.MODE_IDLE, "远处的僵尸不触发警戒")

	# ② 僵尸进入最左 3 列 -> 警戒，并且目标行 = 那一行
	far.position = Vector2(alert_right - 4.0, far.position.y)
	far.configure_after_add(far.position.x, 2)
	manager.tick(1)
	_eq(manager.mower.mode, LawnMower.MODE_ALERT, "进了最左 3 列 -> 警戒")
	_eq(manager.mower._target_y, gm.grid.cell_center(0, 2).y, "警戒目标是那一行的中心")

	# ③ 警戒时**实时**跟随"离房屋最近"的僵尸
	# ⚠ 必须放在**草坪之内**：放进通道会（正确地）立刻触发启动，
	#   那就测不到"警戒时跟随最近僵尸"这条规则了
	var closer = _make_zombie(gm, 4, lane_right + 32.0)
	fake.add(closer)
	manager.tick(1)
	_eq(manager.mower._target_y, gm.grid.cell_center(0, 4).y, "改跟更近的那只僵尸（第 5 行）")

	# ④ 平滑趋近：几步之后应当靠近目标（不是瞬移、也不是不动）
	for _i in 20:
		manager.tick(1)
	_ok(absf(manager.mower.position.y - gm.grid.cell_center(0, 4).y) < 1.0,
		"20 厘秒内平滑地到达目标行（实际差 %.2f 像素）"
			% absf(manager.mower.position.y - gm.grid.cell_center(0, 4).y))
	_ok(manager.mower.position.x == lane_right - 16.0, "警戒时横向**不离**开通道中心")

	# ⑤ 有僵尸走进通道 -> 立即启动（无论当时是什么模式）
	_eq(manager.mower.mode, LawnMower.MODE_ALERT, "启动之前是警戒模式")
	var intruder = _make_zombie(gm, 0, lane_right - 2.0)
	fake.add(intruder)
	manager.tick(1)
	_eq(manager.mower.mode, LawnMower.MODE_RUNNING, "僵尸进通道 -> 立即启动")
	_ok(manager.mower.used, "标记为已使用")
	_eq(manager.mower._target_y, gm.grid.cell_center(0, 0).y, "启动后锁定那一行（第 1 行）")

	# ⑥ 冲刺：向右移动、压死沿途僵尸、出屏后消失
	var x_before: float = manager.mower.position.x
	manager.tick(10)
	_ok(manager.mower.position.x > x_before, "沿这一行向右移动（%.1f -> %.1f）"
		% [x_before, manager.mower.position.x])
	_ok(!intruder.is_alive(), "通道里的那只被**直接杀死**（不是造成伤害）")
	# 同一行更右边的僵尸也会被压掉
	# ⚠ 冲刺速度是 3 px/厘秒，因此要给它足够的时间追上（原来只 tick 30 = 90 像素）
	var ahead = _make_zombie(gm, 0, lane_right + 20.0)
	fake.add(ahead)
	manager.tick(60)
	_ok(!ahead.is_alive(), "沿途更右边的僵尸也被压掉")
	# 别的行的僵尸不受影响
	var other_row = _make_zombie(gm, 2, lane_right + 20.0)
	fake.add(other_row)
	manager.tick(60)
	_ok(other_row.is_alive(), "**别的行**的僵尸不受影响（小推车只清一行）")

	# 一直跑到出屏
	var guard := 0
	while !manager.mower.is_gone() && guard < 2000:
		manager.tick(1)
		guard += 1
	_ok(manager.mower.is_gone(), "小推车冲出了屏幕（用了 %d 厘秒）" % guard)

	# ⑥b 回归：**大步长不能隧穿**（第 31 轮自测抓到的真 bug）
	#   冲刺 3 px/厘秒，而一次 `tick(60)` 会走 180 像素 —— 只在终点判碰撞会跨过僵尸。
	manager.reset()
	var t1 = _make_zombie(gm, 0, lane_right + 2.0)     # 走道里，触发启动
	fake.add(t1)
	manager.tick(1)
	var t2 = _make_zombie(gm, 0, lane_right + 20.0)    # 稍远，只能被"沿途"压到
	fake.add(t2)
	manager.tick(60)                                    # ⚠ 一次走 180 像素
	_ok(!t2.is_alive(), "**一次大步长**（tick(60) = 180 像素）也能压到沿途的僵尸（不隧穿）")
	_ok(!manager.has_mower(), "用掉之后本关不再有小推车")
	# 再放一只进通道：不会再有车来拦
	var later = _make_zombie(gm, 1, lane_right - 2.0)
	fake.add(later)
	manager.tick(5)
	_ok(later.is_alive(), "车没了之后，进通道的僵尸不会被拦（可通行、无阻挡）")
	_eq(manager.mower.mode, LawnMower.MODE_RUNNING, "车已经没了，模式不再变化")

	# ⑦ reset() 能把它放回去（"不要写死它"）
	manager.reset()
	_ok(manager.has_mower(), "reset() 之后又能用了（将来解锁恢复手段的接口）")
	_eq(manager.mower.mode, LawnMower.MODE_IDLE, "reset() 回到待机")
	_eq(manager.mower.position.y, (gm.grid.cell_center(0, 2).y), "reset() 回到正中间")


# ---------------------------------------------------------------------------
# ③ 倍率与暂停
# ---------------------------------------------------------------------------

func _check_time_scale() -> void:
	print("③ 慢动作 / 加速 / 暂停的倍率")
	_eq(GameSettings.speed_up_multiplier, 1.75, "加速缺省倍率 = 1.75（设置项）")
	_eq(GameSettings.slow_motion_multiplier, 0.1, "慢动作倍率 = 0.1")

	# 用真实 Battle 场景验 `_effective_speed()` 与累加器
	var scene = load("res://gameplay/battle/battle.tscn")
	var battle = scene.instantiate()
	root.add_child(battle)
	await process_frame
	_eq(battle._effective_speed(), 1.0, "默认 1.0 倍速")
	battle.toggle_slow_motion()
	_eq(battle._effective_speed(), 0.1, "慢动作 -> 0.1")
	_ok(battle.speed_controls.slow_pressed, "慢动作按钮显示为按下")
	_ok(battle.speed_controls.slow_effective, "慢动作按钮显示为生效")
	battle.toggle_fast_forward()
	_eq(battle._effective_speed(), 0.1, "同时开加速 -> **慢动作优先**，仍是 0.1")
	_ok(battle.fast_forward_on, "加速**没有被自动关掉**（业主明确要求）")
	_ok(battle.speed_controls.fast_pressed && !battle.speed_controls.fast_effective,
		"加速按钮显示为「按下了但被压住」")
	battle.toggle_slow_motion()
	_eq(battle._effective_speed(), 1.75, "关掉慢动作 -> 加速照常生效（1.75）")

	# 暂停 -> 0
	battle.toggle_pause()
	_eq(battle.game_flow_ui.state(), GameFlowUi.STATE_PAUSED, "按 ESC/空格 -> 暂停界面")
	_eq(battle._effective_speed(), 0.0, "暂停时倍率 = 0（整个游戏停住）")
	battle.toggle_pause()
	_eq(battle.game_flow_ui.state(), GameFlowUi.STATE_NONE, "再按一次 -> 继续游戏")
	_eq(battle._effective_speed(), 1.75, "继续之后倍率恢复")

	# 累加器：0.1 倍速下 10 步推进 1 厘秒
	battle.fast_forward_on = false
	battle.toggle_slow_motion()
	var total := 0
	for _i in 10:
		total += battle._consume_scaled_cs()
	_eq(total, 1, "慢动作下 10 个物理步只推进 1 厘秒")
	battle.toggle_slow_motion()
	# 1.75 倍速下 4 步推进 7 厘秒（1.75 * 4 = 7.0）
	battle.fast_forward_on = true
	var total2 := 0
	for _i in 4:
		total2 += battle._consume_scaled_cs()
	_eq(total2, 7, "加速 1.75× 下 4 个物理步推进 7 厘秒")
	battle.fast_forward_on = false

	# 失败界面
	battle._on_zombie_reached_house(null)
	_eq(battle.game_flow_ui.state(), GameFlowUi.STATE_DEFEAT, "僵尸进家 -> 失败界面")
	_eq(battle._effective_speed(), 0.0, "失败时游戏停住")
	_ok(battle.wave_director.is_finished(), "波次系统也收到判负")
	_eq(battle.wave_director.result(), "defeat", "结果是 defeat")
	battle.queue_free()
	await process_frame


# ---------------------------------------------------------------------------
# ④ 全局难度
# ---------------------------------------------------------------------------

func _check_difficulty_settings() -> void:
	print("④ 全局难度（玩家设置）")
	GameSettings.global_difficulty = Difficulty.NORMAL
	var level := LevelData.new()
	# 没锁定 -> 用全局
	_eq(level.active_difficulty(), Difficulty.NORMAL, "默认用全局（普通）")
	GameSettings.global_difficulty = Difficulty.HARD
	_eq(level.active_difficulty(), Difficulty.HARD, "改全局 -> 跟着变（进关前）")
	# 关卡写了 difficulty 但没锁定 -> 仍然用全局（设计原则：关卡不应当覆写难度）
	level.difficulty = Difficulty.EASY
	_eq(level.active_difficulty(), Difficulty.HARD, "关卡写了难度但没锁定 -> 仍然用全局")
	# 锁定 -> 用关卡的
	level.lock_difficulty = true
	_eq(level.active_difficulty(), Difficulty.EASY, "锁定之后用关卡自己写的难度")
	# 命令行
	_ok(GameSettings.set_global_difficulty(&"easy"), "设置合法难度成功")
	_eq(GameSettings.global_difficulty, Difficulty.EASY, "全局难度已改成简单")
	_ok(!GameSettings.set_global_difficulty(&"nightmare"), "非法难度被拒绝")
	_eq(GameSettings.global_difficulty, Difficulty.EASY, "非法难度不改动已有设置")
	GameSettings.global_difficulty = Difficulty.NORMAL


# ---------------------------------------------------------------------------
# ⑤ 翻译键齐全
# ---------------------------------------------------------------------------

func _check_translation_keys() -> void:
	print("⑤ 新增文案的翻译键")
	var path := "res://translations/strings.csv"
	var text := FileAccess.get_file_as_string(path)
	for key in ["ui.defeat.title", "ui.defeat.restart", "ui.defeat.quit",
			"ui.pause.title", "ui.pause.resume", "ui.pause.restart", "ui.pause.quit",
			"ui.speed.slow", "ui.speed.fast", "ui.speed.pause",
			"name.mower.lawn_mower"]:
		_ok(text.contains(key), "翻译键存在：%s" % key)


# ---------------------------------------------------------------------------
# 工具
# ---------------------------------------------------------------------------

func _make_grid_manager(rows: int, cols: int):
	var gm = GridManager.new()
	gm.name = "GridManager"
	root.add_child(gm)
	_created.append(gm)
	gm.configure(rows, cols, Vector2(96, 71))
	return gm


func _make_mower(gm):
	var mower = LawnMower.new()
	mower.name = "LawnMower"
	mower.setup(gm)
	root.add_child(mower)
	_created.append(mower)
	mower.reset()
	return mower


## 造一只真的僵尸节点（能 `is_alive()` / `kill()` / 有 `row` 与 `box_size()`）
func _make_zombie(gm, row: int, x: float):
	var data: Resource = load("res://data/zombies/zombie.tres")
	var zombie = Zombie.new()
	zombie.name = "TestZombie"
	zombie.setup(data, row)
	root.add_child(zombie)
	# ⚠ 纵向也要摆到那一行的中心 —— `ZombieManager.spawn()` 就是这么做的。
	#   第 31 轮实测：漏了这一步会让所有僵尸停在 y=0，
	#   于是"小推车压不到任何僵尸"（错的是自测，不是实现）。
	zombie.position = Vector2(x, gm.grid.cell_center(0, row).y)
	zombie.configure_after_add(x, row)
	_created.append(zombie)
	return zombie
