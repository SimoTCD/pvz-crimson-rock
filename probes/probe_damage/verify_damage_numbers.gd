extends SceneTree

## **伤害数字的无头自测**（第 44 轮新增；属于排查交付物；第 49 轮随整个
## `probe_damage/` 文件夹一起移入 `probes/`）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe_damage/verify_damage_numbers.gd
## 通过打印 `[damage-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 覆盖三件事：
##   ① 普通种植的植物挨打 -> 伤害数字**入队**、文本 `-50`、颜色 = 该伤害类型的亮色；
##      关掉开关 -> 不入队；
##   ② **外壳植物（南瓜头）的伤害数字位置**（第 44 轮修的真 bug）：
##      它必须落在那**一格全部文字（血条那一叠 + 两株的名字）之上**，
##      而旧写法算出来的位置必须落在血条那一叠里（负向对照，证明修的就是这个）；
##   ③ **绕过种植规则直接生成的植物也要能跳数字**（第 44 轮修的第二条接线）：
##      `Planting.register_external_plant()` 必须让 `damaged` 有人接。

const BattlePacked = preload("res://gameplay/battle/battle.tscn")
const GameSettings = preload("res://core/game_settings.gd")
const DamageTypes = preload("res://core/damage_types.gd")
const HitReport = preload("res://core/hit_report.gd")
const HealthLabels = preload("res://ui/creature_health_labels.gd")
const Plant = preload("res://gameplay/entities/plant.gd")
const BattleUi = preload("res://gameplay/battle_ui.gd")

const PEA := "res://data/plants/peashooter.tres"
const PUMPKIN := "res://data/plants/pumpkin.tres"

