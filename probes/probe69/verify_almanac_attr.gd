extends SceneTree

## **图鉴「简介」页的属性条目 + 特性**的无头自测（第 70 轮重写）。
##
## 跑法：
##   & $godot --headless --path <工程> --script res://probes/probe69/verify_almanac_attr.gd
## 通过打印 `[attr-test] OK —— N 项断言全过` 并退出码 0；失败逐条列出并退出码 1。
##
## 它验的是业主第 70 轮的三个新需求：
##   ② *"目前……的假属性（在图鉴中的简介页面展示给玩家看的属性）的写法
##      （在一个植物或僵尸的tres文件里）有些繁杂……请设法让它变得更简单。"*
##   ③ *"不论植物、僵尸、场景，在假属性之后需要显示一个新的项目：'特性'
##      （Feature）。一个植物（或僵尸等）可以拥有0个或任意正整数个特性。
##      没有显式声明特点的植物就是没有任何特性。"*
##   ⑤ 业主给了 4 个范例（向日葵 / 土豆地雷 / 寒冰射手 / 坚果墙），
##      要求*「仿照我的例子写出所有其他已实装功能的植物的这些内容」*。
##
## ⚠ **第 70 轮的重写**：第 69 轮那套（`ext_resource` + `sub_resource` +
##   两个字段）已经**删掉**，本探针改成验**新的那套**（一个字典 + 一个数组）。

const Almanac = preload("res://core/almanac.gd")
const ContentRegistry = preload("res://core/content_registry.gd")
const AlmanacRegistry = preload("res://core/almanac_registry.gd")
const BriefData = preload("res://core/data/almanac_brief_data.gd")

## 业主第 70 轮给的**四个范例**（原文照抄）。
##
## ⚠ **形状统一**：`{属性条目: [[标题, 内容], …], 特性: [文字, …]}`。
const OWNER_EXAMPLES := {
	"sunflower": {
		"attrs": [["阳光生产效率", "1.0 倍"]],
		"features": [],
	},
	"potatomine": {
		"attrs": [["爆炸范围", "宽 2 格，高 1 格"], ["伤害", "极高（1800 爆炸）"]],
		"features": ["种下后需要准备一段时间"],
	},
	"snowpea": {
		"attrs": [["对单伤害效率", "1.0 倍"], ["攻击范围", "正前方一行"]],
		"features": ["命中敌人时施加寒冷状态"],
	},
	"wallnut": {
		"attrs": [["生命值", "3000"], ["防御", "穿刺伤害 -10"]],
		"features": [],
	},
}

## **已实装功能**的 16 株（第 70 轮要写内容的那批）。
const IMPLEMENTED_PLANTS := [
	"bambooshoots", "buttercup", "cabbagepult", "cherrybomb",
	"iceberglettuce", "kernelpult", "peashooter", "potatomine",
	"pumpkin", "repeater", "snowpea", "starfruit", "sunflower",
	"tallnut", "threepeater", "wallnut",
]

