extends SceneTree

## **「融合」页芯片可点击跳转**的无头自测（第 69 轮新增；排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_fusion_chip.gd
## 通过打印 `[chip-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的新需求 2：
##   *"在植物的融合界面中：点击融合配方中的一个植物，可以跳转到对应页面，
##     前提是那个植物已经解锁、可以查看。"*
##   以及业主的补充：跳过去之后**停在「简介」页**；
##   不可查看的芯片点击时**给提示**。

const AlmanacPanel = preload("res://ui/almanac_panel.gd")
const Almanac = preload("res://core/almanac.gd")
const ScreenUiLayer = preload("res://ui/screen_ui_layer.gd")

var _total := 0
var _failed := 0
var _panel = null


func _init() -> void:
	await process_frame
	await _run()
	print("[chip-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[chip-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[chip-test]   FAIL %s" % what)


func _run() -> void:
	var layer := ScreenUiLayer.new()
	layer.name = "Layer"
	root.add_child(layer)
	_panel = AlmanacPanel.new()
	_panel.name = "AlmanacPanel"
	_panel.setup(layer)
	layer.add_child(_panel)
	await process_frame

	_panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	_panel.select_tab(Almanac.TAB_PLANT_FUSIONAL)
	await process_frame

	# 打开「双发射手」（它是 repeater 配方的**产物**）
	var entries: Array = _panel.current_entries()
	var target := -1
	for i in entries.size():
		if String(entries[i].id) == "repeater":
			target = i
			break
	_check(target >= 0, "「融合植物」小类里找得到「双发射手」")
	if target < 0:
		return
	_panel.open_detail(target)
	await process_frame
	_panel.set_detail_tab(Almanac.DETAIL_FUSION)
	await process_frame
	_check(_panel.current_detail_tab() == Almanac.DETAIL_FUSION,
		"停在「融合」页（实际 %s）" % _panel.current_detail_tab())

	# ── ① 芯片热区存在 ───────────────────────────────────────────
	var hotspots: Array = _panel.hotspot_ids()
	var chip_ids: Array = []
	for id_text in hotspots:
		if String(id_text).begins_with("fusion_chip:"):
			chip_ids.append(String(id_text).substr(12))
	_check(chip_ids.size() >= 3,
		"「融合」页有芯片热区（%d 个：%s）" % [chip_ids.size(), str(chip_ids)])
	_check(chip_ids.has("peashooter"),
		"热区里有「豌豆射手」（配方原料）")
	_check(chip_ids.has("repeater"), "热区里有「双发射手」（配方产物）")

	# ── ② 点一个芯片 -> **跳到那株植物的条目**，且**停在「简介」页** ──
	# 先回到「融合」页（上面可能被别的操作改过页签）
	_panel.set_detail_tab(Almanac.DETAIL_FUSION)
	await process_frame
	var before_id := String(_current_entry().id)
	_check(before_id == "repeater", "起点是「双发射手」（实际 %s）" % before_id)

	_activate("fusion_chip:peashooter")
	await process_frame
	var after_id := String(_current_entry().id)
	_check(after_id == "peashooter",
		"点「豌豆射手」芯片 -> **跳到了豌豆射手的条目**（实际 %s）" % after_id)
	_check(_panel.current_detail_tab() == Almanac.DETAIL_BRIEF,
		"跳过去**停在「简介」页**（实际 %s）" % _panel.current_detail_tab())

	# ── ③ 不可查看的芯片：点了**不跳**，而且**给提示** ────────────
	# 造一个"只有豌豆射手解锁"的档案 -> 毁灭菇之类的就不可查看
	var limited := FakeProfile.new()
	# ⚠ 要解锁「高坚果」本身（否则**整个融合植物小类**都是锁的，
	#   `select_tab()` 会拒绝切过去），但**不解锁**它的原料「坚果墙」。
	limited.allowed = [&"peashooter", &"tallnut"]
	_panel.open(Almanac.CATEGORY_PLANTS)
	await process_frame
	# ⚠ **必须在 `open()` 之后**设假档案：`open()` 第一行就是
	#   `_profile = ProfileManager.active()`，会把这里设的冲掉。
	_panel.set("_profile", limited)
	_panel.select_tab(Almanac.TAB_PLANT_FUSIONAL)
	await process_frame
	# 用一个有"作为原料"配方的条目（高坚果 = 坚果墙 + 坚果墙）
	# ⚠ 「寒冰射手」虽然有配方文件，但 `snowpea.tres` 没写 `plant_type`，
	#   所以它**不在**融合植物小类里 —— 用「高坚果」代替。
	var entries2: Array = _panel.current_entries()
	var snow := -1
	for i in entries2.size():
		if String(entries2[i].id) == "tallnut":
			snow = i
			break
	_check(snow >= 0, "「融合植物」小类里找得到「高坚果」")
	if snow >= 0:
		_panel.open_detail(snow)
		await process_frame
		_panel.set_detail_tab(Almanac.DETAIL_FUSION)
		await process_frame
		var before_locked := String(_current_entry().id)
		# 「坚果墙」没解锁 -> 那个芯片不可点
		_activate("fusion_chip:wallnut")
		await process_frame
		var after_locked := String(_current_entry().id)
		_check(after_locked == before_locked,
			"点**不可查看**的芯片**没有跳转**（还在 %s）" % after_locked)
		_check(str(_panel.get("_hint_text")) != "",
			"点**不可查看**的芯片**给了提示**（%s）" % str(_panel.get("_hint_text")))


## **当前详情页显示的是哪一条**（用公开接口取）。
func _current_entry() -> Resource:
	var entries: Array = _panel.current_entries()
	var index: int = _panel.current_detail_index()
	if index < 0 or index >= entries.size():
		return null
	return entries[index]


## 模拟"点了某个热区"（走面板自己的 `_activate()`，与真点一条路）。
func _activate(id_text: String) -> void:
	_panel.call("_activate", id_text)


## **一个"只认白名单"的假档案**（无头自测用）。
class FakeProfile:
	var allowed: Array = []

	func is_plant_unlocked(plant_id) -> bool:
		if allowed.is_empty():
			return true
		return allowed.has(String(plant_id))

	func is_zombie_unlocked(_zombie_id) -> bool:
		return true

	func is_perk_unlocked(_perk_id) -> bool:
		return true

	func is_scene_unlocked(_scene_id) -> bool:
		return true

	func is_feature_unlocked(_feature_id) -> bool:
		return true
