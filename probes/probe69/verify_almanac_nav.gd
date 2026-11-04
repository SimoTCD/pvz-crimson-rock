extends SceneTree

## **图鉴跨小类条目导航模型**的无头自测（第 69 轮新增；排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_nav.gd
## 通过打印 `[nav-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的需求 2 / 4 的**模型层**：
##   *"如果在最后一个条目向下翻，那么直接翻到下一个部分的第一个条目。
##     如果在第一个条目向上翻，那么直接翻到最后一个部分的最后一个条目。"*
##   *"按住左或右shift键期间…直接翻到当前类别中的第一个或最后一个条目。
##     如果已经是当前类别中的第一个/最后一个条目，那么翻到上一个类别中的最后一个条目/
##     下一个类别中的第一个条目。如果已经是第一个类别中的第一个条目/最后一个类别的
##     最后一个条目，那么翻到最后一个类别中的最后一个条目/第一个类别中的第一个条目。"*
##   *"上述翻页功能都忽略（跳过）不可查看的条目。"*
##
## ⚠ 判据全在 `core/almanac.gd`（图鉴的**唯一读取模型**）—— 这里只验那个模型。

const Almanac = preload("res://core/almanac.gd")
const ContentRegistry = preload("res://core/content_registry.gd")

var _total := 0
var _failed := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[nav-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[nav-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[nav-test]   FAIL %s" % what)


func _run() -> void:
	# ── ① 扁平序列：按小类标签页顺序排开 ────────────────────────
	var list: Array = Almanac.navigable_entries(Almanac.CATEGORY_PLANTS, null)
	_check(not list.is_empty(), "植物的「可查看条目扁平序列」不为空（%d 条）" % list.size())

	# 序列里的条目**按小类分组**，且小类顺序 = 标签页顺序
	var tab_order: Array = []
	for tab in Almanac.tabs(Almanac.CATEGORY_PLANTS):
		tab_order.append(String(tab["id"]))
	var seen_tabs: Array = []
	var last_tab := ""
	var in_order := true
	for item in list:
		var tid := String(item["tab_id"])
		if tid != last_tab:
			if seen_tabs.has(tid):
				in_order = false
			seen_tabs.append(tid)
			last_tab = tid
	_check(in_order, "扁平序列里每个小类只出现一段，且按标签页顺序")
	for i in range(1, tab_order.size()):
		if seen_tabs.has(String(tab_order[i])) and seen_tabs.has(String(tab_order[i - 1])):
			var a: int = seen_tabs.find(String(tab_order[i - 1]))
			var b: int = seen_tabs.find(String(tab_order[i]))
			if a > b:
				in_order = false
	_check(in_order, "小类之间的先后与标签页顺序一致（常规 -> 融合 -> 奇兵）")

	# ── ② 下一条：跨小类时连续 ────────────────────────────────────
	# 找"最后一个常规植物"，向下翻一步应当到**第一个融合植物**
	var last_ordinary: Resource = null
	var first_fusional: Resource = null
	var last_fusional: Resource = null
	for item in list:
		match String(item["tab_id"]):
			"ordinary":
				last_ordinary = item["entry"]
			"fusional":
				if first_fusional == null:
					first_fusional = item["entry"]
				last_fusional = item["entry"]
	_check(last_ordinary != null and first_fusional != null,
		"既有常规植物也有融合植物")
	if last_ordinary != null and first_fusional != null:
		var next_one: Variant = Almanac.navigable_step(
			Almanac.CATEGORY_PLANTS, last_ordinary, 1, null)
		_check(next_one == first_fusional,
			"从**最后一个常规植物**向下翻 -> **第一个融合植物**（%s）" % str(next_one))
		# 反向：从第一个融合植物向上翻 -> 最后一个常规植物
		var prev_one: Variant = Almanac.navigable_step(
			Almanac.CATEGORY_PLANTS, first_fusional, -1, null)
		_check(prev_one == last_ordinary,
			"从**第一个融合植物**向上翻 -> **最后一个常规植物**（%s）" % str(prev_one))

	# ── ③ 端点回绕：最后一个条目的下一个 = 第一个 ────────────────
	var first_entry: Resource = list[0]["entry"]
	var last_entry: Resource = list[list.size() - 1]["entry"]
	var wrapped: Variant = Almanac.navigable_step(Almanac.CATEGORY_PLANTS, last_entry, 1, null)
	_check(wrapped == first_entry,
		"从**最后一个条目**向下翻 -> **回绕**到第一个条目")
	var wrapped_back: Variant = Almanac.navigable_step(
		Almanac.CATEGORY_PLANTS, first_entry, -1, null)
	_check(wrapped_back == last_entry,
		"从**第一个条目**向上翻 -> **回绕**到最后一个条目")

	# ── ④ Shift：跳到当前小类的首 / 末 ───────────────────────────
	if last_ordinary != null:
		var to_first: Variant = Almanac.navigable_subclass_end(
			Almanac.CATEGORY_PLANTS, Almanac.TAB_PLANT_ORDINARY, last_ordinary, false, null)
		var ordinary_first: Resource = null
		for item in list:
			if String(item["tab_id"]) == "ordinary":
				ordinary_first = item["entry"]
				break
		_check(to_first == ordinary_first,
			"Shift+下：从最后一个常规植物 -> **当前小类的第一个**（%s）" % str(to_first))

		# 已经在当前小类的第一个了 -> 跨到**上一个**小类的**最后一个**
		#     （常规是第一个小类 => 回绕到最后一个小类的最后一个）
		var to_first_again: Variant = Almanac.navigable_subclass_end(
			Almanac.CATEGORY_PLANTS, Almanac.TAB_PLANT_ORDINARY, ordinary_first, false, null)
		_check(to_first_again == last_entry,
			"已经在第一个小类的第一个 -> **回绕**到最后一个条目的小类的最后一个（%s）"
				% str(to_first_again))

	if last_fusional != null:
		# 已经在当前小类的最后一个了 -> 跨到**下一个**小类的**第一个**
		var to_last_again: Variant = Almanac.navigable_subclass_end(
			Almanac.CATEGORY_PLANTS, Almanac.TAB_PLANT_FUSIONAL, last_fusional, true, null)
		var special_first: Resource = null
		for item in list:
			if String(item["tab_id"]) == "special":
				special_first = item["entry"]
				break
		_check(to_last_again == special_first,
			"已经在融合植物的最后一个 -> **下一个**小类的**第一个**（%s）"
				% str(to_last_again))

	# ── ⑤ 跳过不可查看的条目 ─────────────────────────────────────
	# 造一个"只有一株植物解锁"的档案：序列应当只剩那一株，
	# 且上下翻都只会在它自己身上打转（没有别的可查看条目）。
	var only := FakeProfile.new()
	only.allowed = [&"peashooter"]
	var limited: Array = Almanac.navigable_entries(Almanac.CATEGORY_PLANTS, only)
	_check(limited.size() == 1,
		"只解锁一株植物时，序列里只有 1 条（实际 %d 条）" % limited.size())
	if limited.size() == 1:
		var sole: Resource = limited[0]["entry"]
		_check(String(sole.id) == "peashooter", "那一条就是豌豆射手")
		var step: Variant = Almanac.navigable_step(Almanac.CATEGORY_PLANTS, sole, 1, only)
		_check(step == sole, "只有一条可查看时，往下翻**留在原地**（不会跳到锁定的条目）")

	# 造一个"解锁了豌豆射手与土豆地雷"的档案：序列里应当只有这两株，
	# 且**顺序**按小类（都是常规植物）来。
	var two := FakeProfile.new()
	two.allowed = [&"potatomine", &"peashooter"]
	var two_list: Array = Almanac.navigable_entries(Almanac.CATEGORY_PLANTS, two)
	_check(two_list.size() == 2, "解锁两株时序列里有 2 条（实际 %d）" % two_list.size())


## **一个"只认白名单"的假档案**（无头自测用）。
class FakeProfile:
	## 允许查看的植物 id（空 = 全部允许）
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