## **占位**（还没实装行为）的那 15 株 —— 第 70 轮**不给它们**写内容。
const PLACEHOLDER_PLANTS := [
	"chomper", "doomshroom", "fumeshroom", "gravebuster", "hypnoshroom",
	"iceshroom", "lightningreed", "lilypad", "puffshroom", "scaredyshroom",
	"spikeweed", "squash", "sunshroom", "tanglekelp", "torchwood",
]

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
	ContentRegistry.ensure_scanned()
	AlmanacRegistry.ensure_scanned()

	# ── ① 业主的**四个范例**：逐字对照 ───────────────────────────
	for plant_id in OWNER_EXAMPLES:
		var expected: Dictionary = OWNER_EXAMPLES[plant_id]
		var rows: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS,
			ContentRegistry.plant_by_id(plant_id), null)
		var features: Array = Almanac.feature_entries(Almanac.CATEGORY_PLANTS,
			ContentRegistry.plant_by_id(plant_id), null)
		var pairs: Array = []
		for row in rows:
			pairs.append([String(row["title"]), String(row["content"])])
		var feats: Array = []
		for feature in features:
			feats.append(String(feature["content"]))
		print("[attr-test]   %s：%s / 特性 %s" % [plant_id, str(pairs), str(feats)])
		_check(_same(pairs, expected["attrs"]),
			"业主范例「%s」的属性条目逐字相符（实际 %s）" % [plant_id, str(pairs)])
		_check(_same(feats, expected["features"]),
			"业主范例「%s」的特性逐字相符（实际 %s）" % [plant_id, str(feats)])

	# ── ② 语法：**一个字典 + 一个数组**，不需要 ext/sub_resource ──
	var potatomine: Resource = ContentRegistry.plant_by_id("potatomine")
	_check(potatomine.has_method("almanac_brief_map"),
		"植物上有 `almanac_brief_map()`（新字典的读法）")
	_check(potatomine.has_method("almanac_feature_list"),
		"植物上有 `almanac_feature_list()`（新数组的读法）")
	var brief: Dictionary = potatomine.almanac_brief_map()
	_check(brief.size() == 2,
		"土豆地雷的 `almanac_brief` 有 2 行（实际 %d）" % brief.size())
	_check(brief.has("explosion_range") and brief.has("damage"),
		"土豆地雷的 `almanac_brief` 键就是属性名（%s）" % str(brief.keys()))
	# ⚠ **值是空串** = "内容自动读实际数据"
	_check(String(brief.get("explosion_range", "x")) == "",
		"值留空 = 内容自动读实际数据（业主要的就是这个）")
	# ⚠ 旧的**三个地方**那套**已经删干净了**
	var old_script := ResourceLoader.exists("res://core/data/almanac_attribute.gd")
	_check(not old_script,
		"旧的 `core/data/almanac_attribute.gd` 已经删掉（那个子资源类）")
	_check(not ("almanac_attributes" in potatomine),
		"植物上**没有** `almanac_attributes` 这个旧字段了")
	_check(not ("fake_attributes" in potatomine),
		"植物上**没有** `fake_attributes` 这个旧字段了")

	# ── ③ 特性：**三类都要有**（业主原文：不论植物、僵尸、场景）──
	# ⚠ **不是每一株都要有** —— 业主的范例里向日葵与坚果墙就明确说「无特性」。
	#   所以这里查的是：**已实装的 16 株里，除了业主点名的那两株，其余都有**。
	var no_feature: Array = []
	for plant_id in IMPLEMENTED_PLANTS:
		var plant: Resource = ContentRegistry.plant_by_id(plant_id)
		if Almanac.feature_entries(Almanac.CATEGORY_PLANTS, plant, null).is_empty():
			no_feature.append(plant_id)
	_check(_same(no_feature, ["sunflower", "wallnut"]),
		"已实装的 16 株里，**只有**业主点名「无特性」的向日葵与坚果墙没有特性"
		+ "（实际缺 %s）" % str(no_feature))

	var zombie_features := 0
	for zombie in ContentRegistry.zombies():
		if not Almanac.feature_entries(Almanac.CATEGORY_ZOMBIES, zombie, null).is_empty():
			zombie_features += 1
	_check(zombie_features == ContentRegistry.zombies().size(),
		"**每一只僵尸**都有特性（实际 %d / %d 只）" % [
			zombie_features, ContentRegistry.zombies().size()])

	var scene_features := 0
	for entry in AlmanacRegistry.entries():
		if not Almanac.feature_entries(Almanac.CATEGORY_SCENES, entry, null).is_empty():
			scene_features += 1
	_check(scene_features == AlmanacRegistry.entries().size(),
		"**每一个场景 / 增益**都有特性（实际 %d / %d 个）" % [
			scene_features, AlmanacRegistry.entries().size()])

	# ── ④ 「没有显式声明 ⇒ 没有任何特性」 ────────────────────────
	var torchwood: Resource = ContentRegistry.plant_by_id("torchwood")
	_check(Almanac.feature_entries(Almanac.CATEGORY_PLANTS, torchwood, null).is_empty(),
		"**占位植物**（火炬树）没有显式声明 ⇒ **没有任何特性**")
	_check(Almanac.feature_entries(Almanac.CATEGORY_PLANTS, wallnut_of(), null).is_empty(),
		"坚果墙（业主范例里明确说「无特性」）⇒ **没有任何特性**")

	# ── ⑤ 特性**排在属性条目之后**（业主原文：「在假属性之后」）────
	var pea: Resource = ContentRegistry.plant_by_id("peashooter")
	var pea_features: Array = Almanac.feature_entries(Almanac.CATEGORY_PLANTS, pea, null)
	_check(not pea_features.is_empty(), "豌豆射手有特性")
	if not pea_features.is_empty():
		_check(String(pea_features[0]["title"]) == "特性",
			"特性的**第一条**的标题就是「特性」（实际 %s）"
				% String(pea_features[0]["title"]))
	_check(Almanac.feature_title() == "特性", "「特性」这个小标题有译文")

	# ── ⑥ **0..N 条**：土豆地雷 1 条 / 三线射手 2 条 ─────────────
	var one: Array = Almanac.feature_entries(Almanac.CATEGORY_PLANTS,
		ContentRegistry.plant_by_id("potatomine"), null)
	var two: Array = Almanac.feature_entries(Almanac.CATEGORY_PLANTS,
		ContentRegistry.plant_by_id("threepeater"), null)
	_check(one.size() == 1, "土豆地雷有 1 条特性（实际 %d）" % one.size())
	_check(two.size() == 2, "三线射手有 2 条特性（实际 %d）" % two.size())
	if two.size() == 2:
		_check(String(two[0]["title"]) == "特性" and String(two[1]["title"]) == "",
			"第 1 条带「特性」标题、第 2 条是续行（标题为空）")

	# ── ⑦ **已实装的 16 株都有简介内容**，占位的 15 株**不写** ────
	var no_brief: Array = []
	for plant_id in IMPLEMENTED_PLANTS:
		var plant: Resource = ContentRegistry.plant_by_id(plant_id)
		if Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, plant, null).is_empty():
			no_brief.append(plant_id)
	_check(no_brief.is_empty(),
		"16 株已实装植物**都有**简介属性条目（缺 %s）" % str(no_brief))

	var placeholder_written: Array = []
	for plant_id in PLACEHOLDER_PLANTS:
		var plant: Resource = ContentRegistry.plant_by_id(plant_id)
		if plant.has_method("almanac_brief_map") \
				and not (plant.almanac_brief_map() as Dictionary).is_empty():
			placeholder_written.append(plant_id)
	_check(placeholder_written.is_empty(),
		"15 株**占位植物**没有写简介内容（业主只要求已实装的）（写了 %s）"
			% str(placeholder_written))

	# ── ⑧ 每一行都**有标题也有内容**（三都要）──────────────────
	var bad: Array = []
	for plant in ContentRegistry.plants():
		for item in Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, plant, null):
			if String(item["title"]) == "" or String(item["content"]) == "":
				bad.append("plant:" + String(plant.id))
	for zombie in ContentRegistry.zombies():
		for item in Almanac.attribute_entries(Almanac.CATEGORY_ZOMBIES, zombie, null):
			if String(item["title"]) == "" or String(item["content"]) == "":
				bad.append("zombie:" + String(zombie.id))
	for entry in AlmanacRegistry.entries():
		for item in Almanac.attribute_entries(Almanac.CATEGORY_SCENES, entry, null):
			if String(item["title"]) == "" or String(item["content"]) == "":
				bad.append("scene:" + String(entry.id))
	_check(bad.is_empty(), "每一条属性条目都**有标题也有内容**（异常 %s）" % str(bad))

	# 特性也一样（**不能**有一条是空的）
	var bad_features: Array = []
	for plant in ContentRegistry.plants():
		for feature in Almanac.feature_entries(Almanac.CATEGORY_PLANTS, plant, null):
			if String(feature["content"]) == "":
				bad_features.append("plant:" + String(plant.id))
	_check(bad_features.is_empty(), "每一条特性**都有内容**（异常 %s）" % str(bad_features))

	# ── ⑨ **不能把翻译键本身显示出来**（漏翻译的典型症状）────────
	var raw_key := 0
	for plant in ContentRegistry.plants():
		for item in Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, plant, null):
			if String(item["content"]).contains("ui.almanac."):
				raw_key += 1
		for feature in Almanac.feature_entries(Almanac.CATEGORY_PLANTS, plant, null):
			if String(feature["content"]).contains("ui.almanac."):
				raw_key += 1
	_check(raw_key == 0, "没有哪一条把**翻译键本身**显示出来了（%d 条）" % raw_key)

	# ── ⑩ **场景不会崩**（第 70 轮修的旧问题）───────────────────
	var scene_ok := true
	for entry in AlmanacRegistry.entries():
		# 这一句就是**旧版会崩**的那句（直接访问 entry.health）
		Almanac.attribute_entries(Almanac.CATEGORY_SCENES, entry, null)
		Almanac.feature_entries(Almanac.CATEGORY_SCENES, entry, null)
	_check(scene_ok, "**每一个场景 / 增益**都能读简介与特性（旧版在这里会崩）")

	# ── ⑪ 特性**只影响显示**：玩法侧**完全读不到**它 ───────────
	# 判据（**运行时**可查）：清空特性之后，
	#   * 玩法数值（生命值 / 阳光消耗 …）**一模一样**；
	#   * 图鉴的属性条目也**一模一样**（特性是**另一块**，不混进属性）。
	# ⚠ 「gameplay/ 下没有任何一处引用这两个字段」是**静态**结论
	#   （由 `grep` 核对：`almanac_features` 只出现在 `core/data/almanac_brief_data.gd`
	#   与 `core/almanac.gd` 里），探针里查不了。
	var saved_features: Array[String] = []
	for key in potatomine.almanac_feature_list():
		saved_features.append(String(key))
	var attrs_before := _pairs(Almanac.attribute_entries(
		Almanac.CATEGORY_PLANTS, potatomine, null))
	var health_before := int(potatomine.health)
	var sun_before := int(potatomine.sun_cost)

	potatomine.almanac_features = [] as Array[String]
	var attrs_after := _pairs(Almanac.attribute_entries(
		Almanac.CATEGORY_PLANTS, potatomine, null))
	_check(_same(attrs_before, attrs_after),
		"清空特性**不会**改变属性条目（特性是**另一块**，不混进属性）")
	_check(int(potatomine.health) == health_before
			and int(potatomine.sun_cost) == sun_before,
		"清空特性**不会**改变任何玩法数值（纯显示）")
	_check(Almanac.feature_entries(Almanac.CATEGORY_PLANTS, potatomine, null).is_empty(),
		"清空特性 ⇒ **没有任何特性**（业主：「没有显式声明特点的植物就是没有任何特性」）")

	potatomine.almanac_features = saved_features
	_check(Almanac.feature_entries(Almanac.CATEGORY_PLANTS, potatomine, null).size() == 1,
		"把特性放回去 ⇒ 特性又出现了")

	# ── ⑫ 「机制详解」段落：植物 / 僵尸 / 场景**每一个都有** ───────
	#    （第 69 轮的要求，第 70 轮不能丢）
	var missing_mech: Array = []
	var mech_total := 0
	for entry in ContentRegistry.plants():
		mech_total += 1
		if Almanac.entry_mechanics(Almanac.CATEGORY_PLANTS, entry) == "":
			missing_mech.append("plant:" + String(entry.id))
	for entry in ContentRegistry.zombies():
		mech_total += 1
		if Almanac.entry_mechanics(Almanac.CATEGORY_ZOMBIES, entry) == "":
			missing_mech.append("zombie:" + String(entry.id))
	for entry in AlmanacRegistry.entries():
		if String(entry.kind) == "perk":
			continue
		mech_total += 1
		if Almanac.entry_mechanics(Almanac.CATEGORY_SCENES, entry) == "":
			missing_mech.append("scene:" + String(entry.id))
	print("[attr-test]   「机制详解」：%d 个条目，缺 %d 个" % [mech_total, missing_mech.size()])
	_check(missing_mech.is_empty(),
		"植物 / 僵尸 / 场景的**每一个**都有「机制详解」段落（缺 %s）" % str(missing_mech))

	# ⚠ **占位植物**要**如实**说明"还没实现行为"
	var doomshroom: Resource = ContentRegistry.plant_by_id("doomshroom")
	_check(Almanac.entry_mechanics(Almanac.CATEGORY_PLANTS, doomshroom).contains("没有实现"),
		"毁灭菇（占位）的机制段落**如实**说明它还没有行为")

	# ── ⑬ **三种键写法**都要能用（第 70 轮新字典的契约）─────────
	#   ① 属性名（`health`）—— 标题自动、内容自动；
	#   ② `key:<翻译键>`      —— 自定义标题；
	#   ③ `fake_<属性名>`     —— 假属性（内容里的数字跟着另一个属性走）。
	var probe_pea: Resource = ContentRegistry.plant_by_id("peashooter")
	var saved_brief: Dictionary = probe_pea.almanac_brief_map()

	# ② 自定义标题
	probe_pea.almanac_brief = {"key:ui.almanac.attr.sun_produce": "ui.almanac.attr.sun_produce"}
	var custom: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, probe_pea, null)
	print("[attr-test]   自定义标题：%s" % str(custom))
	_check(custom.size() == 1 and String(custom[0]["title"]) == "产阳光量",
		"`key:` 前缀能取到**自定义标题**的译文（实际 %s）"
			% (str(custom) if custom.size() > 0 else "空"))

	# ③ 假属性：标题由 `fake_` 前缀映射，内容里的 `%s` 跟着实际数据走
	probe_pea.almanac_brief = {"fake_attack_interval": "ui.almanac.attr.fake_pace"}
	var fake: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, probe_pea, null)
	print("[attr-test]   假属性：%s" % str(fake))
	_check(fake.size() == 1 and String(fake[0]["title"]) == "攻击节奏",
		"`fake_` 前缀自动映射到 `ui.almanac.attr.fake_*`（实际 %s）"
			% (str(fake) if fake.size() > 0 else "空"))
	if fake.size() == 1:
		_check(String(fake[0]["content"]).contains("1.5"),
			"假属性的内容里的数字**跟着实际数据走**（实际「%s」）"
				% String(fake[0]["content"]))

	# ① 属性名：内容自动取实际值
	probe_pea.almanac_brief = {"health": ""}
	var plain: Array = Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, probe_pea, null)
	print("[attr-test]   属性名：%s" % str(plain))
	_check(plain.size() == 1 and String(plain[0]["title"]) == "生命值"
			and String(plain[0]["content"]) == "300",
		"属性名的内容**自动取实际值**（实际 %s）" % str(plain))

	probe_pea.almanac_brief = saved_brief
	_check(Almanac.attribute_entries(Almanac.CATEGORY_PLANTS, probe_pea, null).size() == 2,
		"把 `almanac_brief` 放回去 ⇒ 又回到业主写的那两行")


## **把属性条目收成"[[标题, 内容], …]"**（比对用）。
func _pairs(rows: Array) -> Array:
	var result: Array = []
	for row in rows:
		result.append([String(row["title"]), String(row["content"])])
	return result


## **两个数组逐项相等**（比 `==` 稳：不受元素是数组还是字符串的影响）。
func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if str(a[i]) != str(b[i]):
			return false
	return true


func wallnut_of() -> Resource:
	return ContentRegistry.plant_by_id("wallnut")