var battle = null
var _total := 0
var _failed := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[damage-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[damage-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[damage-test]   FAIL %s" % what)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _bui():
	return battle.get("battle_ui")


func _run() -> void:
	GameSettings.show_damage_numbers = true
	GameSettings.show_health = true
	battle = BattlePacked.instantiate()
	battle.name = "TestBattle"
	battle.level_path = "res://data/levels/level_1.tres"
	root.add_child(battle)
	await _frames(10)
	# 跳过开场演出与选卡，直接开打（无头下 ReadySetPlant 也会自己跳过）
	battle.level_intro._start_with([], [], true)
	for i in 400:
		var rs = battle.ready_set_plant
		if rs == null or not is_instance_valid(rs) or not rs.is_playing():
			break
		await physics_frame

	var planting = battle.get("planting")
	var sun = battle.get("sun_energy")
	var bui = _bui()
	var grid = battle.get("grid_manager").grid
	while sun.sun < 5000:
		sun.debug_trigger_sun()

	# ── ① 普通植物：挨打 -> 入队 + 文本 + 颜色 ────────────────────────
	planting.finish_all_cooldowns()
	var pea_data: Resource = load(PEA)
	var plant = planting.plant(pea_data, Vector2i(2, 2))
	_check(plant != null, "真实种植流程种下一株豌豆射手")
	var before: int = bui.popup_count()
	plant.take_damage(50, &"puncturing")
	_check(bui.popup_count() == before + 1, "植物挨打后伤害数字**入队**（+1 条）")
	_check(bui.popup_text(before) == "-50", "文本是 `-50`（实际 `%s`）" % bui.popup_text(before))
	_check(bui.popup_color(before).is_equal_approx(DamageTypes.bright_color(&"puncturing")),
		"颜色 = 穿刺伤害的亮色")
	_check(plant.health == plant.max_health - 50, "血量同时扣掉 50")

	# 关掉开关 -> 不入队
	var shown: bool = bui.set_display(BattleUi.FIELD_DAMAGE_NUMBERS, false)
	_check(shown, "set_display() 报告开关真的变了")
	var before_off: int = bui.popup_count()
	plant.take_damage(50, &"puncturing")
	_check(bui.popup_count() == before_off, "关掉伤害数字开关后**不再入队**")
	bui.set_display(BattleUi.FIELD_DAMAGE_NUMBERS, true)

	# 免疫报告：文本走 i18n 键、**不带负号**
	var immune_text := tr(HitReport.IMMUNE_TEXT_KEY)
	bui.report_hit(Vector2(100, 100), HitReport.immune(50, &"fire"))
	var last: int = bui.popup_count() - 1
	_check(bui.popup_text(last) == immune_text and immune_text != "",
		"免疫提示的文本 = 国际化键 `%s`（实际 `%s`）" % [HitReport.IMMUNE_TEXT_KEY, bui.popup_text(last)])
	_check(not bui.popup_text(last).begins_with("-"), "免疫提示**不带负号**")
	_check(bui.popup_color(last).is_equal_approx(DamageTypes.bright_color(&"fire")),
		"免疫提示的颜色仍是该伤害类型的亮色")

	# ── ② 外壳植物（南瓜头）的伤害数字位置 ──────────────────────────
	# 普通植物单株：位置必须与第 44 轮之前**逐像素相同**（格中心 −18）
	var expect_single: float = plant.position.y + plant.body_offset().y \
		- plant.box_size().y * 0.5 - 4.0
	_check(is_equal_approx(plant.damage_number_origin().y, expect_single),
		"单株普通植物的数字位置没变（%.1f）" % plant.damage_number_origin().y)

	planting.finish_all_cooldowns()
	var inner = planting.plant(pea_data, Vector2i(5, 3))
	planting.finish_all_cooldowns()
	var shell = planting.plant(load(PUMPKIN), Vector2i(5, 3))
	_check(inner != null and shell != null, "同一格里种下豌豆射手 + 南瓜头（外壳层）")
	var cell_center_y: float = grid.cell_center(5, 3).y
	# 这一格的血条那一叠 = 2 行，从南瓜头的上缘（label_foot_offset_y）往上排
	var labels_top: float = cell_center_y + shell.label_foot_offset_y() \
		- HealthLabels.BOTTOM_GAP \
		- HealthLabels.NAME_LIFT_WHEN_HEALTH_VISIBLE * 2.0
	var origin_y: float = shell.damage_number_origin().y
	var old_y: float = cell_center_y + shell.body_offset().y \
		- shell.box_size().y * 0.5 - 4.0
	print("[damage-test]   外壳数字 y=%.1f（旧写法 %.1f，血条那一叠的顶 %.1f，格中心 %.1f）" % [
		origin_y, old_y, labels_top, cell_center_y])
	_check(origin_y <= labels_top - 4.0,
		"外壳的数字落在**这一格血条那一叠之上**（含 4 像素空隙）")
	_check(origin_y <= cell_center_y - 14.0 - 4.0 + 0.01,
		"外壳的数字不低于同格里面那株图形上缘 − 4（不再被压到格中心）")
	_check(old_y > labels_top,
		"负向对照：**旧写法**算出来的位置确实落在血条那一叠里（这就是修之前的现象）")

	# 单独一个南瓜头（格子里没有别的植物）也要躲开它自己那一行血条
	planting.finish_all_cooldowns()
	var lone = planting.plant(load(PUMPKIN), Vector2i(8, 1))
	_check(lone != null, "单独种一个南瓜头")
	if lone != null:
		var lone_labels_top: float = lone.position.y + lone.label_foot_offset_y() \
			- HealthLabels.BOTTOM_GAP - HealthLabels.NAME_LIFT_WHEN_HEALTH_VISIBLE
		_check(lone.damage_number_origin().y <= lone_labels_top - 4.0,
			"单独一个南瓜头的数字也落在它自己那行血条之上")

	# ── ③ 绕过种植规则直接生成的植物也要能跳数字 ────────────────────
	var ext := Plant.new()
	ext.name = "ExternalPlant"
	ext.position = grid.cell_center(0, 4)
	ext.setup(pea_data, Vector2i(0, 4))
	battle.plant_layer.add_child(ext)
	battle.grid_manager.occupy(0, 4, ext)
	planting.register_external_plant(ext)
	var before_ext: int = bui.popup_count()
	ext.take_damage(50, &"puncturing")
	_check(bui.popup_count() == before_ext + 1,
		"register_external_plant() 摆出来的植物挨打也有伤害数字")
	if bui.popup_count() > before_ext:
		_check(bui.popup_text(before_ext) == "-50",
			"它的文本同样是 `-50`（实际 `%s`）" % bui.popup_text(before_ext))
