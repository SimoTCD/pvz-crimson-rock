extends SceneTree

## **图鉴「简介」页属性条目**的无头自测（第 69 轮新增；排查交付物）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_attr.gd
## 通过打印 `[attr-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 69 轮的新需求 3 / 4：
##   ③ *"植物的简介界面被预期为展示出它的部分属性条目……一个『标题』（必选）……
##       以及要展现的内容（可选——如果没有显式设置或者留空，那么自动读取实际的属性；
##       如果有显示设置，通过语言翻译文件自动选取对应语言的版本）。
##       如果没有任何显式指定，那么使用一个缺省值，由植物的类型标签控制。"*
##   ④ 假属性（`fake_` 前缀）+ 值可以是任意字符串 + 数字默认跟着实际数据走。

const Almanac = preload("res://core/almanac.gd")
const Tags = preload("res://core/tags.gd")
const ContentRegistry = preload("res://core/content_registry.gd")
const AlmanacRegistry = preload("res://core/almanac_registry.gd")

var _total := 0
var _failed := 0


func _init() -> void:
	await process_frame
	await _run()
	print("[attr-test] %s —— %d 项断言，%d 项失败" % [
		"OK" if _failed == 0 else "FAILED", _total, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_total += 1
	if ok:
		print("[attr-test]   ok   %s" % what)
	else:
		_failed += 1
		print("[attr-test]   FAIL %s" % what)


func _run() -> void:
	var pea := ContentRegistry.plant_by_id("peashooter")
	var wallnut := ContentRegistry.plant_by_id("wallnut")
	var sunflower := ContentRegistry.plant_by_id("sunflower")
	var potatomine := ContentRegistry.plant_by_id("potatomine")
	var cherrybomb := ContentRegistry.plant_by_id("cherrybomb")
	var torchwood := ContentRegistry.plant_by_id("torchwood")

	# ── ① 攻击型植物 -> **攻击力**那些 ──────────────────────────
	var pea_attrs: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, pea, null)
	_check(not pea_attrs.is_empty(), "豌豆射手有属性条目（%d 条）" % pea_attrs.size())
	var pea_titles := _titles(pea_attrs)
	print("[attr-test]   豌豆射手：%s" % str(pea_titles))
	_check(_has_title(pea_titles, "ui.almanac.detail.damage"),
		"攻击型植物展示**伤害**（业主：「攻击型植物展示攻击力等」）")
	_check(_has_title(pea_titles, "ui.almanac.detail.attack_interval"),
		"攻击型植物展示**攻击间隔**")
	_check(_has_title(pea_titles, "ui.almanac.detail.attack_form"),
		"攻击型植物展示**攻击形态**")

	# ── ② 防御型植物 -> **生命值 / 防御 / 抗性** ──────────────────
	var nut_attrs: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, wallnut, null)
	var nut_titles := _titles(nut_attrs)
	print("[attr-test]   坚果墙：%s" % str(nut_titles))
	_check(_has_title(nut_titles, "ui.almanac.detail.health"),
		"防御型植物展示**生命值**")
	_check(_has_title(nut_titles, "ui.almanac.attr.defenses"),
		"防御型植物展示**防御**")
	_check(_has_title(nut_titles, "ui.almanac.attr.resistance"),
		"防御型植物展示**抗性**")

	# ── ③ 生产型植物 -> **产阳光**那些 ──────────────────────────
	var sun_attrs: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, sunflower, null)
	var sun_titles := _titles(sun_attrs)
	print("[attr-test]   向日葵：%s" % str(sun_titles))
	_check(_has_title(sun_titles, "ui.almanac.attr.sun_produce"),
		"生产型植物展示**产阳光量**")
	_check(_has_title(sun_titles, "ui.almanac.attr.sun_produce_interval"),
		"生产型植物展示**产阳光间隔**")

	# ── ④ 陷阱型植物 ────────────────────────────────────────────
	var trap_attrs: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, potatomine, null)
	print("[attr-test]   土豆地雷：%s" % str(_titles(trap_attrs)))
	_check(not trap_attrs.is_empty(), "陷阱型植物也有属性条目")

	# ── ⑤ **没有分工标签**的 -> **通用缺省** ──────────────────────
	var bomb_attrs: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, cherrybomb, null)
	var bomb_titles := _titles(bomb_attrs)
	print("[attr-test]   樱桃炸弹：%s" % str(bomb_titles))
	_check(not bomb_attrs.is_empty(),
		"**没有分工标签**的樱桃炸弹**也有**属性条目（通用缺省，%d 条）" % bomb_attrs.size())
	_check(_has_title(bomb_titles, "ui.almanac.detail.health"),
		"通用缺省里有**生命值**")

	# ── ⑥ **多类型标签**（torchwood = defender + supporter）─────────
	var torch_attrs: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, torchwood, null)
	var torch_titles := _titles(torch_attrs)
	print("[attr-test]   火炬树（defender + supporter）：%s" % str(torch_titles))
	_check(torch_attrs.size() > 2,
		"**多类型标签**时把两边的缺省**合并**了（%d 条）" % torch_attrs.size())
	_check(_has_title(torch_titles, "ui.almanac.detail.health"),
		"多标签合并后仍有**生命值**（来自 defender）")

	# ── ⑦ **显式指定**的属性条目优先于缺省（**用真的数据**：寒冰射手）──
	var snowpea := ContentRegistry.plant_by_id("snowpea")
	var snow_result: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, snowpea, null)
	print("[attr-test]   寒冰射手（显式指定 + 假属性）：%s" % str(snow_result))
	_check(snow_result.size() == 1,
		"**显式指定**时只用它自己那一条（%d 条）" % snow_result.size())
	if snow_result.size() == 1:
		var title := String(snow_result[0]["title"])
		var content := String(snow_result[0]["content"])
		print("[attr-test]   标题=「%s」 内容=「%s」" % [title, content])
		_check(title == "攻击节奏",
			"假属性的标题由 `fake_` 前缀自动映射到 `ui.almanac.attr.*`（实际 %s）" % title)
		_check(content.contains("1.5"),
			"假属性的内容里的数字**跟着实际数据走**（实际「%s」）" % content)

	# ── ⑧ **自定义标题**（`key:` 前缀）─────────────────────────
	var explicit: Resource = load("res://core/data/almanac_attribute.gd").new()
	explicit.title = "key:ui.almanac.attr.sun_produce"
	explicit.content = "ui.almanac.attr.sun_produce"
	var attrs: Array[Resource] = []
	attrs.append(explicit)
	pea.set("almanac_attributes", attrs)
	var explicit_result: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, pea, null)
	print("[attr-test]   豌豆射手（自定义标题）：%s" % str(explicit_result))
	_check(explicit_result.size() == 1,
		"**显式指定**时只用它自己那一条（%d 条）" % explicit_result.size())
	if explicit_result.size() == 1:
		_check(String(explicit_result[0]["title"]) == "产阳光量",
			"**自定义标题**走 `key:` 前缀取到译文（实际 %s）"
				% String(explicit_result[0]["title"]))
		_check(String(explicit_result[0]["content"]) == "产阳光量",
			"**显式内容**从翻译文件取到了值（实际 %s）"
				% String(explicit_result[0]["content"]))
	pea.set("almanac_attributes", [])

	# ── ⑨ 每一���都有**标题**与**内容** ─────────────────────────
	var bad := 0
	var worst := ""
	for plant in ContentRegistry.plants():
		for item in Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, plant, null):
			if String(item["title"]) == "" or String(item["content"]) == "":
				bad += 1
				worst = String(plant.id)
	_check(bad == 0, "**每一株植物**的每一条属性条目都有标题与内容（异常 %d 条%s）" % [
		bad, "" if worst == "" else "，例：" + worst])

	# ── ⑩ 「机制详解」段落：植物 / 僵尸 / 场景**每一个都有** ────────
	var missing: Array = []
	var total := 0
	for entry in ContentRegistry.plants():
		total += 1
		if Almanac.entry_mechanics(Almanac.CATEGORY_PLANTS, entry) == "":
			missing.append("plant:" + String(entry.id))
	for entry in ContentRegistry.zombies():
		total += 1
		if Almanac.entry_mechanics(Almanac.CATEGORY_ZOMBIES, entry) == "":
			missing.append("zombie:" + String(entry.id))
	for entry in AlmanacRegistry.entries():
		if String(entry.kind) == "perk":
			continue
		total += 1
		if Almanac.entry_mechanics(Almanac.CATEGORY_SCENES, entry) == "":
			missing.append("scene:" + String(entry.id))
	print("[attr-test]   「机制详解」：%d 个条目，缺 %d 个" % [total, missing.size()])
	_check(missing.is_empty(),
		"植物 / 僵尸 / 场景的**每一个**都有「机制详解」段落（缺 %s）" % str(missing))

	# 段落内容**不能是键名本身**（漏翻译的典型症状）
	var raw_key := 0
	for entry in ContentRegistry.plants():
		var text: String = Almanac.entry_mechanics(Almanac.CATEGORY_PLANTS, entry)
		if text.contains("ui.almanac.mech."):
			raw_key += 1
	_check(raw_key == 0, "没有哪一条把**翻译键本身**显示出来了（%d 条）" % raw_key)

	# ⚠ **占位植物**（第 44 轮那批）要**如实**说明"还没实现行为"
	var doomshroom := ContentRegistry.plant_by_id("doomshroom")
	_check(Almanac.entry_mechanics(Almanac.CATEGORY_PLANTS, doomshroom).contains("没有实现"),
		"毁灭菇（占位）的机制段落**如实**说明它还没有行为")


func _titles(entries: Array) -> Array:
	var result: Array = []
	for item in entries:
		result.append(String(item["title"]))
	return result


## 标题**已经被翻译过了**（`Almanac` 那边返回的是译文）⇒ 这里按译文比对中文。
func _has_title(titles: Array, key: String) -> bool:
	var wanted := TranslationServer.translate(key)
	return titles.has(wanted)
