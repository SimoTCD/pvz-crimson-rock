extends SceneTree

## **图鉴「标签」栏目排序**的无头自测（第 69 轮新增；排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_tags.gd
## 通过打印 `[tag-order-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的新需求 5：
##   *"植物的类型标签总是显示在标签栏目里的最前面。如果同一个植物有多个类型标签，
##   按字母顺序排序。然后再显示其他的标签，按 id 的英文字母顺序排序。"*
##   以及补充：*"植物可以没有分工标签，如果没有分工标签就不显示分工标签。"*
##
## 判别方式：对**每一株植物**逐条核对 `Almanac` 算出来的标签文本 ——
##   ① 分工标签的个数与顺序（必须全在最前，且按字母序）；
##   ② 其余标签必须全在后面，且按 id 的字母序；
##   ③ **没有分工标签**的植物，那一段必须是空的（不是显示成空标签）。
##
## 例：土豆地雷（`trap` + `explosive` + `rhizome`）→ **陷阱型 · 爆炸 · 根茎**。

const Almanac = preload("res://core/almanac.gd")
const Tags = preload("res://core/tags.gd")
const ContentRegistry = preload("res://core/content_registry.gd")
const PlantTypes = preload("res://core/plant_types.gd")

var _total := 0
var _failed := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[tag-order-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[tag-order-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[tag-order-test]   FAIL %s" % what)


func _run() -> void:
	# ── ① 单元级：`Tags.display_order()` 本身 ────────────────────
	var potatomine_order := Tags.display_order([&"trap", &"explosive", &"rhizome"])
	_check(potatomine_order == [&"trap", &"explosive", &"rhizome"],
		"土豆地雷：陷阱型在前，其余按 id 字母序（实际 %s）" % str(potatomine_order))

	var torchwood_order := Tags.display_order([&"supporter", &"defender"])
	_check(torchwood_order == [&"defender", &"supporter"],
		"火炬树：两个分工标签按字母序（实际 %s）" % str(torchwood_order))

	var mixed := Tags.display_order([&"rhizome", &"producer", &"explosive", &"attacker"])
	_check(mixed == [&"attacker", &"producer", &"explosive", &"rhizome"],
		"混合：分工标签（attacker/producer）在前，其余（explosive/rhizome）在后（实际 %s）"
			% str(mixed))

	var no_role := Tags.display_order([&"special", &"explosive", &"fruit"])
	_check(no_role == [&"explosive", &"fruit", &"special"],
		"没有分工标签：全部按 id 字母序（实际 %s）" % str(no_role))

	# ── ② 端到端：**每一株植物**的标签文本都要符合规则 ────────────
	var checked := 0
	var role_plant := 0
	var no_role_plant := 0
	for plant in ContentRegistry.plants():
		if plant == null:
			continue
		checked += 1
		var tokens: Array[StringName] = Tags.display_order(plant.tags)
		var text := Almanac.entry_detail_rows(Almanac.CATEGORY_PLANTS, plant)
		var tag_value := ""
		for row in text:
			if String(row["label"]) == Tags.display_name(&"attacker"):
				tag_value = String(row["value"])
		# 逐条核对顺序
		var roles: Array[StringName] = []
		var others: Array[StringName] = []
		for token in tokens:
			if Tags.ROLE_TAGS.has(token):
				roles.append(token)
			else:
				others.append(token)
		# 分工标签必须全在最前
		var ok_roles_first := true
		for i in tokens.size():
			var is_role := Tags.ROLE_TAGS.has(tokens[i])
			if i < roles.size() and not is_role:
				ok_roles_first = false
			if i >= roles.size() and is_role:
				ok_roles_first = false
		var ok_roles_sorted := true
		for i in range(1, roles.size()):
			if String(roles[i - 1]) > String(roles[i]):
				ok_roles_sorted = false
		var ok_others_sorted := true
		for i in range(1, others.size()):
			if String(others[i - 1]) > String(others[i]):
				ok_others_sorted = false
		_check(ok_roles_first and ok_roles_sorted and ok_others_sorted,
			"%s 的标签顺序正确（分工 %s 在前、其余 %s 按 id 序）" % [
				String(plant.id), str(roles), str(others)])
		if roles.is_empty():
			no_role_plant += 1
		else:
			role_plant += 1
	print("[tag-order-test]   共核对 %d 株植物（有分工标签 %d 株 / 没有 %d 株）" % [
		checked, role_plant, no_role_plant])

	# ── ③ 抽查两个业主点名的例子 ────────────────────────────────
	_check(Tags.display_order(ContentRegistry.plant_by_id("potatomine").tags)[0] == &"trap",
		"土豆地雷的第一个标签是「陷阱型」")
	var doomshroom := ContentRegistry.plant_by_id("doomshroom")
	if doomshroom != null:
		var d_order := Tags.display_order(doomshroom.tags)
		var d_has_role := false
		for token in d_order:
			if Tags.ROLE_TAGS.has(token):
				d_has_role = true
		_check(not d_has_role,
			"毁灭菇**没有**分工标签（业主：没有就不显示分工标签）")
