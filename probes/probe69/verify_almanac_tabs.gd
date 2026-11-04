extends SceneTree

## **图鉴详情页页签集合与「融合」页签锁定态**的无头自测（第 69 轮新增；排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_tabs.gd
## 通过打印 `[tab-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## ── 它验的是业主第 69 轮需求 6 的**一半** ─────────────────────
##   *"如果一个僵尸或场景没有某个条目，那么直接隐藏这个条目"*
##   *"植物总是显示「简介、详细、融合、故事」这 4 个条目"*
##   以及业主对「融合」页签锁定语义的答复：
##   *"永远显示；未解锁时置灰、点不动（Ctrl 翻页跳过、点击给提示）"*
##
##   ⇒ **「列出来」与「能看」是两件事**：
##     - `Almanac.detail_tabs()`     —— 列出哪几个页签
##     - `Almanac.detail_tab_locked()` —— 那个页签现在能不能点
##
## 覆盖：
##   ① 页签集合：植物 4 个（含融合）/ 僵尸 3 个（**无融合**）/ 场景 3 个 / 增益 2 个；
##   ② 融合页签在植物里**永远列出来**（哪怕没解锁）；
##   ③ 没解锁时**点不动**（`set_detail_tab()` 不切过去）+ **给提示**；
##   ④ 解锁后**能点**、不锁。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

var _total := 0
var _failed := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[tab-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[tab-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[tab-test]   FAIL %s" % what)


## 详情页的页签清单里有没有某一个。
func _has(tabs: Array, tab_id) -> bool:
	for tab in tabs:
		if String(tab["id"]) == String(tab_id):
			return true
	return false


func _run() -> void:
	# ── ① 页签集合（模型层）──────────────────────────────────────
	var plant_tabs: Array = Almanac.detail_tabs(Almanac.CATEGORY_PLANTS)
	var zombie_tabs: Array = Almanac.detail_tabs(Almanac.CATEGORY_ZOMBIES)
	var scene_tabs: Array = Almanac.detail_tabs(Almanac.CATEGORY_SCENES)
	var perk_tabs: Array = Almanac.detail_tabs(Almanac.CATEGORY_PERKS)
	_check(plant_tabs.size() == 4, "植物详情页有 4 个页签（实际 %d）" % plant_tabs.size())
	_check(zombie_tabs.size() == 3, "僵尸详情页有 3 个页签（实际 %d）" % zombie_tabs.size())
	_check(scene_tabs.size() == 3, "场景详情页有 3 个页签（实际 %d）" % scene_tabs.size())
	_check(perk_tabs.size() == 2, "增益详情页有 2 个页签（实际 %d）" % perk_tabs.size())
	_check(_has(plant_tabs, Almanac.DETAIL_FUSION), "植物的页签里有「融合」")
	_check(not _has(zombie_tabs, Almanac.DETAIL_FUSION),
		"僵尸的页签里**没有**「融合」（业主需求 6）")
	_check(not _has(scene_tabs, Almanac.DETAIL_FUSION),
		"场景的页签里**没有**「融合」（业主需求 6）")

	# ── ② 「列出来」与「能看」是���件事 ──────────────────────────
	# 没有档案（= 全部解锁）时，融合页签**列出来**且**不锁**。
	_check(Almanac.detail_tab_locked(Almanac.CATEGORY_PLANTS, Almanac.DETAIL_FUSION, null) == false,
		"没有档案时「融合」页签不锁")
	_check(Almanac.detail_tab_locked(Almanac.CATEGORY_PLANTS, Almanac.DETAIL_BRIEF, null) == false,
		"「简介」页签永远不锁")
	_check(Almanac.detail_tab_locked(Almanac.CATEGORY_ZOMBIES, Almanac.DETAIL_FUSION, null) == false,
		"僵尸的「融合」页签（根本不列）不报成锁住")

	# ── ③ 没解锁时：列出来，但**点不动** + 给提示 ────────────────
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)
	var panel = AlmanacPanel.new()
	panel.name = "AlmanacPanel"
	panel.setup(layer)
	layer.add_child(panel)
	await process_frame

	# 造一个"融合功能没解锁"的档案。
	# ⚠ **必须在 `open()` 之后**设：`open()` 第一行就是 `_profile = ProfileManager.active()`，
	#   会把这里设的假档案冲掉。
	var profile := FakeProfile.new()
	profile.fusion_unlocked = false
	panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	panel.set("_profile", profile)
	panel.select_tab(Almanac.TAB_PLANT_FUSIONAL)
	await process_frame

	var entries: Array = panel.current_entries()
	var target := -1
	for i in entries.size():
		if String(entries[i].id) == "repeater":
			target = i
			break
	_check(target >= 0, "「融合植物」小类里找得到「双发射手」")
	if target < 0:
		return

	panel.open_detail(target)
	await process_frame
	_check(panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"打开条目后停在「简介」页（实际 %s）" % panel.current_detail_tab())

	# 页签集合里**仍然有**「融合」（列出来了）
	var shown_tabs: Array = Almanac.detail_tabs(panel.current_category(), profile)
	_check(_has(shown_tabs, Almanac.DETAIL_FUSION),
		"没解锁时「融合」页签**照样列出来**（业主：永远显示 4 个）")
	# 但它**锁着**
	_check(Almanac.detail_tab_locked(panel.current_category(), Almanac.DETAIL_FUSION, profile),
		"没解锁时「融合」页签是**锁住**的")

	# 点它 —— 不该切过去
	panel.set_detail_tab(Almanac.DETAIL_FUSION)
	await process_frame
	_check(panel.current_detail_tab() != Almanac.DETAIL_FUSION,
		"点锁住的「融合」页签**切不过去**（还在 %s）" % panel.current_detail_tab())
	_check(str(panel.get("_hint_text")) != "",
		"点锁住的「融合」页签**给了提示**（提示内容=%s）" % str(panel.get("_hint_text")))

	# ── ④ 解锁后：能点、不锁 ────────────────────────────────────
	profile.fusion_unlocked = true
	panel.set_detail_tab(Almanac.DETAIL_FUSION)
	await process_frame
	_check(panel.current_detail_tab() == Almanac.DETAIL_FUSION,
		"解锁后「融合」页签**能点**（当前 %s）" % panel.current_detail_tab())
	_check(Almanac.detail_tab_locked(panel.current_category(), Almanac.DETAIL_FUSION, profile) == false,
		"解锁后「融合」页签不锁")


## **一个"只关心融合功能有没有解锁"的假档案**（无头自测用）。
##
## ⚠ 只需要 `is_feature_unlocked()` 这一个方法 —— `Almanac` 那边只看它。
class FakeProfile:
	var fusion_unlocked: bool = false

	func is_feature_unlocked(feature_id) -> bool:
		if StringName(String(feature_id)) == Almanac.Unlocks.FUSION:
			return fusion_unlocked
		return true
